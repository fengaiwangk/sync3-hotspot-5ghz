#!/bin/sh
# USB autoinstall daemon v4: trigger on every USB mount edge (no reboot, no cksum key)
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
