# 04 — Two follow‑up bugs: USB loader UI & missing iPhone 12 in the Wi‑Fi list

Both were found on the real car after the `MY=17` 5GHz fix was working (2026‑12‑29, 22:39–22:58).
Neither is a WL18xx hardware issue. Both are configuration/daemon bugs with small, reversible fixes.

---

## Issue A — "iPhone 12 is not in the car's Wi‑Fi list" (`country_code=IT`)

### Symptom

The car's `Sync3_AP` was up on 5 GHz / channel 36 (`beacon=100 dtim=2 aging=300 chan=36 band=1`),
dual‑band `tiwlan.bin` checksum `379764619` was loaded at boot, yet the iPhone 12 Personal Hotspot —
which **had** appeared in the Wi‑Fi list earlier — disappeared from the list.

### Root cause

`/fs/mp/etc/hostapd.conf` still carried the upstream Hotspot 1.0 default:

```ini
country_code=IT
ieee80211d=1
```

`IT` is ETSI (Europe). From `/tmp/tiwlanRegDomain.ini` (TI WL18xx regulatory domain file):

| Country | 2.4 GHz | 5 GHz channels |
|---|---|---|
| `IT` (ETSI) | 1–13 | 36–48, 52–64, 100–140 (**no 149–165**) |
| `CN` (China) | 1–13 | 36–48, 52–64, **149–153–157–161–165** |

`NET_WifiConnectionMgr` uses the country code (`COUNTRY` env / `/tmp/tiwlanRegDomain.ini`,
`CheckWiFiCountryCodeInRegDomain`, `Set country: %s` via `wlan_cu_ti18xx -m -s`) to build the
`wpa_supplicant_ti18xx.conf` country and filter scan results:

```
SCAN: 2.4Ghz Band - [%d]
SCAN: 5Ghz Band  - [%d]
country=%s
/tmp/tiwlanRegDomain.ini
```

Chinese iPhones typically put Personal Hotspot on 5 GHz **channel 149** (non‑DFS, preferred by iOS in CN).
With `country_code=IT`, WL18xx drops ch149–165 from the active scan set → iPhone 12 is invisible.

### Fix

```sh
# /fs/mp/etc/hostapd.conf (and hotspot-mod-v1.1/SyncMyMod/files/other/hostapd.conf)
sed -i 's/^country_code=.*/country_code=CN/' /fs/mp/etc/hostapd.conf
# backup before: /fs/rwdata/fmods/mods/hostapd.conf.bak_before_cn
# reboot (hostapd reads country_code at start)
```

Verified after reboot: `country_code=CN`, `tiwlanRegDomain.bin file size = 18671`,
`beacon=100 dtim=2 aging=300 chan=36 band=1`, `tiw_sap0=192.168.100.1`, `tiw_sta0=192.168.137.5`.
Outside China, set `country_code` to your actual ISO‑3166‑1 country (e.g. `US`, `IT`, `DE`) — `CN` is only
needed to see CN‑region 5 GHz hotspots on ch149–165.

### Wireless CarPlay note (important)

For wireless CarPlay the **iPhone must be the AP** (Personal Hotspot) and SYNC 3 the STA. If the iPhone
is currently associated with `Sync3_AP`, iOS will not broadcast its own Personal Hotspot (single radio cannot
be AP and STA at the same time), so it will not appear in the car's Wi‑Fi list either. On the iPhone:
forget `Sync3_AP`, turn on Personal Hotspot, then scan from *Settings → Wi‑Fi* in the car.

---

## Issue B — "USB loader UI only shows up after rebooting the head unit"

### Symptom

With the custom USB auto‑run daemon installed, inserting the stick after a reboot produced the FMods
overlay (`USB TASK RUNNING ... PLEASE WAIT`) and `USB TASK DONE - SAFE TO REMOVE USB` popup, but unplugging
and reinserting the **same** stick without rebooting produced no UI at all.

### Root cause

The stock `/fs/mp/scripts/usb_installer.sh` (374 B) has a `DONE` flag that can stick at `1`. Our first
replacement (**v3**, `tools/usb_installer_v3.sh`) avoided that by keying on content:

```sh
KEY=${T}_${S}          # cksum(trigger.txt)_cksum(autoinstall.sh)
PREV=$(cat /tmp/usb_last_key)
if [ "$KEY" != "$PREV" ]; then sh "$USB_INSTL_SCRIPT"; echo "$KEY" > "$LAST"; fi
```

`/tmp` is RAM. Rebooting clears `/tmp/usb_last_key`, so the **first** insertion after each boot always ran.
Reinserting the same stick within the same boot kept `KEY == PREV` → skipped → no script, no popup.

Evidence from `/fs/rwdata/fmods/mods/usb_daemon.log`:

```
22:25:24 RUN key=288606484_1545089680 prev=
22:39:28 RUN key=288606484_1545089680 prev=
22:52:33 RUN key=500856330_288863703 prev=288606484_1545089680   (no DONE - unplugged mid-run)
22:54:53 RUN key=500856330_288863703 prev=                      (after reboot)
22:57:32 RUN key=500856330_288863703 prev=                      (after reboot)
```

Every successful `RUN` had `prev=` empty (post‑reboot), while the run with a non‑empty `prev` was the
only one that changed the files and got interrupted. Meanwhile the popup mechanism itself was healthy:

```
PopupPackage() +
File size = 35
Data = USB TASK DONE - SAFE TO REMOVE USB
0 = PopupPackage() -
```

So the UI failure was purely a **trigger** problem, not a `instutility` / `utserviceutility` problem.

### Fix — daemon v4 (`tools/usb_installer_v4.sh`)

Replace cksum deduplication with **USB mount‑edge detection**:

```sh
#!/bin/sh
# USB autoinstall daemon v4: trigger on every USB mount edge
USB_INSTL_SCRIPT=/fs/usb0/SyncMyMod/autoinstall.sh
TRIG=/fs/usb0/SyncMyMod/trigger.txt
LOG=/fs/rwdata/fmods/mods/usb_daemon.log
PRESENT=0
[ -f "$TRIG" ] && PRESENT=1
while true; do
  if [ -f "$TRIG" ] && [ -f "$USB_INSTL_SCRIPT" ]; then
    if [ "$PRESENT" = "0" ]; then
      PRESENT=1
      echo "$(date) RUN mount-edge" >> $LOG
      chmod a+x "$USB_INSTL_SCRIPT" 2>/dev/null
      sh "$USB_INSTL_SCRIPT"
      echo "$(date) DONE rc=$?" >> $LOG
      sync
    fi
  else
    PRESENT=0
  fi
  sleep 2
done
```

* Every unplug → `PRESENT=0`; every reinsert → `PRESENT=0→1` → runs once. No `/tmp` key, no reboot needed.
* One insertion runs at most once (no repeated popups while the stick stays in).
* Can be **hot‑swapped without reboot** from a USB script: compare `cksum` of
  `/fs/mp/scripts/usb_installer.sh` with `usb_installer_v4.sh`, copy if different under
  `remount_rw.sh`/`remount_ro.sh`, `slay` the old daemon PID from `pidin ar`, then
  `on /bin/sh /fs/mp/scripts/usb_installer.sh >/dev/null 2>&1 &`. Because the stick is already mounted
  when the new daemon starts, `PRESENT=1` prevents an immediate duplicate run.

### UI reminders (still valid)

* `autoinstall.sh` must **append** to `PATH` / `LD_LIBRARY_PATH`, never overwrite: `instutility` and
  `NS_MessageCenter` need Ford's inherited lib dirs (`/fs/mp/fordhmi/lib`, `/apps/lib`, …).
* Flush the FAT32 volume on Windows before unplugging (`Write-VolumeCache -DriveLetter E`), or QNX may
  read stale files / miss the trigger.

---

## Rollback

```sh
cp /fs/rwdata/fmods/mods/usb_installer.sh.bak_orig /fs/mp/scripts/usb_installer.sh   # stock daemon
cp /fs/rwdata/fmods/mods/hostapd.conf.bak_before_cn /fs/mp/etc/hostapd.conf          # IT country
```
