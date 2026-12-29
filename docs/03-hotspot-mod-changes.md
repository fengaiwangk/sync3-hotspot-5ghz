# 03 — Hotspot mod v1.0 → v1.1: what changed (for upstream merge)

Base: *Sync 3 Hotspot v1.0* by Au{R}oN (A‑TEAM) — www.fmods.net. Three files touched, ~25 lines added.

## 1. `autoinstall.sh` (installer)

* `VERSION="1.0"` → `VERSION="1.1"`.
* New block before `progress 90 / remount_ro` (while `/fs/mp` is still RW):

```sh
progress 80
output "Applying 5GHz (dualband) boot patch..." 2

if grep -q "MY=17; export MY" /fs/mp/scripts/startup_gf.sh; then
    output "5GHz boot patch already present..." 1
else
    cp /fs/mp/scripts/startup_gf.sh /fs/rwdata/fmods/mods/startup_gf.sh.bak_before_hotspot
    sed -i 's#^on -p 20  \$GF_ROOT/apps/SS_LaunchProcesses#MY=17; export MY; on -p 20  $GF_ROOT/apps/SS_LaunchProcesses#' /fs/mp/scripts/startup_gf.sh
    if ! grep -q "MY=17; export MY" /fs/mp/scripts/startup_gf.sh; then
        remount_ro.sh
        displayMessage "ERROR: Unable to patch startup_gf.sh for 5GHz. Installation aborted."
    fi
fi
```

Why: on SYNC 3.4 images whose `hwid` reports `MY=16`, `NET_WifiConnectionMgr` loads the 2.4GHz-only
`tiwlan_18xx_2_4GHz.ini` / `tiwlan_18xx_2_4GHZ.bin` and `hostapd` with `hw_mode=a, channel=36` fails with
`ENABLE_ROLE res = -16 ("Failed to enable Wilink8 chip")`. With `MY=17` exported before
`SS_LaunchProcesses`, it loads `tiwlan_18xx_2_4_&_5GHz.ini` / `tiwlan_18xx_2_4_&_5GHZ.bin` at the very first
init — no runtime `io-pkt` reload, no killed daemons, no watchdog reboot.

Notes:
* Pattern assumes the stock line `on -p 20  $GF_ROOT/apps/SS_LaunchProcesses -m 0xFC000308 -b $LAUNCHER_BOOTMODE > /dev/null 2>&1 &`
  (verified on 3.4.21194_PRODUCT). On other builds, match on `SS_LaunchProcesses` instead.
* The directory for the backup `/fs/rwdata/fmods/mods` exists on any FMods‑installed unit; create with
  `mkdir -p` first if you want to be safe.
* `MY=17` was chosen because `MY=16` is the only value that means "2.4GHz only"; any other valid value takes
  the dual‑band branch.

## 2. `files/other/hostapd.conf`

Three single‑line changes (everything else identical to v1.0):

```diff
-country_code=IT
+country_code=CN
```

* `country_code=IT` came from the upstream author's European default. ETSI/IT **does not allow 5 GHz channels
  149–165**, which are the channels Chinese iPhones commonly use for Personal Hotspot (wireless CarPlay).
  Because `NET_WifiConnectionMgr` filters scan results by `/tmp/tiwlanRegDomain.ini` + country code, the head
  unit could not see the iPhone 12 hotspot on ch149 even though dual‑band was working. `CN` allows
  36–48, 52–64 **and 149–165**; set `country_code` to your own country outside China. See `docs/04-*.md`.

```diff
-ieee80211h=1
+ieee80211h=0
```

* With `ieee80211h=1` hostapd may try DFS/radar handling (not needed for ch 36, and if the radio is 2.4‑only it
  just delays/fails); `0` is what was verified with `chan=36 band=1`.
* **`wpa_key_mgmt`**:

```diff
-wpa_key_mgmt=WPA-PSK WPA-EAP
+wpa_key_mgmt=WPA-PSK
```

* The mix made iOS/iPadOS treat `Sync3_AP` as WPA2‑Enterprise and prompt for *username + password* (no way to
  "forget" it). Pure `WPA-PSK` gives the normal password box (`12345678`).

## 3. `files/shell/ap_mode.sh`

Unchanged from v1.0. (It was verified end‑to‑end with the boot patch: `enable` starts hostapd 5 GHz on
`tiw_sap0`; `disable` tears down.)

## 4. Diff / merge

`patches/hotspot-v1.0-to-v1.1.patch` contains the complete unified diff of the three sync files
(`git apply`‑able against a v1.0 tree at `SyncMyMod/`).

Expected result after install + reboot (Settings → Wi‑Fi → Vehicle Hotspot ON):

```
/tmp/tiwlan.bin cksum         = 379764619
sloginfo | grep enableRole    = enableRole(): ifmode = 2
sloginfo | grep beacon        = beacon=100 dtim=2 aging=300 chan=36 band=1
phone Wi‑Fi details           = Sync3_AP, 5 GHz, channel 36, WPA2‑Personal, connects, internet OK
```

Rollback: restore `startup_gf.sh.bak_before_hotspot` (and the previous `hostapd.conf`), reboot.
