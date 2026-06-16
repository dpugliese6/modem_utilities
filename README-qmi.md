# SIMCom SIM8262E-M2 — QMI (qmicli) variant = ModemManager's method

This is the fix for the "strange interface that NATs everything" problem.

## Why the AT/$QCRMCALL version NAT-ed you
`$QCRMCALL` asks the **module** to run its own NDIS/RmNet data call. With
SIMCom's out-of-tree `qmi_wwan_simcom` driver (or QMAP mux), the module hands
your host a private address and NATs to the real cellular IP — double NAT,
odd interface name.

## What ModemManager does (and what this set replicates)
ModemManager talks **QMI** over `/dev/cdc-wdm0` using the **in-kernel
`qmi_wwan`** driver in **raw_ip** mode, via libqmi. The host sets up the
bearer and the **real operator IP lands directly on `wwan0`** — no NAT.
The command-line tool for that is `qmicli`.

No USB-mode switch is needed: this works in the default PID-9001 composition,
the same one your AT scripts already use.

## Files
- `qmi.conf`        — settings (APN, QMI_DEV, WWAN_IF, auth)
- `qmi_lib.sh`      — helpers (sourced; don't run directly)
- `0-setup-qmi.sh`  — ONCE: mask ModemManager, install libqmi-utils, check driver
- `1-airplane-off.sh` — radio ON  (`qmicli --dms-set-operating-mode=online`)
- `2-connect.sh`    — raw-ip + `--wds-start-network` + get IP on wwan0
- `3-disconnect.sh` — `--wds-stop-network` (uses saved handle/CID)
- `4-airplane-on.sh`— radio OFF (`qmicli --dms-set-operating-mode=low-power`)

## Setup
1. `chmod +x *.sh`
2. `sudo ./0-setup-qmi.sh`
   - If it warns that `qmi_wwan_simcom` is loaded, blacklist it so the
     in-kernel `qmi_wwan` binds (that out-of-tree driver is the NAT culprit):
     ```
     echo 'blacklist qmi_wwan_simcom' | sudo tee /etc/modprobe.d/blacklist-simcom.conf
     sudo rmmod qmi_wwan_simcom; sudo modprobe qmi_wwan
     # replug the modem or reboot
     ```
3. Edit `qmi.conf` — set your **APN** (and auth if needed).

## Daily use
```
sudo ./1-airplane-off.sh
sudo ./2-connect.sh
#   ... ip addr show wwan0  -> you should see the carrier IP, not 192.168.x ...
sudo ./3-disconnect.sh
sudo ./4-airplane-on.sh
```

## How it works (the important bits)
- **raw_ip**: `2-connect.sh` brings `wwan0` down, writes `Y` to
  `/sys/class/net/wwan0/qmi/raw_ip`, brings it back up. This is mandatory for
  these Qualcomm modems and is exactly what MM does.
- **session state**: `--wds-start-network` returns a *packet-data handle* and
  a *client CID*. These are saved to `/run/simcom-qmi-state` (via the
  `qmi-proxy`, `-p`) so `3-disconnect.sh` can stop the right session with
  `--wds-stop-network=HANDLE --client-cid=CID`.
- **IP**: tries `udhcpc` first (it supports raw-ip for IPv4 and auto-sets
  route + DNS); if no DHCP client, it reads `--wds-get-current-settings` and
  configures the address/route/DNS statically.
- **airplane mode**: QMI DMS operating mode `online` / `low-power` — the same
  mechanism MM uses, no AT port involved.

## Notes
- IPv4 only by default (`IP_TYPE=4`). For IPv6 set `IP_TYPE=6`; dual-stack
  needs two bearers.
- DNS is written to `/etc/resolv.conf`; adapt for systemd-resolved / NM.
- Keep ModemManager masked. If it runs, it will open `/dev/cdc-wdm0` and
  fight your scripts (and re-create its own connection).