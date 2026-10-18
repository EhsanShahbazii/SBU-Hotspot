#!/usr/bin/env bash

die() {
    printf '%s\n' "$*" >&2
    exit 1
}

normalize_digits() {
    local value=$1
    value=${value//۰/0}; value=${value//۱/1}; value=${value//۲/2}
    value=${value//۳/3}; value=${value//۴/4}; value=${value//۵/5}
    value=${value//۶/6}; value=${value//۷/7}; value=${value//۸/8}
    printf '%s' "${value//۹/9}"
}

usage() {
    cat <<'EOF'
Usage:
  ./scripts/sbu-hotspot.sh setup              Save or update SBU username and password in macOS Keychain
  ./scripts/sbu-hotspot.sh login              Sign in once (default when no command is given)
  ./scripts/sbu-hotspot.sh logout             Sign out from the campus portal
  ./scripts/sbu-hotspot.sh monitor            Auto-recover connection and reset daily at 00:00
  ./scripts/sbu-hotspot.sh monitor --reset-at 00:00 --delay 15 --interval 5

Options:
  --reset-at HH:MM        Daily logout/login time in 24-hour local macOS time
  --delay SECONDS         Wait time between logout and login in seconds (0-3600)
  --interval SECONDS      Connection check interval in seconds (1-3600)
  --no-schedule           Only auto-recover on disconnect (disable daily reset)
  --vpn-helper PATH       Path to a custom VPN control executable

Happ and built-in macOS VPN profiles are detected automatically. A custom helper
must support `status`, `stop`, and `start` subcommands (`status` exit 0 = connected, 1 = disconnected).

For monitoring, the Mac must remain awake while the script is running.
EOF
}
