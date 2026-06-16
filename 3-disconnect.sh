#!/usr/bin/env bash
# ==========================================================================
# 3-disconnect.sh  —  DEAUTHENTICATE (tear down PDU session) via QMI
#   Uses the packet-data handle + CID saved by 2-connect.sh.
# ==========================================================================
set -uo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=/dev/null
source "$DIR/qmi.conf"
# shellcheck source=/dev/null
source "$DIR/qmi_lib.sh"

require_root
need qmicli libqmi-utils
check_qmi_dev

# host side first
[ -e "/sys/class/net/$WWAN_IF" ] && teardown_data_if

# stop the bearer over QMI (releases the CID)
stop_network

log "PDU session torn down. Radio is still on."
