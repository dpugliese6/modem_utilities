# SIMCom 8262e 5G modem on Ubuntu 

Drive a SIMCom 5G module on Ubuntu **without ModemManager**, using four small scripts:

1. **airplane off** — turn the radio on
2. **connect** — create the PDU session (set APN, authenticate, get an IP)
3. **disconnect** — tear the PDU session down
4. **airplane on** — turn the radio off

> Tested on Ubuntu 24.04 with a SIM8262E‑M2 (Qualcomm Snapdragon X62).

---

## 1. Prerequisites

```bash
sudo apt update
sudo apt install -y libqmi-utils udhcpc minicom
```

All scripts must run as **root** (`sudo`).

---

## 2. Identify the modem and its current USB mode

```bash
lsusb | grep -i 1e0e      # SIMCom VID is 1e0e; the PID after it is the mode
lsusb -t                  # which driver is bound to each interface
ip link                   # interface name
ls /dev/ttyUSB* /dev/cdc-wdm* 2>/dev/null
```

The number after `1e0e:` tells you the composition:

| PID  | Composition                         | Kernel driver | Interface     | Control node     |
|------|-------------------------------------|---------------|---------------|------------------|
| 9001 | Diag, NMEA, AT, Modem, Audio, RmNet | `qmi_wwan`    | `wwan0`       | `/dev/cdc-wdm0` (QMI)  |
| 9003 | Diag, NMEA, AT, Modem, Audio, MBIM  | `cdc_mbim`    | `wwan0`       | `/dev/cdc-wdm0` (MBIM) |
| 9011 | RNDIS                               | `rndis_host`  | `usb0`/`enx…` | none (modem NATs) |
| 9018 | ECM                                 | `cdc_ether`   | `usb0`/`enx…` | none (modem NATs) |

If you see **9011 or 9018**, the modem presents only a NAT‑ing Ethernet device
(an `enx…`/`usb0` interface, private IP) and there is **no `/dev/cdc-wdm*`
node** for `qmicli`/`mbimcli` to use. Switch to QMI or MBIM first (next step).

---

## 3. Switch the USB composition (if needed)

Send AT commands over the AT port. The AT port is usually `/dev/ttyUSB2`
(try `/dev/ttyUSB3` if that one doesn't reply `OK` to `AT`):

```bash
sudo minicom -D /dev/ttyUSB2
```

Then, change mode with:

```text
# SIM82xx / SIM83xx (Snapdragon X62, e.g. SIM8262E):
AT+CUSBCFG=usbid,1e0e,9001      # 9001 = QMI, 9003 = MBIM, 9011 = RNDIS
AT+CRESET
```

The module re‑enumerates after the reset. Verify:

```bash
lsusb | grep -i 1e0e            # expect 1e0e:9001 (QMI) or 1e0e:9003 (MBIM)
ls /dev/cdc-wdm*                # expect /dev/cdc-wdm0
ip link                         # expect wwan0
sudo qmicli -d /dev/cdc-wdm0 --dms-get-model     # QMI mode sanity check
```

The setting is persistent across reboots.

---

## 4. Disable ModemManager

These scripts manage the modem directly, so ModemManager must not hold the
control device open. `0-setup-qmi.sh` does this for you, but you can also do
it manually:

```bash
sudo systemctl stop ModemManager
sudo systemctl disable ModemManager
sudo systemctl mask ModemManager        # strongest: prevents auto‑restart
```

To restore it later: `sudo systemctl unmask ModemManager && sudo systemctl enable --now ModemManager`.

---

## 5. Configure and run

Add execution permissions with:

```bash
chmod +x *.sh

# one-time: mask ModemManager, install tools, sanity-check the driver
sudo ./0-setup-qmi.sh

# edit the config: set your operator's APN (and auth if required)
nano qmi.conf
```

Daily use:

```bash
sudo ./1-airplane-off.sh     # radio on
sudo ./2-connect.sh          # connect — assigns the operator IP to wwan0
sudo ./3-disconnect.sh       # disconnect
sudo ./4-airplane-on.sh      # radio off
```

Check the result:

```bash
ip addr show wwan0           # should show the carrier-assigned IP (not 192.168.x)
ping -I wwan0 -c3 1.1.1.1
```

### Key configuration values (`*.conf`)

| Key             | Meaning                                             |
|-----------------|-----------------------------------------------------|
| `APN`           | your operator's APN (**required**)                  |
| `AUTH_PROTO`    | `0` none, `1` PAP, `2` CHAP                         |
| `APN_USER` / `APN_PASS` | credentials if `AUTH_PROTO` ≠ 0             |
| `WWAN_IF`       | data interface, usually `wwan0`                     |
| `QMI_DEV` / `MBIM_DEV` | control node, usually `/dev/cdc-wdm0`        |
| `IP_TYPE`       | (qmi) `4` for IPv4, `6` for IPv6                    |
