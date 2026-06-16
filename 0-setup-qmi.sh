#!/usr/bin/env bash
# ==========================================================================
# 0-setup-qmi.sh  —  run ONCE
#   1. stop/disable/mask ModemManager
#   2. install libqmi-utils (+ udhcpc via busybox, optional)
#   3. sanity-check that the in-kernel qmi_wwan driver owns the device
#      (NOT the NAT-ing out-of-tree qmi_wwan_simcom driver)
# ==========================================================================
set -uo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=/dev/null
source "$DIR/qmi.conf"
# shellcheck source=/dev/null
source "$DIR/qmi_lib.sh"

require_root

log "stopping/disabling/masking ModemManager..."
systemctl stop ModemManager 2>/dev/null || true
systemctl disable ModemManager 2>/dev/null || true
systemctl mask ModemManager 2>/dev/null || true

if ! command -v qmicli >/dev/null 2>&1; then
    log "installing libqmi-utils..."
    apt-get update -y && apt-get install -y libqmi-utils || die "could not install libqmi-utils"
fi
command -v udhcpc >/dev/null 2>&1 || log "tip: 'apt install udhcpc' (or busybox) enables DHCP; otherwise static-from-QMI is used"

log "loaded qmi drivers:"
lsmod | grep -E 'qmi_wwan' || log "(qmi_wwan not in lsmod yet)"

if lsmod | grep -q 'qmi_wwan_simcom'; then
    cat <<'WARN'

WARNING: the out-of-tree 'qmi_wwan_simcom' driver is loaded. That driver is
what produces the NAT-ed private interface. To use the same path as
ModemManager (real operator IP on wwan0), blacklist it so the in-kernel
'qmi_wwan' binds instead:

    echo 'blacklist qmi_wwan_simcom' | sudo tee /etc/modprobe.d/blacklist-simcom.conf
    sudo rmmod qmi_wwan_simcom 2>/dev/null
    sudo modprobe qmi_wwan
    # then replug the modem or reboot

WARN
fi

check_qmi_dev
log "WWAN interface reported by QMI: $(qmi --get-wwan-iface 2>/dev/null || echo '?')"
log "expected data format: $(qmi --get-expected-data-format 2>/dev/null || echo '?')"

cat <<'NOTE'

Done. Now edit qmi.conf (set APN), then:
  ./1-airplane-off.sh
  ./2-connect.sh
  ./3-disconnect.sh
  ./4-airplane-on.sh
NOTE
