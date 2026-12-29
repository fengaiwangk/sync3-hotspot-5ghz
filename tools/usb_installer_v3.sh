#!/bin/sh
# USB autoinstall daemon v3 (cksum key + log)
USB_INSTL_SCRIPT=/fs/usb0/SyncMyMod/autoinstall.sh
TRIG=/fs/usb0/SyncMyMod/trigger.txt
LAST=/tmp/usb_last_key
LOG=/fs/rwdata/fmods/mods/usb_daemon.log
while true; do
  if [ -f "$TRIG" ] && [ -f "$USB_INSTL_SCRIPT" ]; then
    T=$(cksum "$TRIG" 2>/dev/null | awk '{print $1}')
    S=$(cksum "$USB_INSTL_SCRIPT" 2>/dev/null | awk '{print $1}')
    KEY=${T}_${S}
    PREV=$(cat "$LAST" 2>/dev/null)
    if [ -n "$T" ] && [ "$KEY" != "$PREV" ]; then
      echo "$(date) RUN key=$KEY prev=$PREV" >> $LOG
      chmod a+x "$USB_INSTL_SCRIPT" 2>/dev/null
      sh "$USB_INSTL_SCRIPT"
      echo "$(date) DONE rc=$? key=$KEY" >> $LOG
      sync
      echo "$KEY" > "$LAST"
    fi
  fi
  sleep 2
done
