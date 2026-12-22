#!/bin/bash
# Setup script for DodatekEZD – Linux (Debian, Ubuntu, Fedora, RHEL)
#
# Usage:
#   ./setup_linux.sh                 full installation (all 7 steps)
#   ./setup_linux.sh --python-only   only (re)build the Python environment
#                                    (steps 1 and 3) – e.g. after a system
#                                    upgrade; app files and DSS stay untouched

set -e

VENV_DIR="$HOME/.DodatekEzdVenv"
APP_DIR="$HOME/.local/share/DodatekEZD"
DSS_APP_DIR="$HOME/.local/share/DssWebApp"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SOURCE_DIR="$SCRIPT_DIR/../app"
DESKTOP_FILE="$HOME/.local/share/applications/ezd-handler.desktop"
DSS_VERSION="6.3"
DSS_ZIP_URL="https://ec.europa.eu/cefdigital/artifact/repository/esignaturedss/eu/europa/ec/joinup/sd-dss/dss-demo-bundle/${DSS_VERSION}/dss-demo-bundle-${DSS_VERSION}.zip"
DOWNLOADS_DIR="$(xdg-user-dir DOWNLOAD 2>/dev/null || echo "$HOME/Downloads")"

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
    echo "=== DodatekEZD Setup for Linux (Python environment only) ==="
else
    echo "=== DodatekEZD Setup for Linux ==="
fi

# ── Step 1: Detect distro and install dependencies ────────────────────────────
if $PYTHON_ONLY; then
    APT_PACKAGES="python3-tk python3-venv"
    DNF_PACKAGES="python3-tkinter"
else
    APT_PACKAGES="python3-tk python3-venv unzip podman"
    DNF_PACKAGES="python3-tkinter unzip podman"
fi
if command -v apt &>/dev/null; then
    echo "[1/7] Detected Debian/Ubuntu – installing dependencies via apt..."
    sudo apt update -qq
    # shellcheck disable=SC2086
    sudo apt install -y $APT_PACKAGES
elif command -v dnf &>/dev/null; then
    echo "[1/7] Detected Fedora/RHEL – installing dependencies via dnf..."
    # shellcheck disable=SC2086
    sudo dnf install -y $DNF_PACKAGES
else
    echo "ERROR: Unsupported package manager. Install python3-tk manually, then re-run."
    exit 1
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
log_file = "$HOME/.cache/DodatekEzd.log"
EOF
    echo "      ✓ Files copied."
    echo "      ✓ addin_paths.py created."
fi

# ── Step 3: Create virtual environment and install packages ────────────────────
echo "[3/7] Creating venv: $VENV_DIR"
# Isolated venv: do not reuse system (apt) packages – they may be removed
# or changed by system upgrades and break the add-in (e.g. missing "packaging").
# --clear rebuilds the venv so re-running setup also repairs old installs.
python3 -m venv --clear "$VENV_DIR"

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

# ── Step 4: Register ezd:// protocol handler ──────────────────────────────────
echo "[4/7] Registering ezd:// protocol handler..."
mkdir -p "$(dirname "$DESKTOP_FILE")"
cp "$SCRIPT_DIR/icon/DodatekEZD.png" "$APP_DIR/DodatekEZD.png"

cat > "$DESKTOP_FILE" << EOF
[Desktop Entry]
Name=DodatekEZD
GenericName=DodatekEZD
Comment=Handle URL Scheme ezd:
Exec=$VENV_DIR/bin/python3 $APP_DIR/handler.py %u
Terminal=false
Type=Application
MimeType=x-scheme-handler/ezd;
Icon=$APP_DIR/DodatekEZD.png
Categories=Utility;
EOF

xdg-mime default ezd-handler.desktop x-scheme-handler/ezd
update-desktop-database "$HOME/.local/share/applications" 2>/dev/null || true
echo "      ✓ ezd:// handler registered."

# ── Step 5: Download DSS bundle ZIP to Downloads folder ───────────────────────
echo "[5/7] Downloading DSS demo bundle..."
mkdir -p "$DOWNLOADS_DIR"
DSS_ZIP_CACHE="$DOWNLOADS_DIR/dss-demo-bundle-${DSS_VERSION}.zip"

if [ -f "$DSS_ZIP_CACHE" ]; then
    echo "      ✓ Already downloaded: $DSS_ZIP_CACHE – skipping."
elif command -v curl &>/dev/null; then
    curl -L "$DSS_ZIP_URL" -o "$DSS_ZIP_CACHE"
    echo "      ✓ Downloaded to $DSS_ZIP_CACHE"
elif command -v wget &>/dev/null; then
    wget -q "$DSS_ZIP_URL" -O "$DSS_ZIP_CACHE"
    echo "      ✓ Downloaded to $DSS_ZIP_CACHE"
else
    echo "ERROR: Neither curl nor wget found. Install one and re-run."
    exit 1
fi

# ── Step 6: Install DSS to $DSS_APP_DIR and build image ───────────────────────
echo "[6/7] Installing DSS to $DSS_APP_DIR and building container image..."
mkdir -p "$DSS_APP_DIR"
cp "$DSS_ZIP_CACHE" "$DSS_APP_DIR/"

# TSP (time stamp) configuration – never lose an existing one:
#   1. <Downloads>/tsp-config.xml exists      → use it (previous one is backed up)
#   2. otherwise an installed one exists      → keep it
#   3. otherwise                              → DSS default (placeholder file)
TSP_CONFIG="$DOWNLOADS_DIR/tsp-config.xml"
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
