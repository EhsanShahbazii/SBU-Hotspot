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

