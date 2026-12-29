# 02 — Debug journal, 2026‑12‑29 (all attempts, dead ends, and the process‑guardian notes)

Vehicle: Ford SYNC 3.4 (`3.4.21194_PRODUCT`, CN, `MY=16`), WiLink8 WL18xx, FMods mods already installed
(FMods Tools 3.6, Hotspot 1.0, OpenSSH, CanReader…). All debugging was done in the car through a laptop.

## 0. Starting point

* *Settings → Wi‑Fi → Vehicle Hotspot* could not bring up 5 GHz. `hostapd` logs:
  `ENABLE_ROLE ... res = -16` → `tiwdrv_enable_role error` → `Failed to enable Wilink8 chip`.
* `cksum /tmp/tiwlan.bin` = `2739422739` (the 2.4‑only config), even though `/etc/wilan/` ships both ini sets.
* 2.4 GHz workaround (temporary): `hw_mode=g`, `channel=6`, `ieee80211h=0` → `hostapd_ti18xx -B` and `dhcpd`
  started fine, `tiw_sap0=192.168.100.1`, phone could connect while STA stayed associated
  (`beacon=100 dtim=2 aging=300 chan=6 band=0`). Also fixed the iOS/iPadOS "asks for username" by changing
  `wpa_key_mgmt=WPA-PSK WPA-EAP` → `WPA-PSK`.

## 1. First forced dual‑band experiments (RAM only)

Prepared the files `tiwlan_cfg_ti18xx` needs (`/tmp/tiwlan.ini` = `tiwlan_18xx_2_4_&_5GHz.ini`,
`/tmp/roleSta.ini`, `roleAp.ini`, `roleP2pCl.ini`, `tiwlanRegDomain.ini`), ran `tiwlan_cfg_ti18xx`
(`cksum=379764619`), then `/sbin/start_wilink.sh` after killing `io-pkt`. Result:

```
enableRole(): ifmode = 2
beacon=100 dtim=2 aging=300 chan=36 band=1 bandwidth=1
phone connected to Sync3_AP on 5 GHz, IP 192.168.100.51
```

So the hardware does 5 GHz. But `/tmp` is RAM (reboot → back to 2.4G) and it required a full
`io-pkt` restart.

## 2. Runtime `io-pkt` reload inside a boot hook — the dead end that cost hours

Hook: `/fs/mp/scripts/fmods/ap_mode.sh` (started by `launch_fmodslauncher.sh` from `startup_gf.sh`), versions v1–v6:

* reload `io-pkt` + `start_wilink.sh` with dual‑band ini at boot, then restart Wi‑Fi daemons;
* lessons learned the hard way:
  * `io-pkt` is the network stack for **everything**: `NET_WifiConnectionMgr`, `wpa_supplicant_ti18xx`,
    `dhclient`, `sshd` that were already running stay bound to the dead stack → STA loses IP, Wi‑Fi scan list
    stays "searching", `sshd` connection refused;
  * **killing `NET_WifiConnectionMgr` makes the car reboot by itself ~98–100 s later** (Ford watchdog/health
    monitor). v6 did exactly that → reboot loop (`attempt 1` at 21:19:33, `attempt 2` at 21:21:11, ~98 s apart);
  * boot‑loop guard counter (`.dualband_cnt`, skip reload after 2 attempts) stopped the loop, `ap_mode.sh` was
    restored to stock (1804 B), `hostapd.conf` back to 2.4G, everything stable again.
* Conclusion: **never reload io-pkt / kill Wi‑Fi daemons at boot**. The clean fix must make the boot‑time
  config choice itself dual‑band.

### Process / watchdog notes (Ford side)

| Daemon | Role | What happens if you kill it |
|---|---|---|
| `NET_WifiConnectionMgr` | Wi‑Fi manager (scan, connect, UI list, **tiwlan ini selection**) | system watchdog reboots the head unit after ~100 s |
| `io-pkt-v6-hc` | TCP/IP stack + devnp Wi-Fi driver | all bound clients become stale (`wpa_supplicant`, `dhclient`, `sshd`, `hostapd`) |
| `wpa_supplicant_ti18xx` | STA supplicant | STA loses association until restarted |
| `dhclient` (x2 = v4/v6) | DHCP client for `tiw_sta0` | `tiw_sta0` UP but no IPv4 |
| `hostapd_ti18xx` / `dhcpd` | AP + DHCP for `tiw_sap0` | AP gone |
| `sshd` (OpenSSH mod) | remote shell | port 22 refused, needs `enable_ssh.sh` or reboot |

## 3. USB‑only workflow (when the network under test is the transport)

Requirement: **debug Wi‑Fi without depending on Wi‑Fi** (no SSH). Everything goes through a FAT32 USB stick:

* stock `/fs/mp/scripts/usb_installer.sh` (374 B) polls `/pps/qnx/mount/umass0`; when a stick with
  `SyncMyMod/autoinstall.sh` is mounted it runs it;
* we replaced `autoinstall.sh` by a dispatcher: reads `SyncMyMod/action.txt` (comma separated actions:
  `diag | probe | lsapps | grepbin | dumpmgr | dumpscript2 | setmy | set5g | fixinstaller | timeprobe | revert …`),
  writes `SyncMyMod/usb_report.txt` (state + results) and copies dumps to `bootdump*/`;
* on‑screen feedback: `instutility` (FMods full‑screen overlay reading `/fs/tmpfs/status`) +
  `utserviceutility popup /tmp/popup.txt` → `USB TASK RUNNING … PLEASE WAIT` → `USB TASK DONE - SAFE TO REMOVE USB`;
  * pitfall: the dispatcher must **append** to `PATH`/`LD_LIBRARY_PATH`, not overwrite them (the libs for
    `instutility` / `NS_MessageCenter` come from the inherited Ford env) — overwriting made the UI silently dead;
  * pitfall: `instutility` needs the inherited `PATH` too; `utserviceutility popup` returns
    `PopupPackage() 0` when OK;
* pitfall: **Windows FAT write cache** — files written just before unplugging may not be on the stick yet
  (`Write-VolumeCache -DriveLetter E` or "Safely Remove Hardware" avoids "inserted but nothing ran");
* stock `usb_installer.sh` has a `DONE` flag that stays `1` if unplug timing is unlucky → only the first
  insertion after each boot worked. Replaced with our own daemon **`usb_installer` v3** (in `tools/`):
  keeps `cksum(trigger.txt)_cksum(autoinstall.sh)` in `/tmp/usb_last_key`, runs when the key changes, logs
  `RUN/DONE` lines to `/fs/rwdata/fmods/mods/usb_daemon.log`; original saved as `usb_installer.sh.bak_orig`.

## 4. Finding the real selector

1. `hd0t6` full dump: QNX IFS (`imagefs`) + `startup` checksums; `/etc/wilan/*.ini` compressed inside.
   `/proc/boot/.script` (compiled startup script) ends with `sh /fs/mp/scripts/startup_gf.sh`; it never
   mentions wilan/tiwlan.
2. `startup_gf.sh` (775 lines, writable) sources `/tmp/hwid` (`hwid` output), starts `SS_LaunchProcesses`;
   no text script mentions wilink/wifi (grep 0 hits) → binary.
3. `timeprobe` hook at line 2 of `startup_gf.sh`: at t0 (boot second 1) **no** `/tmp/tiwlan*`, no `io-pkt`/wpa/mgr.
   `tp_watch.log` (150 s watcher): `io-pkt/wpa/mgr` appear ~1 s later, `/tmp/tiwlan_18xx.ini` is overwritten
   2.4G and `tiwlan.bin` becomes 2739422739 ~8 s after entry.
4. `grepbin` on `/fs/mp/apps/*`, `bin/sbin/usr…` for `tiwlan_18xx|start_wilink|NET_WifiConnectionMgr` →
   only **`/fs/mp/apps/NET_WifiConnectionMgr`** contains the paths and the decision strings
   (`MY`, `16`, `Only 2.4GHz is supported`, `2.4GHz & 5GHz supported`, `Invalid environment variable MY…`).
5. `hwid` on the car: `MY=16`; `/tmp/ExportRegion.txt`: `REGION=CHN`; `NET_WifiConnectionMgr` reads `MY` from env.
6. Test: `sed` prefix on the `SS_LaunchProcesses` line → `MY=17; export MY; on -p 20 …` → reboot:
   `/tmp/tiwlan.bin` = **379764619** at boot, ini stays dual, hostapd on 5 GHz works.
7. `hostapd.conf`: `hw_mode=a`, `channel=36`, `ieee80211h=0`, `wpa_key_mgmt=WPA-PSK` → 5 GHz AP
   (`chan=36 band=1`), phone connects, internet OK, STA `192.168.137.204` keeps working.

## 5. Leftovers kept on the car (safe, optional)

| Item | Purpose | Remove |
|---|---|---|
| `startup_gf.sh` line 2: `. /fs/rwdata/fmods/mods/tp_probe.sh` | boot probe: pre-places dual-band ini at t0 (belt & braces) + 150 s watcher to `tp_watch.log` | delete the line and `/fs/rwdata/fmods/mods/tp_probe*` (MY=17 line stays) |
| `/fs/rwdata/fmods/mods/tp_watch.log`, `timeprobe.log` | boot timing evidence | delete |
| `usb_installer.sh` v3 (747 B) | robust USB auto‑run with logging (optional) | restore `usb_installer.sh.bak_orig` |
| `hostapd.conf.bak_before_5g` etc. | rollback copies | keep |

## 6. Timeline (2026‑12‑29, UTC+8)

```
17:43  5G hotspot fails; SSH diagnostics (driver ENABLE_ROLE res=-16)
17:53  2.4G hostapd works; hostapd.conf → hw_mode=g ch6; later WPA-EAP prompt fix
18:01-18:30  forced dual-band tests via io-pkt reload (RAM-only success, chan=36 band=1)
18:31-19:30  boot-hook v1..v6 (dualband reload) → stale daemons, sshd dead, watchdog reboot loop
19:30-21:10  USB-only tooling: dispatcher actions, instutility/popup, probe of eMMC hd0t6/hd0t178/hd0t182
21:11-21:45  revert to stock; timeprobe at startup_gf; tp_watch timeline; bootdump of startup_gf/.script
21:51-22:10  lsapps / grepbin → NET_WifiConnectionMgr strings; dumpmgr (hwid MY=16, ExportRegion)
22:11  setmy patch (MY=17) in startup_gf line 749
22:18  reboot → /tmp/tiwlan.bin = 379764619 (dual-band at boot) ✔
22:25  set5g (hw_mode=a ch36) + daemon v3 → enableRole ifmode=2, phone on 5 GHz, internet OK ✔
22:39  power-cycle: SSH recovered, /tmp/tiwlan.bin=379764619, Sync3_AP ch36 band=1 persisted ✔
22:51  scanprobe finds country_code=IT (upstream default) → ch149–165 filtered out for CN iPhone hotspot
22:55  setcn → country_code=CN; reboot → tiwlanRegDomain.bin 18671, AP still ch36 band=1 ✔
22:57  daemon v3 still needs reboot to show UI (usb_daemon.log RUN prev= empty each boot)
22:58  daemon v4 (USB mount-edge trigger + hot swap) deployed; see docs/04-*.md
```

## 7. Two follow‑up bugs found after the 5GHz fix (22:39–22:58)

Both are documented in detail, with evidence and fixes, in `docs/04-usb-daemon-and-country-code.md`:

1. **"Car can't find iPhone 12 in the Wi‑Fi list"** — `country_code=IT` (upstream Hotspot 1.0 default)
   excludes 5 GHz channels 149–165; CN iPhones use ch149 for Personal Hotspot. Fixed by `country_code=CN`
   in `/fs/mp/etc/hostapd.conf` (and in the v1.1 mod). Also: iOS cannot broadcast Personal Hotspot while
   associated with `Sync3_AP` — for wireless CarPlay, forget `Sync3_AP` on the iPhone and enable Personal Hotspot.
2. **"USB loader UI only appears after a reboot"** — daemon v3 deduplicated on
   `cksum(trigger.txt)_cksum(autoinstall.sh)` stored in `/tmp/usb_last_key`. `/tmp` is RAM, so only a reboot
   cleared the key; reinserting the same stick ran nothing and showed no popup. `PopupPackage()` itself always
   succeeded when the script ran. Fixed by **daemon v4** (USB mount‑edge trigger, no cksum key, hot‑swappable
   without reboot).
