# USB auto‑run daemons (`usb_installer_v3.sh`, `usb_installer_v4.sh`)

Only needed if you do your own USB‑only diagnostics on the head unit. Neither is required for the
Hotspot v1.1 patch itself — purely debugging aids. The stock `/fs/mp/scripts/usb_installer.sh` (374 B)
works once per boot and can get stuck on its `DONE` flag.

| Version | Trigger | Reinsert same stick without reboot? |
|---|---|---|
| `usb_installer_v4.sh` **(recommended)** | USB mount edge (`PRESENT` 0→1) | **Yes** — runs once per insertion |
| `usb_installer_v3.sh` (superseded) | `cksum(trigger.txt)_cksum(autoinstall.sh)` != `/tmp/usb_last_key` | No — `/tmp` key only cleared on reboot |

Both log `RUN` / `DONE` to `/fs/rwdata/fmods/mods/usb_daemon.log`. See `docs/04-usb-daemon-and-country-code.md`
for the full root cause and the hot‑swap snippet.

Install v4 (as root on the unit; `/fs/mp` is normally mounted RO — use `remount_rw.sh` / `remount_ro.sh`
from `/fs/rwdata/dev/`):

```sh
cp /fs/mp/scripts/usb_installer.sh /fs/rwdata/fmods/mods/usb_installer.sh.bak_orig
cp usb_installer_v4.sh /fs/mp/scripts/usb_installer.sh
chmod 755 /fs/mp/scripts/usb_installer.sh
# hot-swap the running daemon (no reboot):
OLD=$(pidin ar | grep '/fs/mp/scripts/usb_installer.sh' | grep -v grep | awk '{print $1}' | head -1)
[ -n "$OLD" ] && slay "$OLD"
on /bin/sh /fs/mp/scripts/usb_installer.sh >/dev/null 2>&1 &
```

Tips from the field:

* When writing `trigger.txt` / `autoinstall.sh` on the PC, **flush the removable volume** before unplugging
  (`Write-VolumeCache -DriveLetter E` in PowerShell, or "Safely Remove Hardware"), otherwise QNX may read the
  old file and never trigger.
* `instutility` (FMods full‑screen overlay, reads `/fs/tmpfs/status`) and `utserviceutility popup <file>` only
  work if the script **appends** to the inherited `PATH`/`LD_LIBRARY_PATH` (Ford's lib dirs such as
  `/fs/mp/fordhmi/lib`, `/apps/lib` are needed). Do not replace those variables.
