#!/usr/bin/env bash
set +x
set -o pipefail

script_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
source "$script_dir/lib/common.sh"
source "$script_dir/lib/keychain.sh"
source "$script_dir/lib/portal.sh"
source "$script_dir/lib/vpn.sh"
source "$script_dir/lib/monitor.sh"

portal='https://hotspot.sbu.ac.ir'
keychain_service='ir.ac.sbu.hotspot.cli'
unset credentials password encoded
curl_opts=(--silent --fail --connect-timeout 3 --max-time 5 --noproxy '*')
reset_at='00:00'
delay=15
interval=5
vpn_helper=''
vpn_paused=()
vpn_restore_due=0
stop_requested=0

mode=${1:-login}
if (( $# )); then shift; fi
options=()
while (( $# )); do
    if [[ $1 == --vpn-helper ]]; then
        (( $# >= 2 )) && [[ -f $2 && -x $2 ]] || die 'Provide a path to an executable VPN helper.'
        vpn_helper=$2
        [[ $vpn_helper == /* ]] || vpn_helper="./$vpn_helper"
        shift 2
    else
        options+=("$1")
        shift
    fi
done
set -- "${options[@]}"

trap 'if (( ${#vpn_paused[@]} )); then printf "%s\n" "VPN still needs to be reconnected." >&2; fi' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'stop_requested=1' USR1

case $mode in
    __credentials-status)
        security find-generic-password -s "$keychain_service" -a portal >/dev/null 2>&1
        ;;
    __read-account)
        [[ ${SBU_APP_WORKER:-} == 1 && $# == 0 ]] || exit 1
        load_credentials || exit 1
        LC_ALL=C
        (( ${#username} <= 512 && ${#password} <= 4096 )) || exit 1
        printf '%s\n%s' "$username" "$password"
        unset username password
        ;;
    setup)
        (( $# == 0 )) || die 'The setup command does not accept extra options.'
        save_credentials || die 'Failed to save credentials in macOS Keychain.'
        printf 'Credentials saved.\n'
        ;;
    login)
        (( $# == 0 )) || die 'Use the setup command to save your username and password.'
        if signed_in; then
            printf 'Already signed in to the portal.\n'
        else
            load_credentials || die 'Run "./scripts/sbu-hotspot.sh setup" first.'
            unset password
            vpn_pause || exit 1
            login_portal || die 'Login could not be confirmed. Check your campus Wi-Fi connection and credentials.'
            printf 'Portal login confirmed.\n'
            vpn_restore || exit 1
        fi
        ;;
    logout)
        (( $# == 0 )) || die 'The logout command does not accept extra options.'
        vpn_pause || exit 1
        if ! logout_portal; then
            vpn_restore
