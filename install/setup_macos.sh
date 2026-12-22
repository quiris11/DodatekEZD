#!/bin/bash
# Setup script for DodatekEZD – macOS
#
# Usage:
#   ./setup_macos.sh                 full installation (all 7 steps)
#   ./setup_macos.sh --python-only   only (re)build the Python environment
#                                    (steps 1 and 3) – e.g. after a Homebrew
#                                    upgrade; app files and DSS stay untouched

set -e

# Python version used by the add-in. Installed explicitly via Homebrew, so it
# is "installed on request" and never removed by `brew autoremove`, and it
# does not change when Homebrew's default `python3` moves to a newer version.
PYTHON_VERSION="3.15"

VENV_DIR="$HOME/.DodatekEzdVenv"
APP_DIR="$HOME/Library/Application Support/DodatekEZD"
DSS_APP_DIR="$HOME/Library/Application Support/DssWebApp"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SOURCE_DIR="$SCRIPT_DIR/../app"
APP_BUNDLE="/Applications/DodatekEZD.app"
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
DSS_VERSION="6.3"
DSS_ZIP_URL="https://ec.europa.eu/cefdigital/artifact/repository/esignaturedss/eu/europa/ec/joinup/sd-dss/dss-demo-bundle/${DSS_VERSION}/dss-demo-bundle-${DSS_VERSION}.zip"

PYTHON_ONLY=false
for arg in "$@"; do
    case "$arg" in
        --python-only) PYTHON_ONLY=true ;;
        -h|--help)
            sed -n '2,8p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
            exit 0 ;;
        *)
            echo "ERROR: unknown option: $arg (see --help)"
            exit 1 ;;
    esac
done

if $PYTHON_ONLY; then
    echo "=== DodatekEZD Setup for macOS (Python environment only) ==="
else
    echo "=== DodatekEZD Setup for macOS ==="
fi

# ── Check Homebrew ─────────────────────────────────────────────────────────────
if ! command -v brew &>/dev/null; then
    echo "ERROR: Homebrew not found. Install it from https://brew.sh and re-run."
    exit 1
fi

# ── Step 1: Install Python with Tk support (and podman) ───────────────────────
echo "[1/7] Installing Python ${PYTHON_VERSION} with Tk support..."
brew install "python@${PYTHON_VERSION}" "python-tk@${PYTHON_VERSION}"
# `brew install` does not change the flag of a formula that was already
# installed as a dependency – mark both explicitly (older Homebrew lacks `tab`)
brew tab --installed-on-request "python@${PYTHON_VERSION}" "python-tk@${PYTHON_VERSION}" 2>/dev/null \
    && echo "      ✓ Marked as installed on request (protected from brew autoremove)." \
    || echo "      ⚠  Could not mark python@${PYTHON_VERSION} as installed on request (old Homebrew?)."
PYTHON_BIN="$(brew --prefix)/opt/python@${PYTHON_VERSION}/bin/python${PYTHON_VERSION}"
if [ ! -x "$PYTHON_BIN" ]; then
    echo "ERROR: $PYTHON_BIN not found after installation."
    exit 1
fi
echo "      ✓ Using $PYTHON_BIN"

if ! $PYTHON_ONLY; then
    if brew list podman &>/dev/null; then
        echo "      podman already installed, skipping."
    else
        brew install podman
    fi
fi

# ── Step 2: Copy app files ─────────────────────────────────────────────────────
if ! $PYTHON_ONLY; then
    echo "[2/7] Copying app files to $APP_DIR..."
    mkdir -p "$APP_DIR"
    cp -r "$SOURCE_DIR/." "$APP_DIR/"

    cat > "$APP_DIR/addin_paths.py" << EOF
addin_path = "$APP_DIR"
python_x86 = "$VENV_DIR"
downloads_folder = "$HOME/.DodatekEzdData/"
log_file = "$HOME/Library/Logs/DodatekEzd.log"
EOF
    echo "      ✓ Files copied."
    echo "      ✓ addin_paths.py created."
fi

# ── Step 3: Create virtual environment and install packages ────────────────────
echo "[3/7] Creating venv: $VENV_DIR"
# Isolated venv: do not reuse system/Homebrew packages – Homebrew may remove
# them during upgrade/autoremove and break the add-in (e.g. missing "packaging").
# --clear rebuilds the venv so re-running setup also repairs old installs.
"$PYTHON_BIN" -m venv --clear "$VENV_DIR"

"$VENV_DIR/bin/python" -m pip install --upgrade pip
"$VENV_DIR/bin/python" -m pip install -r "$SCRIPT_DIR/requirements.txt"
echo "      ✓ Packages installed."

# Verify the environment now, not on the first ezd:// link
"$VENV_DIR/bin/python" "$SCRIPT_DIR/check_venv.py"
"$VENV_DIR/bin/python" -m pip check

if $PYTHON_ONLY; then
    echo ""
    echo "✓ Python environment rebuilt (app files and DSS untouched)."
    echo ""
    exit 0
fi

# ── Step 4: Register ezd:// protocol handler via AppleScript bundle ────────────
echo "[4/7] Registering ezd:// protocol handler..."

# Unregister existing ezd:// handlers (e.g. an older handler app).
# lsregister -dump lists one record per bundle, separated by dashed lines; a
# handler is a record whose "claimed schemes:" contains exactly "ezd:".
# (Matching "ezd" anywhere hit unrelated apps, e.g. a Czech description
# "Bezdrátové …", and paths with spaces were cut at the first space.)
echo "      Checking for existing ezd:// handlers..."
EXISTING_HANDLERS=$(
    "$LSREGISTER" -dump 2>/dev/null | awk '
        function flush() { if (claims && path != "") print path; path = ""; claims = 0 }
        /^-----/ { flush(); next }
        /^path:/ {
            path = $0
            sub(/^path:[ \t]+/, "", path)
            sub(/ \(0x[0-9a-fA-F]+\)$/, "", path)
            next
        }
        /^claimed schemes:/ {
            n = split(tolower($0), w, /[ \t,]+/)
            for (i = 3; i <= n; i++) if (w[i] == "ezd:") claims = 1
        }
        END { flush() }
    ' | sort -u
)
FOUND_HANDLER=false
while IFS= read -r handler; do
    [ -z "$handler" ] && continue
    [ "$handler" = "$APP_BUNDLE" ] && continue
    FOUND_HANDLER=true
    echo "      Unregistering existing handler: $handler"
    "$LSREGISTER" -u "$handler" 2>/dev/null || true
done <<< "$EXISTING_HANDLERS"
$FOUND_HANDLER || echo "      No other ezd:// handler found."

[ -d "$APP_BUNDLE" ] && rm -rf "$APP_BUNDLE"

# Compile AppleScript bundle
TMP_AS="/tmp/DodatekEZD-$$.as"
cat > "$TMP_AS" << ASEOF
on open location this_URL
    do shell script "\"${VENV_DIR}/bin/python3\" \"${APP_DIR}/handler.py\" " & quoted form of this_URL & " >> \"${HOME}/Library/Logs/DodatekEzd.log\" 2>&1"
end open location

on run
end run
ASEOF

osacompile -o "$APP_BUNDLE" "$TMP_AS"
rm -f "$TMP_AS"
echo "      ✓ AppleScript bundle compiled."

# App icon: replace the default AppleScript icon. Assets.car (newer osacompile)
# would take precedence over applet.icns, so remove it.
cp "$SCRIPT_DIR/icon/DodatekEZD.icns" "$APP_BUNDLE/Contents/Resources/applet.icns"
rm -f "$APP_BUNDLE/Contents/Resources/Assets.car"

# Patch Info.plist preserving osacompile structure
"$PYTHON_BIN" - "$APP_BUNDLE" << 'PYEOF'
import plistlib, os, sys
plist_path = os.path.join(sys.argv[1], "Contents", "Info.plist")
with open(plist_path, "rb") as f:
    plist = plistlib.load(f)
plist["CFBundleName"]               = "DodatekEZD"
plist["CFBundleDisplayName"]        = "DodatekEZD"
plist["CFBundleIdentifier"]         = "pl.dodatekEZD.handler"
plist["CFBundleSignature"]          = "aplt"
plist["LSUIElement"]                = False
plist["OSAAppletShowStartupScreen"] = False
plist["CFBundleIconFile"]           = "applet"
plist.pop("CFBundleIconName", None)  # points into the removed Assets.car
plist["CFBundleURLTypes"] = [{
    "CFBundleURLName":    "ezd handler",
    "CFBundleURLSchemes": ["ezd"],
}]
with open(plist_path, "wb") as f:
    plistlib.dump(plist, f)
print("      ✓ Info.plist updated.")
PYEOF

# Remove quarantine
xattr -cr "$APP_BUNDLE" 2>/dev/null || true

# Ad-hoc sign
codesign --force --deep --sign - "$APP_BUNDLE" && \
    echo "      ✓ App signed (ad-hoc)." || \
    echo "      ⚠  codesign failed — may still work."

touch "$APP_BUNDLE"  # let Finder and the Dock pick up the new icon
"$LSREGISTER" -f "$APP_BUNDLE"
echo "      ✓ ezd:// handler registered."

# ── Step 5: Download DSS bundle ZIP to ~/Downloads ────────────────────────────
echo "[5/7] Downloading DSS demo bundle..."
DSS_ZIP_CACHE="$HOME/Downloads/dss-demo-bundle-${DSS_VERSION}.zip"

if [ -f "$DSS_ZIP_CACHE" ]; then
    echo "      ✓ Already downloaded: $DSS_ZIP_CACHE – skipping."
else
    curl -L "$DSS_ZIP_URL" -o "$DSS_ZIP_CACHE"
    echo "      ✓ Downloaded to $DSS_ZIP_CACHE"
fi

# ── Step 6: Install DSS to $DSS_APP_DIR and build image ───────────────────────
echo "[6/7] Installing DSS to $DSS_APP_DIR and building container image..."
mkdir -p "$DSS_APP_DIR"
cp "$DSS_ZIP_CACHE" "$DSS_APP_DIR/"

# TSP (time stamp) configuration – never lose an existing one:
#   1. ~/Downloads/tsp-config.xml exists      → use it (previous one is backed up)
#   2. otherwise an installed one exists      → keep it
#   3. otherwise                              → DSS default (placeholder file)
TSP_CONFIG="$HOME/Downloads/tsp-config.xml"
TSP_TARGET="$DSS_APP_DIR/tsp-config.xml"
rm -f "$DSS_APP_DIR/tsp-config.xml.placeholder"
if [ -f "$TSP_CONFIG" ]; then
    if [ -f "$TSP_TARGET" ] && ! cmp -s "$TSP_CONFIG" "$TSP_TARGET"; then
        # Name must not match "tsp-config.xml*" (copied into the image by the Dockerfile)
        TSP_BACKUP="$DSS_APP_DIR/tsp-config.backup-$(date +%Y%m%d-%H%M%S).xml"
        cp -p "$TSP_TARGET" "$TSP_BACKUP"
        echo "      ✓ Previous TSP config saved as: $TSP_BACKUP"
    fi
    cp "$TSP_CONFIG" "$TSP_TARGET"
    echo "      ✓ TSP config from $TSP_CONFIG – will be included in image."
elif [ -f "$TSP_TARGET" ]; then
    echo "      ✓ Keeping installed TSP config: $TSP_TARGET"
else
    touch "$DSS_APP_DIR/tsp-config.xml.placeholder"
    echo "      ✓ No TSP config found – using DSS default."
fi

cp "$SCRIPT_DIR/../dss/Dockerfile" "$DSS_APP_DIR/"
echo "      ✓ Files installed to $DSS_APP_DIR"

# Remove previous image to avoid accumulating untagged layers
podman rmi "dss:${DSS_VERSION}" 2>/dev/null || true

# Ensure Podman machine is initialized and running
if ! podman machine list --format '{{.Name}}' 2>/dev/null | grep -q .; then
    echo "      Initializing Podman machine..."
    podman machine init
fi

if ! podman info &>/dev/null; then
    echo "      Starting Podman machine..."
    podman machine start || true
fi
echo "      ✓ Podman machine running."

podman build -t "dss:${DSS_VERSION}" "$DSS_APP_DIR"
echo "      ✓ Image dss:${DSS_VERSION} built."

# Remove ZIP from build context – no longer needed
rm -f "$DSS_APP_DIR/dss-demo-bundle-${DSS_VERSION}.zip"
echo "      ✓ Build context cleaned up."

# ── Step 7: Run DSS container ─────────────────────────────────────────────────
echo "[7/7] Starting DSS container..."
podman rm -f dss 2>/dev/null || true
podman run -d -p 8080:8080 --name dss "dss:${DSS_VERSION}"
echo "      ✓ Container 'dss' running on http://localhost:8080"

echo ""
echo "✓ Setup complete!"
echo ""
