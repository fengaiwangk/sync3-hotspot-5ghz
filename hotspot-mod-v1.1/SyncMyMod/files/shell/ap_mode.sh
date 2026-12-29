#!/bin/sh

STATUS_FILE="/fs/rwdata/fmods/mods/ap_status.txt"

if [ -n "$1" ]; then
    ACTION="$1"
    shift
    VALUE="$*"
elif [ -f "$STATUS_FILE" ]; then
    ACTION=$(cat "$STATUS_FILE")
else
    exit 0
fi

if [ "$ACTION" = "enable" ]; then
    cp /lib/firmware/ti18xx/roleAp_ti18xx.bin /tmp/roleAp.bin
    sleep 1

    while [ ! -e /dev/tiw_sap_ctrl ] || [ ! -f /dev/shmem/roleAp.bin ]; do
        sleep 1
    done

    sysctl -w net.inet.ip.forwarding=1
    
    ifconfig tiw_sap0 192.168.100.1 netmask 255.255.255.0 up
    hostapd_ti18xx -B /fs/mp/etc/hostapd.conf
    sleep 1

    touch "/fs/tmpfs/dhcpd_sap.leases"
    sleep 1
    dhcpd -cf /fs/mp/etc/dhcpd.conf -lf /fs/tmpfs/dhcpd_sap.leases
    echo "enable" > "$STATUS_FILE"
elif [ "$ACTION" = "setSSIDName" ]; then
    remount_rw.sh
    sleep 1
    sed -i "s/^ssid=.*/ssid=$VALUE/" /fs/mp/etc/hostapd.conf
    remount_ro.sh
    sleep 1
    if [ -f "$STATUS_FILE" ] && [ "$(cat "$STATUS_FILE")" = "enable" ]; then
        "$0" disable
        sleep 2
        "$0" enable
    fi
elif [ "$ACTION" = "setSSIDPassword" ]; then
    remount_rw.sh
    sleep 1
    sed -i "s/^wpa_passphrase=.*/wpa_passphrase=$VALUE/" /fs/mp/etc/hostapd.conf
    remount_ro.sh
    sleep 1
    if [ -f "$STATUS_FILE" ] && [ "$(cat "$STATUS_FILE")" = "enable" ]; then
        "$0" disable
        sleep 2
        "$0" enable
    fi
elif [ "$ACTION" = "disable" ]; then
    ifconfig tiw_sap0 down
    sleep 1
    slay hostapd_ti18xx
    sleep 1
    slay dhcpd
    sleep 1
    rm -f /fs/tmpfs/dhcpd_sap.leases

    sysctl -w net.inet.ip.forwarding=0

    echo "disable" > "$STATUS_FILE"
fi
