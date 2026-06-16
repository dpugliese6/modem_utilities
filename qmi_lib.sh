#!/usr/bin/env bash
# ==========================================================================
# qmi_lib.sh  —  shared helpers for the qmicli variant
# ==========================================================================

log() { printf '[%(%H:%M:%S)T] %s\n' -1 "$*" >&2; }
die() { log "ERROR: $*"; exit 1; }
require_root() { [ "$(id -u)" -eq 0 ] || die "must run as root (use sudo)"; }
need() { command -v "$1" >/dev/null 2>&1 || die "missing tool: $1 (apt install $2)"; }

# qmicli wrapper — always via the qmi-proxy so the WDS client (CID) created
# at connect time survives across separate qmicli invocations.
qmi() { qmicli -p -d "$QMI_DEV" "$@"; }

check_qmi_dev() {
    [ -e "$QMI_DEV" ] || die "$QMI_DEV not found (is qmi_wwan bound? is the module in QMI/PID-9001 mode?)"
    qmi --dms-get-model >/dev/null 2>&1 || die "$QMI_DEV not responding as a QMI device"
}

# Put the qmi_wwan driver into raw-IP mode (must be done with iface down).
ensure_raw_ip() {
    local rp="/sys/class/net/$WWAN_IF/qmi/raw_ip"
    [ -e "$rp" ] || die "no $rp — this isn't the in-kernel qmi_wwan driver. \
If SIMCom's out-of-tree qmi_wwan_simcom is loaded, blacklist it (see README)."
    ip link set "$WWAN_IF" down
    if [ "$(cat "$rp")" != "Y" ]; then
        echo Y > "$rp" || die "could not enable raw_ip"
        log "raw_ip enabled on $WWAN_IF"
    fi
    ip link set "$WWAN_IF" up
}

wait_registered() {
    local deadline=$(( $(date +%s) + REG_TIMEOUT )) out
    log "waiting for network registration..."
    while [ "$(date +%s)" -lt "$deadline" ]; do
        out="$(qmi --nas-get-serving-system 2>/dev/null)"
        printf '%s' "$out" | grep -q "Registration state: 'registered'" && {
            log "registered: $(printf '%s' "$out" | grep -E "Registration state|Description" | tr '\n' ' ')"
            return 0
        }
        sleep 2
    done
    return 1
}

# Build the --wds-start-network argument string from config.
build_start_str() {
    local s="apn='$APN',ip-type=$IP_TYPE"
    if [ "$AUTH_PROTO" != "0" ]; then
        case "$AUTH_PROTO" in
            1) s="$s,auth=pap" ;;
            2) s="$s,auth=chap" ;;
        esac
        s="$s,username='$APN_USER',password='$APN_PASS'"
    fi
    printf '%s' "$s"
}

start_network() {
    local start_str out handle cid
    start_str="$(build_start_str)"
    log "starting network: $start_str"
    out="$(qmi --wds-start-network="$start_str" --client-no-release-cid 2>&1)"
    printf '%s\n' "$out" | grep -iE 'network started|handle|cid|error|failure' >&2 || true

    handle="$(printf '%s' "$out" | grep -oP "Packet data handle: '\K[0-9]+" | head -n1)"
    cid="$(   printf '%s' "$out" | grep -oP "CID: '\K[0-9]+"               | head -n1)"
    if [ -z "$handle" ] || [ -z "$cid" ]; then
        log "could not start network. qmicli said:"; printf '%s\n' "$out" >&2
        return 1
    fi
    printf 'HANDLE=%s\nCID=%s\n' "$handle" "$cid" > "$STATE_FILE"
    log "network started (handle=$handle cid=$cid)"
}

# convert dotted netmask to CIDR prefix length
mask2cidr() {
    local m=$1 bits=0 oct
    IFS=. read -r o1 o2 o3 o4 <<< "$m"
    for oct in "$o1" "$o2" "$o3" "$o4"; do
        case "$oct" in
            255) bits=$((bits+8));; 254) bits=$((bits+7));; 252) bits=$((bits+6));;
            248) bits=$((bits+5));; 240) bits=$((bits+4));; 224) bits=$((bits+3));;
            192) bits=$((bits+2));; 128) bits=$((bits+1));; 0) ;; *) ;;
        esac
    done
    printf '%s' "$bits"
}

# Try DHCP first (udhcpc supports raw-ip for IPv4); else static from QMI.
obtain_ip() {
    if command -v udhcpc >/dev/null 2>&1; then
        log "requesting IP via udhcpc (raw-ip)..."
        udhcpc -q -f -n -i "$WWAN_IF" -t 6 -T 2 && return 0
        log "udhcpc failed, falling back to static from QMI"
    fi
    configure_ip_static_qmi
}

configure_ip_static_qmi() {
    [ -f "$STATE_FILE" ] || { log "no state file for CID"; return 1; }
    # shellcheck source=/dev/null
    source "$STATE_FILE"
    local out ip mask gw dns1 dns2 mtu prefix
    out="$(qmi --client-cid="$CID" --client-no-release-cid --wds-get-current-settings 2>/dev/null)"
    ip="$(  printf '%s' "$out" | grep -oP 'IPv4 address: \K\S+'         | head -n1)"
    mask="$(printf '%s' "$out" | grep -oP 'IPv4 subnet mask: \K\S+'     | head -n1)"
    gw="$(  printf '%s' "$out" | grep -oP 'IPv4 gateway address: \K\S+' | head -n1)"
    dns1="$(printf '%s' "$out" | grep -oP 'IPv4 primary DNS: \K\S+'     | head -n1)"
    dns2="$(printf '%s' "$out" | grep -oP 'IPv4 secondary DNS: \K\S+'   | head -n1)"
    mtu="$( printf '%s' "$out" | grep -oP 'MTU: \K\S+'                  | head -n1)"
    [ -n "$ip" ] || { log "no IPv4 address from QMI:"; printf '%s\n' "$out" >&2; return 1; }

    prefix=$(mask2cidr "${mask:-255.255.255.255}")
    [ -z "$prefix" ] && prefix=32
    log "static config: ip=$ip/$prefix gw=${gw:-none} mtu=${mtu:-default} dns=$dns1 $dns2"

    ip addr flush dev "$WWAN_IF" 2>/dev/null || true
    ip addr add "$ip/$prefix" dev "$WWAN_IF"
    [ -n "$mtu" ] && ip link set "$WWAN_IF" mtu "$mtu" 2>/dev/null || true
    if [ -n "$gw" ]; then ip route replace default via "$gw" dev "$WWAN_IF"
    else ip route replace default dev "$WWAN_IF"; fi

    if [ -n "$dns1" ]; then
        : > /etc/resolv.conf   # adjust if you use systemd-resolved / NetworkManager
        echo "nameserver $dns1" >> /etc/resolv.conf
        [ -n "$dns2" ] && echo "nameserver $dns2" >> /etc/resolv.conf
    fi
}

stop_network() {
    [ -f "$STATE_FILE" ] || { log "no active session recorded ($STATE_FILE)"; return 0; }
    # shellcheck source=/dev/null
    source "$STATE_FILE"
    log "stopping network (handle=$HANDLE cid=$CID)..."
    # no --client-no-release-cid here -> CID is released after stop
    qmi --wds-stop-network="$HANDLE" --client-cid="$CID" 2>&1 | grep -iE 'stopped|disconnect|error' >&2 || true
    rm -f "$STATE_FILE"
}

teardown_data_if() {
    pkill -f "udhcpc.*$WWAN_IF" 2>/dev/null || true
    ip route flush dev "$WWAN_IF" 2>/dev/null || true
    ip addr flush dev "$WWAN_IF"  2>/dev/null || true
    ip link set "$WWAN_IF" down   2>/dev/null || true
}
