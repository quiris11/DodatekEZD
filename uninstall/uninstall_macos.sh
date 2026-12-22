#!/bin/bash
# Uninstall script for DodatekEZD – macOS

set -e

VENV_DIR="$HOME/.DodatekEzdVenv"
APP_DIR="$HOME/Library/Application Support/DodatekEZD"
DSS_APP_DIR="$HOME/Library/Application Support/DssWebApp"
DATA_DIR="$HOME/.DodatekEzdData"
DOWNLOADS_DIR="$HOME/Downloads"
APP_BUNDLE="/Applications/DodatekEZD.app"
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
DSS_VERSION="6.3"

echo "=== DodatekEZD Uninstall for macOS ==="

# Python version the venv was built with (for the optional python-tk removal)
PYTHON_VERSION=""
if [ -f "$VENV_DIR/pyvenv.cfg" ]; then
    PYTHON_VERSION=$(sed -n 's/^version *= *\([0-9]*\.[0-9]*\).*/\1/p' "$VENV_DIR/pyvenv.cfg")
fi

# ── Step 1: Remove venv ────────────────────────────────────────────────────────
if [ -d "$VENV_DIR" ]; then
    echo "[1/6] Removing venv: $VENV_DIR"
    rm -rf "$VENV_DIR"
    echo "      ✓ Removed."
else
    echo "[1/6] Venv not found at $VENV_DIR, skipping."
fi

# ── Step 2: Remove app files ───────────────────────────────────────────────────
if [ -d "$APP_DIR" ]; then
    echo "[2/6] Removing app files: $APP_DIR"
    rm -rf "$APP_DIR"
    echo "      ✓ Removed."
else
    echo "[2/6] App folder not found at $APP_DIR, skipping."
fi

# ── Step 3: Remove .app bundle and unregister handler ─────────────────────────
if [ -d "$APP_BUNDLE" ]; then
    echo "[3/6] Removing DodatekEZD.app and unregistering ezd:// handler..."
    "$LSREGISTER" -u "$APP_BUNDLE" 2>/dev/null || true
    rm -rf "$APP_BUNDLE"
    echo "      ✓ Handler removed."
else
    echo "[3/6] DodatekEZD.app not found, skipping."
fi

# ── Step 4: Remove downloads_folder ──────────────────────────────────────────
if [ -d "$DATA_DIR" ]; then
    echo "[4/6] Removing downloads folder: $DATA_DIR"
    rm -rf "$DATA_DIR"
    echo "      ✓ Removed."
else
    echo "[4/6] Downloads folder not found, skipping."
fi

# ── Step 5: Save TSP config, remove DSS app dir ───────────────────────────────
if [ -d "$DSS_APP_DIR" ]; then
    echo "[5/6] Removing DSS app dir: $DSS_APP_DIR"
    # Keep the TSP (time stamp) configuration: save it to Downloads, where
    # the setup script picks it up on the next installation.
    TSP_FILE="$DSS_APP_DIR/tsp-config.xml"
    TSP_SAVED="$DOWNLOADS_DIR/tsp-config.xml"
    if [ -f "$TSP_FILE" ]; then
        mkdir -p "$DOWNLOADS_DIR"
        if [ ! -f "$TSP_SAVED" ]; then
            cp -p "$TSP_FILE" "$TSP_SAVED"
            echo "      ✓ TSP config saved to $TSP_SAVED (used by the next setup)."
        elif cmp -s "$TSP_FILE" "$TSP_SAVED"; then
            echo "      ✓ TSP config already saved in $TSP_SAVED."
        else
            TSP_SAVED="$DOWNLOADS_DIR/tsp-config.backup-$(date +%Y%m%d-%H%M%S).xml"
            cp -p "$TSP_FILE" "$TSP_SAVED"
            echo "      ⚠  $DOWNLOADS_DIR/tsp-config.xml differs from the installed one"
            echo "         (the next setup will use it). Installed TSP config saved as:"
            echo "         $TSP_SAVED"
        fi
    fi
    rm -rf "$DSS_APP_DIR"
    echo "      ✓ Removed."
else
    echo "[5/6] DSS app dir not found, skipping."
fi

# ── Step 6: Remove DSS container and image ────────────────────────────────────
echo "[6/6] Stopping and removing DSS container and image..."
if command -v podman &>/dev/null; then
    podman stop dss >/dev/null 2>&1 && echo "      ✓ Container stopped." || echo "      Container 'dss' not running."
    podman rm   dss >/dev/null 2>&1 && echo "      ✓ Container removed." || echo "      Container 'dss' not found."
    podman rmi  "dss:${DSS_VERSION}" >/dev/null 2>&1 && echo "      ✓ Image dss:${DSS_VERSION} removed." || echo "      Image 'dss:${DSS_VERSION}' not found."
else
    echo "      podman not found – skipping container cleanup."
fi

echo ""
if command -v brew &>/dev/null; then
    # Fall back to the current python3 if the venv was already gone
    if [ -z "$PYTHON_VERSION" ] && command -v python3 &>/dev/null; then
        PYTHON_VERSION=$(python3 -c "import sys; print(f'{sys.version_info.major}.{sys.version_info.minor}')")
    fi
    if [ -n "$PYTHON_VERSION" ] && brew list "python-tk@${PYTHON_VERSION}" &>/dev/null; then
        read -r -p "Remove python-tk@${PYTHON_VERSION} via Homebrew as well? (y/N): " REMOVE_TK
        if [[ "$REMOVE_TK" =~ ^[Yy]$ ]]; then
            brew uninstall "python-tk@${PYTHON_VERSION}"
            echo "✓ python-tk@${PYTHON_VERSION} removed."
        fi
    fi

    if brew list podman &>/dev/null; then
        read -r -p "Remove podman via Homebrew as well? (y/N): " REMOVE_PODMAN
        if [[ "$REMOVE_PODMAN" =~ ^[Yy]$ ]]; then
            brew uninstall podman
            echo "✓ podman removed."
        fi
    fi
fi

echo ""
echo "✓ Uninstall complete!"
