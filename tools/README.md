# tools/usb_installer_v3.sh — optional USB auto‑run daemon

Only needed if you do your own USB‑only diagnostics on the head unit. The stock
`/fs/mp/scripts/usb_installer.sh` (374 B) works once per boot and can get stuck on its `DONE` flag;
this replacement (747 B) is stateless wrt mount events:

* on every 2 s tick, if `/fs/usb0/SyncMyMod/autoinstall.sh` and `SyncMyMod/trigger.txt` exist, it computes
  `key = cksum(trigger.txt)_cksum(autoinstall.sh)`;
* if `key` != `/tmp/usb_last_key` (RAM, resets each boot) it runs `autoinstall.sh`, then stores the key;
* logs `RUN key=… prev=…` / `DONE rc=… key=…` to `/fs/rwdata/fmods/mods/usb_daemon.log`.

Install (as root on the unit; `/fs/mp` is normally mounted RO — use `remount_rw.sh` / `remount_ro.sh` from
`/fs/rwdata/dev/`):

```sh
cp /fs/mp/scripts/usb_installer.sh /fs/rwdata/fmods/mods/usb_installer.sh.bak_orig
cp usb_installer_v3.sh /fs/mp/scripts/usb_installer.sh
chmod 755 /fs/mp/scripts/usb_installer.sh
```

Takes effect after a reboot. Not required for the Hotspot v1.1 patch itself — purely a debugging aid.

Tips from the field:

* When writing `trigger.txt` / `autoinstall.sh` on the PC, **flush the removable volume** before unplugging
  (`Write-VolumeCache -DriveLetter E` in PowerShell, or "Safely Remove Hardware"), otherwise QNX may read the
  old file and never trigger.
* `instutility` (FMods full‑screen overlay, reads `/fs/tmpfs/status`) and `utserviceutility popup <file>` only
  work if the script **appends** to the inherited `PATH`/`LD_LIBRARY_PATH` (Ford's lib dirs such as
  `/fs/mp/fordhmi/lib`, `/apps/lib` are needed). Do not replace those variables.
