#!/bin/sh
#####################################################################################################################################################################
#                                                             Installation Script for Sync 3 Hotspot                                                                #
#####################################################################################################################################################################
#                                                                                                                                                                   #
#                                                                                                                                                                   #
#                 AAA                                TTTTTTTTTTTTTTTTTTTTTTTEEEEEEEEEEEEEEEEEEEEEE               AAA               MMMMMMMM               MMMMMMMM  #
#                A:::A                               T:::::::::::::::::::::TE::::::::::::::::::::E              A:::A              M:::::::M             M:::::::M  #
#               A:::::A                              T:::::::::::::::::::::TE::::::::::::::::::::E             A:::::A             M::::::::M           M::::::::M  #
#              A:::::::A                             T:::::TT:::::::TT:::::TEE::::::EEEEEEEEE::::E            A:::::::A            M:::::::::M         M:::::::::M  #
#             A:::::::::A                            TTTTTT  T:::::T  TTTTTT  E:::::E       EEEEEE           A:::::::::A           M::::::::::M       M::::::::::M  #
#            A:::::A:::::A                                   T:::::T          E:::::E                       A:::::A:::::A          M:::::::::::M     M:::::::::::M  #
#           A:::::A A:::::A                                  T:::::T          E::::::EEEEEEEEEE            A:::::A A:::::A         M:::::::M::::M   M::::M:::::::M  #
#          A:::::A   A:::::A         ---------------         T:::::T          E:::::::::::::::E           A:::::A   A:::::A        M::::::M M::::M M::::M M::::::M  #
#         A:::::A     A:::::A        -:::::::::::::-         T:::::T          E:::::::::::::::E          A:::::A     A:::::A       M::::::M  M::::M::::M  M::::::M  #
#        A:::::AAAAAAAAA:::::A       ---------------         T:::::T          E::::::EEEEEEEEEE         A:::::AAAAAAAAA:::::A      M::::::M   M:::::::M   M::::::M  #
#       A:::::::::::::::::::::A                              T:::::T          E:::::E                  A:::::::::::::::::::::A     M::::::M    M:::::M    M::::::M  #
#      A:::::AAAAAAAAAAAAA:::::A                             T:::::T          E:::::E       EEEEEE    A:::::AAAAAAAAAAAAA:::::A    M::::::M     MMMMM     M::::::M  #
#     A:::::A             A:::::A                          TT:::::::TT      EE::::::EEEEEEEE:::::E   A:::::A             A:::::A   M::::::M               M::::::M  #
#    A:::::A               A:::::A                         T:::::::::T      E::::::::::::::::::::E  A:::::A               A:::::A  M::::::M               M::::::M  #
#   A:::::A                 A:::::A                        T:::::::::T      E::::::::::::::::::::E A:::::A                 A:::::A M::::::M               M::::::M  #
#  AAAAAAA                   AAAAAAA                       TTTTTTTTTTT      EEEEEEEEEEEEEEEEEEEEEEAAAAAAA                   AAAAAAAMMMMMMMM               MMMMMMMM  #
#                                                                                                                                                                   #
#####################################################################################################################################################################


########################################################################################################################################################
#                                             !! THIS IS THE ONLY PART OF THE SCRIPT THAT YOU MUST EDIT !!                                             #
########################################################################################################################################################

# Mod Name      : Sync 3 Hotspot
# Author        : Au{R}oN | A-TEAM | www.fmods.net
# Creation date : 2026-05-12
# Version       : 1.1 (5GHz dualband boot fix)

########################################################################################################################################################
#                                                                     Mod Variables                                                                    #
########################################################################################################################################################

MODNAME="SYNC3_HOTSPOT"                         # MOD ENTRY NAME USED TO RECOGNIZE IF MOD IS ALREADY INSTALLED. NO SPECIAL CHARS ALLOWED EXCEPT _ (UNDERSCORE)
FANCYNAME="Sync 3 Hotspot"                      # MOD NAME VISIBLE DURING INSTALLATION PROCESS. ALL CHARS ALLOWED BUT SOME SPECIAL CHARS MAY CAUSE ISSUES
VERSION="1.1"                                   # MOD VERSION VISIBLE DURING INSTALLATION PROCESS.
AUTHOR="Au{R}oN (A-TEAM) - www.fmods.net"       # DEVELOPER NAME VISIBLE DURING THE INSTALLATION PROCESS. ALL CHARS ALLOWED BUT SOME SPECIAL CHARS MAY CAUSE ISSUES

#########################################################################################################################################################
#                                                       !! DO NOT EDIT ANYTHING BELOW THIS LINE !!                                                      #
#########################################################################################################################################################


#########################################################################################################################################################
#                                                                 Environment variables                                                                 #
#########################################################################################################################################################

PATH=/fs/rwdata/dev:$PATH

FILES_DIR="/fs/usb0/SyncMyMod/files"
PATCH_DIR="${FILES_DIR}/patch"
SHELL_DIR="${FILES_DIR}/shell"
OTHER_DIR="${FILES_DIR}/other"

DISPLAY=/fs/tmpfs/status
POPUP=/tmp/popup.txt

# FMods Tools entries
MODTOOLS="FMODS_TOOLS"
MIN_MODTOOLS_VERSION="3.3"

#########################################################################################################################################################
#                                                                       Functions                                                                       #
#########################################################################################################################################################

output() {
    echo "${1}" > "$DISPLAY"
	sleep "${2}"
}

progress() {
    echo "PROGRESS ${1}" > "$DISPLAY"
}

displayMessage() {
    echo "${1}" >> "$POPUP"
    utserviceutility popup "$POPUP"
	
	exit 0
}

installationTerminated() {
	while [ -e /fs/usb0 ]; do
		sleep 1
	done
	
	output "REBOOT" 3
	exit 0
}

#########################################################################################################################################################
#                                                           Check if FMods Tools are installed                                                          #
#########################################################################################################################################################

if ! grep -q "${MODTOOLS}" /fs/rwdata/dev/mods_tools.txt; then
    displayMessage "FMods Tools not found. Installation aborted."
else
    LINE=$(grep "$MODTOOLS" /fs/rwdata/dev/mods_tools.txt)
    MODS_TOOLS_VERSION=$(echo "$LINE" | awk -F'_' '{print $NF}')
    
    if ! awk 'BEGIN {exit !('"$MODS_TOOLS_VERSION"' >= '"$MIN_MODTOOLS_VERSION"') }'; then
        displayMessage "FMods Tools ${MIN_MODTOOLS_VERSION} or higher is required. Installation aborted."
    fi
fi

#########################################################################################################################################################
#                                                                Launch Installer Utility                                                               #
#########################################################################################################################################################

instutility &
sleep 2 # Important!! Do not remove it

output "DEV ${FANCYNAME} v${VERSION} - Developed by ${AUTHOR}" 2

#########################################################################################################################################################
#                                                           Check if Mod is installed already                                                           #
#########################################################################################################################################################

progress 5
output "Checking if ${FANCYNAME} is already installed..." 2

if grep -q ${MODNAME} /fs/mp/etc/installed_mods.txt; then
	output "ERROR ${FANCYNAME} is already installed."
	installationTerminated
fi

#########################################################################################################################################################
#                                                          Check if patch can be applied safely                                                         #
#########################################################################################################################################################

progress 10
output "Checking if System can be patched safely..." 3

/fs/rwdata/dev/patch -l --dry-run -p0 < ${PATCH_DIR}/master.patch > /fs/usb0/patch.log
if [ "$?" != "0" ]; then
    output "ERROR Unable to apply Patch! Unsupported Build, or files were patched by another mod"
    installationTerminated
fi

#########################################################################################################################################################
#                                                                    Remount FS as RW                                                                   #
#########################################################################################################################################################

progress 15
output "Setting RW permissions to FS..." 1

remount_rw.sh
sleep 1

#########################################################################################################################################################
#                                                                    Copying new files                                                                  #
#########################################################################################################################################################

progress 20
output "Copying scripts and conf..." 2

# Core Files
cp ${OTHER_DIR}/hostapd.conf   /fs/mp/etc
cp ${SHELL_DIR}/ap_mode.sh     /fs/mp/scripts/fmods
chmod a+x /fs/mp/scripts/fmods/ap_mode.sh

progress 30
output "Copying QML files..." 2

cp ${OTHER_DIR}/InternetWifiChangeSSIDNamePopup.qml      /fs/mp/fordhmi/imports/Hmi/Ford/Popups/InternetWifiChangeSSIDNamePopup.qml
cp ${OTHER_DIR}/InternetWifiChangePasswordPopup.qml      /fs/mp/fordhmi/imports/Hmi/Ford/Popups/InternetWifiChangePasswordPopup.qml

#########################################################################################################################################################
#   Apply Patch and add Mod entry                                                                                                                       #
#########################################################################################################################################################

progress 70
output "Applying patch..." 3

/fs/rwdata/dev/patch -l -b -p0 < ${PATCH_DIR}/master.patch

progress 75
output "Adding mod entry..." 2
echo ${MODNAME} >> /fs/mp/etc/installed_mods.txt

#########################################################################################################################################################
#                                                                   Remount FS as RO                                                                    #
#########################################################################################################################################################

progress 80
output "Applying 5GHz (dualband) boot patch..." 2

# ---------------------------------------------------------------------------------------------------------------------
# 5GHz fix: NET_WifiConnectionMgr selects tiwlan config by the MY env var (from hwid / eMMC image).
# On MY=16 images it logs "Only 2.4GHz is supported" and loads tiwlan_18xx_2_4GHz.ini / tiwlan_18xx_2_4GHZ.bin,
# so hostapd (hw_mode=a, channel=36) fails in ENABLE_ROLE. Exporting MY=17 before SS_LaunchProcesses makes it
# load tiwlan_18xx_2_4_&_5GHz.ini / tiwlan_18xx_2_4_&_5GHZ.bin at boot - no runtime driver reload needed.
# ---------------------------------------------------------------------------------------------------------------------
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

progress 90
output "Setting RO permissions to FS..." 1

remount_ro.sh
sync
sync
sync

#########################################################################################################################################################
#                                                           Display success image and reboot                                                            #
#########################################################################################################################################################

progress 100
output "Installation completed. Please remove the USB stick to reboot."
installationTerminated
