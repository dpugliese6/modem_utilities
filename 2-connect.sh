#!/usr/bin/env bash
# ==========================================================================
# 2-connect.sh  —  CREATE PDU SESSION via QMI (ModemManager's method)
#   1. ensure radio on
#   2. set raw-ip mode on qmi_wwan  -> real operator IP on wwan0, no NAT
#   3. wait for registration
#   4. wds-start-network (apn + optional auth); save handle + CID
#   5. obtain IP (udhcpc over raw-ip, else static from QMI)
# ==========================================================================
set -uo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=/dev/null
source "$DIR/qmi.conf"
# shellcheck source=/dev/null
source "$DIR/qmi_lib.sh"

require_root
need qmicli libqmi-utils
need ip iproute2
check_qmi_dev

# 1. radio on (idempotent)
qmi --dms-set-operating-mode=online >/dev/null 2>&1 || true

# 2. raw-ip mode (the key difference vs the $QCRMCALL/NAT path)
ensure_raw_ip

# 3. registration
wait_registered || die "not registered within ${REG_TIMEOUT}s"

# 4. start the packet data session
start_network || die "wds-start-network failed"

sleep 1

# 5. get IP onto wwan0
obtain_ip || die "could not obtain IP on $WWAN_IF"

log "PDU session is UP on $WWAN_IF. Test:  ping -I $WWAN_IF -c3 1.1.1.1"
ip addr show "$WWAN_IF" | grep -E 'inet|state' || true
ip route | grep "$WWAN_IF" || true
