#!/usr/bin/env bash
# ==========================================================================
# 1-airplane-off.sh  —  DISABLE airplane mode (radio ON) via QMI/DMS
#   (this is what ModemManager does: DMS Set Operating Mode = online)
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

log "current operating mode:"
qmi --dms-get-operating-mode | grep -i 'mode' || true

log "setting operating mode = online (airplane OFF)..."
qmi --dms-set-operating-mode=online | grep -i 'success\|operating' || die "failed to set online"

log "airplane mode is OFF."
