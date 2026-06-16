#!/usr/bin/env bash
# ==========================================================================
# 4-airplane-on.sh  —  ENABLE airplane mode (radio OFF) via QMI/DMS
#   DMS Set Operating Mode = low-power  (== flight mode; SIM stays powered)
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

# drop any live session first
if [ -f "$STATE_FILE" ] || { [ -e "/sys/class/net/$WWAN_IF" ] && ip addr show "$WWAN_IF" | grep -q 'inet '; }; then
    log "tearing down active session first..."
    teardown_data_if
    stop_network
fi

log "setting operating mode = low-power (airplane ON)..."
qmi --dms-set-operating-mode=low-power | grep -i 'success\|operating' || die "failed to set low-power"

log "airplane mode is ON."
