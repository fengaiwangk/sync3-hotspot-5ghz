# SYNC 3 5GHz Hotspot Fix — Dual-Band Wi‑Fi for every WL18xx unit

> TL;DR — **5GHz is not a chip lottery. Every SYNC 3 WL18xx (TI WiLink 8) unit supports dual‑band.**
> What disables it is the **model year (`MY`) baked into the eMMC image**: `NET_WifiConnectionMgr` reads the `MY`
> environment variable (produced by `hwid`) and on `MY=16` it logs *"Only 2.4GHz is supported"* and loads the
> 2.4GHz‑only `tiwlan_18xx.ini` / `tiwlan_18xx_2_4GHZ.bin`.
> Exporting `MY=17` before `SS_LaunchProcesses` in `/fs/mp/scripts/startup_gf.sh` makes it load the dual‑band
> config at boot — no driver reload, no daemon restarts, no watchdog reboot.
> Confirmed on a real car: `Sync3_AP` on **5 GHz / channel 36**, phone connects and browses.

This repository contains:

| Path | What |
|---|---|
| `hotspot-mod-v1.1/` | **Updated FMods "Sync 3 Hotspot" mod (v1.1)** — drop‑in USB installer that installs Hotspot 1.0 **plus** the 5GHz boot patch + fixed `hostapd.conf` |
| `patches/hotspot-v1.0-to-v1.1.patch` | Unified diff vs the original Hotspot 1.0 (what the upstream author needs to merge) |
| `docs/01-root-cause.md` | Full reverse‑engineering evidence (why 5GHz failed, how `MY` selects the ini) |
| `docs/02-debug-journal.md` | Everything that was tried on 2026‑12‑29, including the **USB process guardian** and the dead‑ends (runtime `io-pkt` reload, watchdog reboots) |
| `docs/03-hotspot-mod-changes.md` | What changed in Hotspot v1.1, merge/verify/rollback notes for the upstream author |
| `docs/04-usb-daemon-and-country-code.md` | **Two follow‑up fixes**: `country_code=CN` (iPhone 12 / wireless CarPlay scan on ch149) and USB loader UI without reboot |
| `tools/usb_installer_v4.sh` | **Recommended** USB auto‑run daemon: mount‑edge trigger, no reboot needed |
| `tools/usb_installer_v3.sh` | Superseded cksum‑key daemon (kept for history) |

---

## 1. Root cause in one paragraph

`/fs/mp/scripts/startup_gf.sh` reads `hwid` into `/tmp/hwid` and exports `MY`. Later it starts Ford's process
launcher: `on -p 20 $GF_ROOT/apps/SS_LaunchProcesses ...`. `SS_LaunchProcesses` starts `NET_WifiConnectionMgr`,
which does (strings from the binary):

```
MY
HW Variant, MY %s
16
Only 2.4GHz is supported
/tmp/tiwlan_18xx_2_4GHz.ini          → /tmp/tiwlan_18xx.ini
/lib/firmware/ti18xx/tiwlan_18xx_2_4GHZ.bin → /tmp/tiwlan.bin
2.4GHz & 5GHz supported
/tmp/tiwlan_18xx_2_4_&_5GHz.ini      → /tmp/tiwlan_18xx.ini
/lib/firmware/ti18xx/tiwlan_18xx_2_4_&_5GHZ.bin → /tmp/tiwlan.bin
Invalid environment variable MY, load with default: 2.4GHz is supported
```

* `MY == "16"` → **2.4GHz only** (this is what SYNC 3.4 `21194_PRODUCT` / CN images report: `hwid` → `MY=16`)
* any other accepted value (e.g. `17`) → **2.4GHz & 5GHz**
* missing → default 2.4GHz

The 5GHz hardware is there — same `devnp-ti18xx_omap5.so`, same WL18xx firmware; the two 684‑byte configs only
differ by `NumberOfAssembledAnt5` (00 vs 01). The "some chips don't support 5GHz" theory is wrong: it is the
**year in the image**, not the silicon.

**The fix** (one line in a writable file):

```sh
# /fs/mp/scripts/startup_gf.sh  (line 749 on 3.4.21194_PRODUCT)
MY=17; export MY; on -p 20  $GF_ROOT/apps/SS_LaunchProcesses -m 0xFC000308 -b $LAUNCHER_BOOTMODE > /dev/null 2>&1 &
```

After reboot: `/tmp/tiwlan.bin` checksum is `379764619` (dual‑band, instead of `2739422739` 2.4‑only),
`enableRole(): ifmode = 2`, hostapd `hw_mode=a` / `channel=36` comes up, `Sync3_AP` is a 5GHz AP, STA
(`tiw_sta0`) still connects to the upstream hotspot and NAT shares internet.

---

## 2. Install (Hotspot v1.1 USB mod)

1. Copy the folder `hotspot-mod-v1.1/` to the root of a FAT32 USB stick (it must contain `SyncMyMod/` and
   `DONTINDX.MSA`), like the original FMods mod packages.
2. Plug the stick into the car. FMods USB installer runs `SyncMyMod/autoinstall.sh`:
   * copies the fixed `hostapd.conf` (5 GHz ch 36, **`country_code=CN`** — see §2b below, `ieee80211h=0`,
     **`wpa_key_mgmt=WPA-PSK`** — fixes the "asks for username" WPA‑EAP prompt) and `ap_mode.sh`;
   * patches `dynamic-view-descriptor.json`, `InternetWifiSettings.qml` and `pf`/`dhcpd` confs (from original 1.0);
   * **adds `MY=17; export MY;` before `SS_LaunchProcesses` in `/fs/mp/scripts/startup_gf.sh`** (backup:
     `/fs/rwdata/fmods/mods/startup_gf.sh.bak_before_hotspot`);
   * adds `SYNC3_HOTSPOT` to `/fs/mp/etc/installed_mods.txt`.
3. Remove the stick → car reboots. Open *Settings → Wi‑Fi → Vehicle Hotspot* and turn it on (SSID `Sync3_AP`,
   password `12345678`). In the phone Wi‑Fi details you should see **5 GHz / channel 36**.

Already installed Hotspot 1.0? The v1.1 installer refuses ("already installed"). Apply the two edits manually
instead — see `docs/03-hotspot-mod-changes.md` (that's all the patch does):

```sh
# 1) boot patch (once, persistent)
cp /fs/mp/scripts/startup_gf.sh /fs/rwdata/fmods/mods/startup_gf.sh.bak_before_hotspot
sed -i 's#^on -p 20  \$GF_ROOT/apps/SS_LaunchProcesses#MY=17; export MY; on -p 20  $GF_ROOT/apps/SS_LaunchProcesses#' /fs/mp/scripts/startup_gf.sh
# 2) hostapd.conf: country_code=CN, hw_mode=a, channel=36, ieee80211h=0, wpa_key_mgmt=WPA-PSK
```

### 2b. Two follow‑up fixes (also in v1.1)

**iPhone 12 / wireless CarPlay not appearing in the Wi‑Fi list.** Upstream Hotspot 1.0 ships
`country_code=IT` (ETSI, no 5 GHz ch149–165). Chinese iPhones put Personal Hotspot on ch149, which
`NET_WifiConnectionMgr` filters out via `/tmp/tiwlanRegDomain.ini`. Changing `country_code=CN` in
`/fs/mp/etc/hostapd.conf` (allowed: 36–48, 52–64, 149–165) fixes it. Also remember: for wireless CarPlay the
iPhone must **not** be connected to `Sync3_AP` — forget `Sync3_AP` on the iPhone and enable Personal Hotspot.
Full evidence: `docs/04-usb-daemon-and-country-code.md`.

**USB loader UI only appears after a reboot.** The v3 diagnostic daemon deduplicated on a cksum key stored
in `/tmp/usb_last_key`; since `/tmp` is RAM, reinserting the same stick did nothing until reboot.
`tools/usb_installer_v4.sh` triggers on the USB mount edge (unplug → reinsert always runs once), and can be
hot‑swapped from a USB script without rebooting the head unit. Full log evidence + hot‑swap snippet:
`docs/04-usb-daemon-and-country-code.md`.

## 3. Verify

```
# after reboot (read from /fs or via U盘 report)
cksum /tmp/tiwlan.bin           → 379764619  (dual-band; 2739422739 = 2.4GHz only)
sloginfo | grep enableRole      → enableRole(): ifmode = 2
sloginfo | grep beacon=         → beacon=100 ... chan=36 band=1
ifconfig tiw_sap0               → UP, 192.168.100.1
ifconfig tiw_sta0               → UP, 192.168.137.x (upstream hotspot)
```

Rollback: restore `startup_gf.sh.bak_before_hotspot` / `hostapd.conf` backup
(`/fs/rwdata/fmods/mods/hostapd.conf.bak_before_5g`) and reboot. The original `ap_mode.sh` (1804 bytes) is
untouched by the boot patch.

## 4. For the upstream Hotspot author

* Nothing about WL18xx hardware blocks 5GHz — **all MY16+ units can do 2.4 & 5 GHz**; the 2.4‑only behaviour
  comes from `MY=16` in the flashed image (see evidence in `docs/01-root-cause.md`).
* `docs/03-hotspot-mod-changes.md` lists the 2 file changes (≈ 25 lines) ready to merge; `patches/` has the
  diff. `ieee80211h=1` + `wpa_key_mgmt=WPA-PSK WPA-EAP` in the shipped `hostapd.conf` also caused a WPA‑EAP
  "username" prompt on iOS/iPadOS and DFS wait on some units — both fixed in v1.1.
* `country_code=IT` in the shipped `hostapd.conf` hides CN‑region 5 GHz hotspots (ch149–165) from the car's
  scan list; v1.1 uses `country_code=CN` — upstream may prefer deriving it from `ExportRegion.txt` /
  `COUNTRY` so the mod works worldwide.
* Credit: original mod © Au{R}oN (A‑TEAM) — www.fmods.net. This is an additive patch only.

## 5. Disclaimer

For personal/educational use on your own vehicle. Writing to `/fs/mp` is reversed by a SYNC software update.
Back up the files you touch (`startup_gf.sh`, `hostapd.conf`) before editing; a botched `startup_gf.sh` can
prevent the head unit from booting — the installer keeps backups in `/fs/rwdata/fmods/mods/`.
