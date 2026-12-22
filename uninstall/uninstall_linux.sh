#!/bin/bash
# Uninstall script for DodatekEZD – Linux (Debian, Ubuntu, Fedora, RHEL)

set -e

VENV_DIR="$HOME/.DodatekEzdVenv"
APP_DIR="$HOME/.local/share/DodatekEZD"
DSS_APP_DIR="$HOME/.local/share/DssWebApp"
DATA_DIR="$HOME/.DodatekEzdData"
DESKTOP_FILE="$HOME/.local/share/applications/ezd-handler.desktop"
DOWNLOADS_DIR="$(xdg-user-dir DOWNLOAD 2>/dev/null || echo "$HOME/Downloads")"
DSS_VERSION="6.3"

echo "=== DodatekEZD Uninstall for Linux ==="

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

# ── Step 3: Remove ezd:// protocol handler ────────────────────────────────────
if [ -f "$DESKTOP_FILE" ]; then
    echo "[3/6] Removing ezd:// protocol handler..."
    rm -f "$DESKTOP_FILE"
    update-desktop-database "$HOME/.local/share/applications" 2>/dev/null || true
    echo "      ✓ Handler removed."
else
    echo "[3/6] Desktop file not found, skipping."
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
read -r -p "Remove python3-tk system package as well? (y/N): " REMOVE_TK
if [[ "$REMOVE_TK" =~ ^[Yy]$ ]]; then
    if command -v apt &>/dev/null; then
        sudo apt remove -y python3-tk
    elif command -v dnf &>/dev/null; then
        sudo dnf remove -y python3-tkinter
    fi
    echo "✓ python3-tk removed."
fi

read -r -p "Remove podman as well? (y/N): " REMOVE_PODMAN
if [[ "$REMOVE_PODMAN" =~ ^[Yy]$ ]]; then
    if command -v apt &>/dev/null; then
        sudo apt remove -y podman
    elif command -v dnf &>/dev/null; then
        sudo dnf remove -y podman
    fi
    echo "✓ podman removed."
fi

read -r -p "Remove unzip as well? (y/N): " REMOVE_UNZIP
if [[ "$REMOVE_UNZIP" =~ ^[Yy]$ ]]; then
    if command -v apt &>/dev/null; then
        sudo apt remove -y unzip
    elif command -v dnf &>/dev/null; then
        sudo dnf remove -y unzip
    fi
    echo "✓ unzip removed."
fi

echo ""
echo "✓ Uninstall complete!"
