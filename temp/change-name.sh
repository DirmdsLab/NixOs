#!/usr/bin/env bash

set -e

# =========================
# Directory
# =========================

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(dirname "$SCRIPT_DIR")"

# =========================
# Default Values
# =========================

DEFAULT_USERNAME="tutturuu"
DEFAULT_HOSTNAME="Tutturuu"

CURRENT_USERNAME="$(whoami)"
CURRENT_HOSTNAME="$(hostname)"

# =========================
# Files
# =========================

USERNAME_FILES=(
    "$ROOT_DIR/main-modules/user/user.nix"
    "$ROOT_DIR/main-modules/virt-manager/vm.nix"
    "$ROOT_DIR/temp/live.nix"
)

HOSTNAME_FILES=(
    "$ROOT_DIR/flake.nix"
    "$ROOT_DIR/main.nix"
    "$ROOT_DIR/setup.sh"
    "$ROOT_DIR/temp/live.nix"
)

# =========================
# Functions
# =========================

escape_sed() {
    printf '%s' "$1" | sed 's/[\/&|\\]/\\&/g'
}

replace_text() {
    local old_text="$1"
    local new_text="$2"
    shift 2

    local escaped_old
    local escaped_new

    escaped_old="$(escape_sed "$old_text")"
    escaped_new="$(escape_sed "$new_text")"

    for file in "$@"; do
        if [[ ! -f "$file" ]]; then
            echo "[ERROR] File not found: $file"
            return 1
        fi

        sed -i "s|${escaped_old}|${escaped_new}|g" "$file"

        echo "[UPDATED] ${file#"$ROOT_DIR"/}"
    done
}

# =========================
# Display
# =========================

show_info() {
    clear

    echo "======================================"
    echo "          NIXOS NAME MANAGER"
    echo "======================================"
    echo ""

    echo "Current username : $CURRENT_USERNAME"
    echo "Current hostname : $CURRENT_HOSTNAME"
    echo ""
    echo "Default repo username : $DEFAULT_USERNAME"
    echo "Default repo hostname : $DEFAULT_HOSTNAME"
    echo ""

    echo "======================================"
    echo "              MENU"
    echo "======================================"
    echo ""
    echo "1. Change username"
    echo "2. Change hostname"
    echo "3. Exit"
    echo ""
}

# =========================
# Main
# =========================

while true; do
    show_info

    read -r -p "Choose option [1-3]: " choice

    case "$choice" in
        1)
            echo ""
            read -r -p "New username: " new_username

            if [[ -z "$new_username" ]]; then
                echo "[ERROR] Username cannot be empty."
                read -r -p "Press Enter to continue..."
                continue
            fi

            echo ""
            echo "Changing username:"
            echo "$DEFAULT_USERNAME -> $new_username"
            echo ""

            read -r -p "Confirm? [y/N]: " confirm

            if [[ "$confirm" =~ ^[Yy]$ ]]; then
                replace_text \
                    "$DEFAULT_USERNAME" \
                    "$new_username" \
                    "${USERNAME_FILES[@]}"

                echo ""
                echo "[SUCCESS] Username updated."
            else
                echo "[CANCELLED]"
            fi

            read -r -p "Press Enter to continue..."
            ;;

        2)
            echo ""
            read -r -p "New hostname: " new_hostname

            if [[ -z "$new_hostname" ]]; then
                echo "[ERROR] Hostname cannot be empty."
                read -r -p "Press Enter to continue..."
                continue
            fi

            echo ""
            echo "Changing hostname:"
            echo "$DEFAULT_HOSTNAME -> $new_hostname"
            echo ""

            read -r -p "Confirm? [y/N]: " confirm

            if [[ "$confirm" =~ ^[Yy]$ ]]; then
                replace_text \
                    "$DEFAULT_HOSTNAME" \
                    "$new_hostname" \
                    "${HOSTNAME_FILES[@]}"

                echo ""
                echo "[SUCCESS] Hostname updated."
            else
                echo "[CANCELLED]"
            fi

            read -r -p "Press Enter to continue..."
            ;;

        3)
            echo ""
            echo "Exiting..."
            exit 0
            ;;

        *)
            echo ""
            echo "[ERROR] Invalid option."
            read -r -p "Press Enter to continue..."
            ;;
    esac
done