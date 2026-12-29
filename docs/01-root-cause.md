# 01 — Root cause: why 5 GHz was disabled (and how it was proven)

**Car / image under test**

| Item | Value |
|---|---|
| Head unit | Ford SYNC 3.4, `SW_VERSION=3.4.21194_PRODUCT` |
| Region | `REGION=CHN`, `SUB_REGION=0`, `COUNTRY=4348` |
| `hwid` output | `MY=16`, `HW_REVISION=E`, `CPU_FREQ=1000`, `RADIO_TYPE=NON_NAVI` |
| Wi‑Fi chip | TI WiLink 8 (WL18xx), driver `devnp-ti18xx_omap5.so`, interfaces `tiw_sta0` / `tiw_sap0` |
| Symptom | Vehicle Hotspot on 5 GHz (`hw_mode=a`, `channel=36`) never starts |

## 1. Initial symptom

`hostapd_ti18xx -dd /fs/mp/etc/hostapd.conf` (shipped config: `hw_mode=a`, `channel=36`) fails in the driver,
not in hostapd:

```
wilink_send_ti_private_cmd - error sending devctl to driver (cmd = 75, res = -16, errno = 3)
tiwdrv_enable_role: error sending ENABLE_ROLE command for type 2 to the driver
wilink driver initialization failed
Failed to enable Wilink8 chip
```

At the same time the config the driver actually loads is 2.4‑only:

```
2739422739  684 /tmp/tiwlan.bin          ← what boot generated
2739422739  684 /lib/firmware/ti18xx/tiwlan_18xx_2_4GHZ.bin
 379764619  684 /lib/firmware/ti18xx/tiwlan_18xx_2_4_&_5GHZ.bin
```

The two 684‑byte blobs come from two text inis in `/etc/wilan/`:

* `tiwlan_18xx_2_4GHz.ini` (cksum 3749293766) → `NumberOfAssembledAnt5 = 00`
* `tiwlan_18xx_2_4_&_5GHz.ini` (cksum 2733012269) → `NumberOfAssembledAnt5 = 01`

So the radio config compiled at boot has **“assembled 5 GHz antennas = 0”**, which makes the driver refuse
5 GHz role activation. With the dual‑band ini the same chip, same driver and same firmware brings up a 5 GHz
AP on channel 36 without effort (verified: `beacon=100 dtim=2 aging=300 chan=36 band=1 bandwidth=1`,
phone connects, NAT works).

## 2. Who chooses the 2.4 GHz ini?

Boot flow (from the IFS boot image dump `hd0t6` and `/proc/boot/.script`):

```
IFS .script → /etc/launch_emmcdriver.sh (hwid > /tmp/hwinfo)
            → /etc/mount_all_images.sh …
            → sh /fs/mp/scripts/startup_gf.sh
                 ├─ . /tmp/ExportRegion.txt   (REGION=CHN)
                 ├─ hwid > /tmp/hwid ; . /tmp/hwid   → exports MY=16
                 ├─ EXPENV MY $MY  (writes /tmp/hwinfo)
                 └─ on -p 20 $GF_ROOT/apps/SS_LaunchProcesses -m 0xFC000308 -b $LAUNCHER_BOOTMODE &
```

No text script in `/fs/mp/scripts/*.sh`, `/etc/*.sh`, `/etc/scripts`, `/etc/system` mentions
`wilink|wlan|tiwlan|wifi|2_4GHz|5GHz` (grep = 0 hits). The WiFi stack is started by the binary
`SS_LaunchProcesses`. Searching the candidate binaries for those strings gave exactly one hit:

```
/fs/mp/apps/NET_WifiConnectionMgr
    /etc/wilan/
    ERROR: cp /etc/wilan /tmp
    MY
    HW Variant, MY %s
    16
    Only 2.4GHz is supported
    JP
    /tmp/tiwlan_18xx_2_4GHz_JAPAN.ini
    /tmp/tiwlan_18xx.ini
    /lib/firmware/ti18xx/tiwlan_18xx_2_4GHZ_JAPAN.bin
    /tmp/tiwlan.bin
    /tmp/tiwlan_18xx_2_4GHz.ini
    /lib/firmware/ti18xx/tiwlan_18xx_2_4GHZ.bin
    2.4GHz & 5GHz supported
    /tmp/tiwlan_18xx_2_4_&_5GHz_JAPAN.ini
    /lib/firmware/ti18xx/tiwlan_18xx_2_4_&_5GHZ_JAPAN.bin
    /tmp/tiwlan_18xx_2_4_&_5GHz.ini
    /lib/firmware/ti18xx/tiwlan_18xx_2_4_&_5GHZ.bin
    Invalid environment variable MY, load with default: 2.4GHz is supported
```

Logic (deduced from the literal ordering + observed behaviour):

```
my = getenv("MY")
if (my == NULL)              → "Invalid environment variable MY, load with default: 2.4GHz is supported"
else if (strcmp(my,"16")==0) → "Only 2.4GHz is supported" + 2.4GHz ini/bin  (+ JAPAN variant when region is JP)
else                         → "2.4GHz & 5GHz supported" + 2_4_&_5GHz ini/bin
```

`NET_WifiConnectionMgr` is the process that, ~8 s after `startup_gf.sh` begins, overwrites
`/tmp/tiwlan_18xx.ini` with the chosen ini and regenerates `/tmp/tiwlan.bin`.

## 3. Boot-time proof (timeprobe / tp_watch)

A probe sourced at line 2 of `startup_gf.sh` recorded the boot in 1‑second steps:

```
#1 00:00:02  ini=2733012269(dual)  bin=<missing>          procs=[]
#2 21:47:09  ini=2733012269(dual)  bin=<missing>          procs=[io-pkt, wpa_supplicant, NET_WifiConnectionMgr]
#3 21:47:17  ini=3749293766(2.4G)  bin=2739422739(2.4G)   procs=[io-pkt, wpa_supplicant, NET_WifiConnectionMgr]
…
#23 21:47:53 hostapd starts  #24 dhcpd starts
```

* at `startup_gf.sh` entry the WiFi stack does not exist yet (`/tmp/tiwlan*` missing, no procs);
* our probe pre-placed the dual‑band ini at t0 — it stayed until step #3, where
  `NET_WifiConnectionMgr` (already running since step #2) replaced it with the 2.4G ini and rebuilt `tiwlan.bin`.

=> the selector is a running process, not a boot script; it reacts to `MY` which is in its environment,
inherited from `startup_gf.sh`.

## 4. The fix and its verification

Patch `/fs/mp/scripts/startup_gf.sh` (writable, `/fs/mp`):

```
- on -p 20  $GF_ROOT/apps/SS_LaunchProcesses -m 0xFC000308 -b $LAUNCHER_BOOTMODE > /dev/null 2>&1 &
+ MY=17; export MY; on -p 20  $GF_ROOT/apps/SS_LaunchProcesses -m 0xFC000308 -b $LAUNCHER_BOOTMODE > /dev/null 2>&1 &
```

Next boot (MY=17 in the environment of `SS_LaunchProcesses` → `NET_WifiConnectionMgr`):

```
state:     379764619  684 /tmp/tiwlan.bin        ← dual-band, loaded at boot
tp_watch:  ini:[2733012269 /tmp/tiwlan_18xx.ini] bin:[379764619 /tmp/tiwlan.bin]  (never becomes 2.4G)
slog:      enableRole(): ifmode = 2
           beacon=100 dtim=2 aging=300 chan=36 band=1 bandwidth=1
ifconfig:  tiw_sap0 UP 192.168.100.1    tiw_sta0 UP 192.168.137.204 (STA still connected)
proc:      io-pkt / wpa_supplicant / NET_WifiConnectionMgr / hostapd_ti18xx / dhcpd / sshd all present
phone:     Sync3_AP visible on 5 GHz / ch 36, connects with 12345678, internet OK
```

No `io-pkt` reload, no killed daemon, no watchdog reboot, Wi‑Fi scan list intact, STA keeps its IP.

`hostapd.conf` used for the 5 GHz test:

```
ssid=Sync3_AP
country_code=IT
ieee80211h=0          (was 1 in Hotspot 1.0)
hw_mode=a
channel=36
wpa=2
wpa_passphrase=12345678
wpa_key_mgmt=WPA-PSK  (Hotspot 1.0 shipped "WPA-PSK WPA-EAP" → iOS showed a username/password prompt)
rsn_pairwise=CCMP
```

## 5. Why the "some chips don't support 5GHz" claim is wrong

* Every SYNC 3 unit uses the same WL18xx driver and firmware; `/etc/wilan/` on the car carries **both**
  `tiwlan_18xx_2_4GHz.ini` and `tiwlan_18xx_2_4_&_5GHz.ini` (+ JAPAN variants), and `/lib/firmware/ti18xx/`
  both `tiwlan_18xx_2_4GHZ.bin` and `tiwlan_18xx_2_4_&_5GHZ.bin`.
* The chosen one is a **string comparison on `MY`** done in software by `NET_WifiConnectionMgr`. On this car
  `hwid` reports `MY=16` (from the flashed eMMC image / configuration), so the image itself disables 5 GHz —
  flip the env var and the very same silicon runs 5 GHz AP + 2.4 GHz STA concurrently.
* `regions.xml` / `tiwlanRegDomain.ini` contain all EU 5 GHz channels (36–48, 52–64, 100–140); the region
  domain doesn't block it either.

## 6. Backup / rollback locations used during testing

| File | Backup |
|---|---|
| `/fs/mp/scripts/startup_gf.sh` | `/fs/rwdata/fmods/mods/startup_gf.sh.bak_before_my` (before MY patch), `…bak_before_cleanup`, `…bak_before_hotspot` (v1.1 installer) |
| `/fs/mp/etc/hostapd.conf` | `/fs/rwdata/fmods/mods/hostapd.conf.orig_5g_1753`, `hostapd.conf.bak_before_5g` |
| `/fs/mp/scripts/fmods/ap_mode.sh` | `/fs/rwdata/fmods/mods/ap_mode.sh.bak_prehook` (original 1804 B) |
| `/fs/mp/scripts/usb_installer.sh` | `/fs/rwdata/fmods/mods/usb_installer.sh.bak_orig` (stock 374 B) |
