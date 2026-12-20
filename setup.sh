#!/usr/bin/env bash

set -e
set -o pipefail

# =========================
# Validate Execution Directory
# =========================

SCRIPT_PATH="$(realpath "$0")"
SCRIPT_DIR="$(dirname "$SCRIPT_PATH")"
CURRENT_DIR="$(pwd)"

if [ "$CURRENT_DIR" != "$SCRIPT_DIR" ]; then
    echo "ERROR: Invalid execution directory!"
    echo ""
    echo "This script must be executed from its root directory."
    echo ""
    echo "Current directory : $CURRENT_DIR"
    echo "Script directory  : $SCRIPT_DIR"
    echo ""
    echo "Please run:"
    echo "cd \"$SCRIPT_DIR\""
    echo "./$(basename "$SCRIPT_PATH")"
    echo ""
    exit 1
fi

# =========================
# Paths & State
# =========================

ROOT_DIR="$(pwd)"
TEMP_DIR="$ROOT_DIR/temp"
LOG_FILE="$TEMP_DIR/setup.log"

TARGET_DIR="/etc/nixos"

REQUIREMENTS_DIR="$ROOT_DIR/requirements"
SBCTL_BACKUP="$REQUIREMENTS_DIR/sbctl"
SBCTL_SYSTEM="/var/lib/sbctl"

VIDEO_TARGET="$ROOT_DIR/main-modules/ssdm/hyprland_kath.mp4"
VIDEO_FILE=""

SAFE_FILES=("hardware-configuration.nix" "flake.lock")

mkdir -p "$TEMP_DIR"

# =========================
# Run Metadata
# =========================

RUN_ID="$(date '+%Y-%m-%d %H:%M:%S')"
SEPARATOR="============================================================"

# =========================
# Logging Helpers
# =========================

timestamp() {
    date "+%Y-%m-%d %H:%M:%S"
}

log() {
    echo "[$RUN_ID] *$1*" | tee -a "$LOG_FILE"
}

run() {
    log "RUN: $*"
    "$@" 2>&1 | tee -a "$LOG_FILE"
}

# =========================
# Requirements Initialization
# =========================

initialize_requirements() {

    echo ""
    echo "$SEPARATOR"
    echo "          REQUIREMENTS INITIALIZATION"
    echo "$SEPARATOR"
    echo ""

    if [ ! -d "$REQUIREMENTS_DIR" ]; then
        mkdir -p "$REQUIREMENTS_DIR"
        echo "[CREATE] requirements/"
    else
        echo "[FOUND] requirements/"
    fi

    echo ""
    echo "Requirements structure:"
    echo ""
    echo "requirements/"
    echo "├── sbctl/          [SECURE BOOT BACKUP]"
    echo "│   ├── GUID"
    echo "│   └── keys/"
    echo "├── random.mp4      [OPTIONAL VIDEO]"
    echo "├── login.mp4       [OPTIONAL VIDEO]"
    echo "└── input.mp4       [OPTIONAL VIDEO]"
    echo ""

}

# =========================
# Secure Boot Helpers
# =========================

get_guid() {

    local guid_file="$1"

    if [ -f "$guid_file" ]; then
        sudo cat "$guid_file" 2>/dev/null | tr -d '[:space:]'
    else
        echo ""
    fi

}

directory_has_files() {

    local dir="$1"

    [ -d "$dir" ] || return 1

    find "$dir" -mindepth 1 -print -quit | grep -q .

}

# =========================
# Backup System Keys
# =========================

backup_sbctl_keys() {

    echo "[BACKUP] Secure Boot keys..."

    if [ -e "$SBCTL_BACKUP" ]; then

        if directory_has_files "$SBCTL_BACKUP"; then
            echo "[ERROR] Backup destination is not empty."
            echo "$SBCTL_BACKUP"
            exit 1
        fi

    fi

    mkdir -p "$SBCTL_BACKUP"

    sudo cp -a "$SBCTL_SYSTEM/." "$SBCTL_BACKUP/"

    local backup_guid
    backup_guid="$(get_guid "$SBCTL_BACKUP/GUID")"

    if [ -z "$backup_guid" ]; then
        echo "[ERROR] Backup GUID verification failed."
        exit 1
    fi

    echo "[SUCCESS] Secure Boot keys backed up."
    echo "[GUID] $backup_guid"

}

# =========================
# Restore Backup Keys
# =========================

restore_sbctl_keys() {

    echo "[RESTORE] Secure Boot keys..."

    if [ -d "$SBCTL_SYSTEM" ]; then

        if directory_has_files "$SBCTL_SYSTEM"; then
            echo "[ERROR] System directory is not empty."
            echo "Cannot safely restore keys."
            echo "Please inspect manually:"
            echo "$SBCTL_SYSTEM"
            exit 1
        fi

    fi

    sudo mkdir -p "$SBCTL_SYSTEM"

    sudo cp -a "$SBCTL_BACKUP/." "$SBCTL_SYSTEM/"

    local system_guid
    local backup_guid

    system_guid="$(get_guid "$SBCTL_SYSTEM/GUID")"
    backup_guid="$(get_guid "$SBCTL_BACKUP/GUID")"

    if [ -z "$system_guid" ] || [ "$system_guid" != "$backup_guid" ]; then
        echo "[ERROR] Restore verification failed!"
        exit 1
    fi

    echo "[SUCCESS] Secure Boot keys restored."
    echo "[GUID] $system_guid"

}

# =========================
# Generate Secure Boot Keys
# =========================

generate_sbctl_keys() {

    echo ""
    echo "$SEPARATOR"
    echo "          GENERATE SECURE BOOT KEYS"
    echo "$SEPARATOR"
    echo ""

    echo "No Secure Boot keys found."
    echo ""
    echo "The following command will be executed:"
    echo ""
    echo "nix-shell -p sbctl --run 'sudo sbctl create-keys'"
    echo ""

    read -r -p "Generate Secure Boot keys? [y/N]: " answer

    case "$answer" in
        y|Y|yes|YES)

            echo ""
            echo "[RUN] Creating Secure Boot keys..."

            nix-shell -p sbctl --run 'sudo sbctl create-keys'

            local system_guid
            system_guid="$(get_guid "$SBCTL_SYSTEM/GUID")"

            if [ -z "$system_guid" ]; then
                echo "[ERROR] Secure Boot key generation failed."
                exit 1
            fi

            backup_sbctl_keys

            echo ""
            echo "[SUCCESS] Secure Boot initialized."

            ;;

        *)
            echo ""
            echo "[STOP] Secure Boot generation cancelled."
            exit 1
            ;;
    esac

}

# =========================
# Secure Boot Validation
# =========================

secure_boot_setup() {

    local SYSTEM_GUID=""
    local BACKUP_GUID=""

    echo ""
    echo "$SEPARATOR"
    echo "          SECURE BOOT VALIDATION"
    echo "$SEPARATOR"
    echo ""

    SYSTEM_GUID="$(get_guid "$SBCTL_SYSTEM/GUID")"
    BACKUP_GUID="$(get_guid "$SBCTL_BACKUP/GUID")"

    # -------------------------
    # Condition 1
    # Both Empty
    # -------------------------

    if [ -z "$SYSTEM_GUID" ] && [ -z "$BACKUP_GUID" ]; then

        generate_sbctl_keys

    # -------------------------
    # Condition 2
    # System Empty, Backup Exists
    # -------------------------

    elif [ -z "$SYSTEM_GUID" ] && [ -n "$BACKUP_GUID" ]; then

        echo "[FOUND] Backup Secure Boot keys."
        echo "[MISSING] System Secure Boot keys."
        echo ""

        restore_sbctl_keys

    # -------------------------
    # Condition 3
    # System Exists, Backup Empty
    # -------------------------

    elif [ -n "$SYSTEM_GUID" ] && [ -z "$BACKUP_GUID" ]; then

        echo "[FOUND] System Secure Boot keys."
        echo "[MISSING] Backup Secure Boot keys."
        echo ""

        backup_sbctl_keys

    # -------------------------
    # Condition 4 & 5
    # Both Exist
    # -------------------------

    else

        if [ "$SYSTEM_GUID" = "$BACKUP_GUID" ]; then

            echo "[MATCH] Secure Boot GUIDs are identical."
            echo "[SKIP] Secure Boot initialization."
            echo ""

        else

            echo ""
            echo "$SEPARATOR"
            echo "          GUID MISMATCH DETECTED"
            echo "$SEPARATOR"
            echo ""

            echo "System GUID:"
            echo "$SYSTEM_GUID"
            echo ""
            echo "Backup GUID:"
            echo "$BACKUP_GUID"
            echo ""

            echo "[WARNING] Secure Boot keys are different!"
            echo ""
            echo "Manual intervention is required."
            echo ""
            echo "Choose ONE location to remove manually:"
            echo ""
            echo "1. Remove requirements backup:"
            echo "   $SBCTL_BACKUP"
            echo ""
            echo "Command:"
            echo "sudo rm -rf \"$SBCTL_BACKUP\""
            echo ""
            echo "2. Remove system keys:"
            echo "   $SBCTL_SYSTEM"
            echo ""
            echo "Command:"
            echo "sudo rm -rf \"$SBCTL_SYSTEM\""
            echo ""
            echo "After removing one location:"
            echo "./$(basename "$SCRIPT_PATH")"
            echo ""
            echo "The script will synchronize the remaining keys."
            echo ""

            exit 1

        fi

    fi

}

# =========================
# Video Selection & Copy
# =========================

setup_video() {

    echo ""
    echo "$SEPARATOR"
    echo "          VIDEO REQUIREMENTS"
    echo "$SEPARATOR"
    echo ""

    VIDEO_FILE=""

    # -------------------------
    # Priority 1:
    # Any MP4 except login.mp4 and input.mp4
    # Select most recently modified
    # -------------------------

    VIDEO_FILE="$(
        find "$REQUIREMENTS_DIR" \
            -maxdepth 1 \
            -type f \
            -iname '*.mp4' \
            ! -iname 'login.mp4' \
            ! -iname 'input.mp4' \
            -printf '%T@ %p\n' |
        sort -nr |
        head -n 1 |
        cut -d ' ' -f 2-
    )"

    # -------------------------
    # Priority 2:
    # login.mp4
    # -------------------------

    if [ -z "$VIDEO_FILE" ] && [ -f "$REQUIREMENTS_DIR/login.mp4" ]; then

        VIDEO_FILE="$REQUIREMENTS_DIR/login.mp4"

    fi

    # -------------------------
    # Priority 3:
    # input.mp4
    # -------------------------

    if [ -z "$VIDEO_FILE" ] && [ -f "$REQUIREMENTS_DIR/input.mp4" ]; then

        VIDEO_FILE="$REQUIREMENTS_DIR/input.mp4"

    fi

    # -------------------------
    # No video found
    # -------------------------

    if [ -z "$VIDEO_FILE" ]; then

        echo "[SKIP] No MP4 video found."
        echo "Video setup is optional."

        return 0

    fi

    # -------------------------
    # Copy selected video
    # -------------------------

    echo "[FOUND] Video selected:"
    echo "$VIDEO_FILE"
    echo ""

    echo "[COPY] $VIDEO_FILE"
    echo "[TARGET] $VIDEO_TARGET"
    echo ""

    mkdir -p "$(dirname "$VIDEO_TARGET")"

    cp -f "$VIDEO_FILE" "$VIDEO_TARGET"

    echo ""
    echo "[SUCCESS] Video copied."
    echo "[OUTPUT] main-modules/ssdm/hyprland_kath.mp4"
    echo ""

}

# =========================
# Clean And Backup
# =========================

clean_nixos_folder() {

    run echo "Clean $TARGET_DIR except ${SAFE_FILES[*]}..."

    for item in "$TARGET_DIR"/*; do

        skip=false

        for safe_file in "${SAFE_FILES[@]}"; do

            if [ "$item" = "$TARGET_DIR/$safe_file" ]; then
                echo "Skip: $item"
                skip=true
                break
            fi

        done

        $skip && continue

        echo "Delete: $item"
        sudo rm -rf "$item"

    done

    SCRIPT_DIR="$(pwd)"

    copied_any=false

    # Copy hardware-configuration.nix

    if [ -f "$TARGET_DIR/hardware-configuration.nix" ]; then

        run cp "$TARGET_DIR/hardware-configuration.nix" "$SCRIPT_DIR/"
        run echo "Copied hardware-configuration.nix to $SCRIPT_DIR/"

        copied_any=true

    else

        run echo "hardware-configuration.nix not found (skip)"

    fi

    # Copy flake.lock

    if [ -f "$TARGET_DIR/flake.lock" ]; then

        run cp "$TARGET_DIR/flake.lock" "$SCRIPT_DIR/"
        run echo "Copied flake.lock to $SCRIPT_DIR/"

        copied_any=true

    else

        run echo "flake.lock not found (skip)"

    fi

    if [ "$copied_any" = false ]; then

        run echo "WARNING: No config files found, but continuing anyway"

    fi

}

# =========================
# Copying
# =========================

clean_and_update() {

    echo "[2] CLEAN & UPDATE"

    clean_nixos_folder

    # Copy config

    run sudo cp main.nix "$TARGET_DIR/"
    run sudo cp flake.nix "$TARGET_DIR/"
    run sudo cp flake.lock "$TARGET_DIR/"

    if [ -f "$TARGET_DIR/hardware-configuration.nix" ]; then

        run echo "hardware-configuration.nix already exists, skip copy"

    else

        if [ -f "./hardware-configuration.nix" ]; then

            run sudo cp hardware-configuration.nix "$TARGET_DIR/"
            run echo "Copied hardware-configuration.nix to $TARGET_DIR/"

        else

            run echo "WARNING: hardware-configuration.nix not found in current dir"

        fi

    fi

    run sudo cp -r main-modules "$TARGET_DIR/"
    run sudo cp -r flake-modules "$TARGET_DIR/"

    run echo "Next Step"
    run echo "sudo nixos-rebuild switch --flake /etc/nixos#Tutturuu"
    run echo "Done..."

}

# =========================
# Main
# =========================

initialize_requirements

secure_boot_setup

setup_video

clean_and_update