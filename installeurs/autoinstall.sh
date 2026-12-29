#!/bin/sh
#####################################################################################################################################################################
#                                                                Installation Script for SyncFiles                                                                  #
#####################################################################################################################################################################

# Revision 8 - FMods Standard Apps Template

########################################################################################################################################################
#                                                                 Custom App Variables                                                                 #
########################################################################################################################################################

APP_ID="com.garydelamer.syncfiles"
APP_AUTHOR="GaRyDelaMer"
APP_NAME="SyncFiles"
APP_FOLDER="SyncFiles"
APP_FILE="SyncFiles.qml"
APP_HIDETITLE="true"
APP_VERSION="2.0"
AUTHOR="GaRy delaMer"

########################################################################################################################################################
#                                                                 Environment variables                                                                #
########################################################################################################################################################

PATH=/fs/rwdata/dev:$PATH

APIM_APPS_PATH=/fs/mp/fordhmi/qml/hmicustomapps/apps
APIM_JSON_PATH=/fs/mp/fordhmi/qml/hmicustomapps/apps.json
SCRIPT_DIR="${0%/*}"
LOCAL_APP_PATH="${SCRIPT_DIR}/files/app"
LOCAL_SCRIPT_PATH="${SCRIPT_DIR}/files/scripts"
LOCAL_LANG_PATH="${SCRIPT_DIR}/files/langs"
LOCAL_DOCS_PATH="${SCRIPT_DIR}/files/docs"
LOCAL_SHORTCUTS="${SCRIPT_DIR}/files/shortcuts.json"

FMODS_SCRIPTS_DIR="/fs/mp/scripts/fmods"
DAEMON_SCRIPT="syncfiles_daemon.sh"
DATA_DIR="/fs/images/fmods_apps_data/SyncFiles"
OLD_DATA_DIR="/fs/images/fmods_mods_data/syncfiles"

DISPLAY=/fs/tmpfs/status
POPUP=/tmp/popup.txt

MODTOOLS="FMODS_TOOLS"
MIN_MODTOOLS_VERSION="3.3"
DEPENDENCY="CUSTOM_APPS_LOADER"

VERSION="${APP_VERSION}"
[ -f "${LOCAL_APP_PATH}/version.txt" ] && VERSION=$(tr -d '\r\n' < "${LOCAL_APP_PATH}/version.txt")

PREV_VERSION=""
if [ -f "$APIM_JSON_PATH" ]; then
    PREV_VERSION=$(jq -r --arg appId "$APP_ID" '.apps[] | select(.appId == $appId) | .appVersion // ""' "$APIM_JSON_PATH" 2>/dev/null)
fi
if [ -z "$PREV_VERSION" ] && [ -f "${APIM_APPS_PATH}/${APP_AUTHOR}/${APP_FOLDER}/version.txt" ]; then
    PREV_VERSION=$(tr -d '\r\n' < "${APIM_APPS_PATH}/${APP_AUTHOR}/${APP_FOLDER}/version.txt")
fi

########################################################################################################################################################
#                                                                       Functions                                                                      #
########################################################################################################################################################

output() {
    echo "${1}" > "$DISPLAY"
    sleep "${2}"
}

progress() {
    echo "PROGRESS ${1}" > "$DISPLAY"
}

displayMessage() {
    echo "${1}" > "$POPUP"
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

########################################################################################################################################################
#                                                           Check if FMods Tools are installed                                                         #
########################################################################################################################################################

if ! grep -q "$MODTOOLS" /fs/rwdata/dev/mods_tools.txt 2>/dev/null; then
    displayMessage "FMods Tools not found. Installation aborted."
else
    LINE=$(grep "$MODTOOLS" /fs/rwdata/dev/mods_tools.txt)
    MODS_TOOLS_VERSION=$(echo "$LINE" | awk -F'_' '{print $NF}')
    if ! awk 'BEGIN {exit !('"$MODS_TOOLS_VERSION"' >= '"$MIN_MODTOOLS_VERSION"') }'; then
        displayMessage "FMods Tools ${MIN_MODTOOLS_VERSION} or higher not found. Installation aborted."
    fi
fi

########################################################################################################################################################
#                                                                Launch Installer Utility                                                              #
########################################################################################################################################################

[ -f "${SCRIPT_DIR}/installation_completed.png" ] && cp -f "${SCRIPT_DIR}/installation_completed.png" /tmp/success.png 2>/dev/null
[ -f "${SCRIPT_DIR}/installation_aborted.png" ]   && cp -f "${SCRIPT_DIR}/installation_aborted.png"   /tmp/error.png   2>/dev/null

instutility &
sleep 2

output "DEV ${APP_NAME} v${VERSION} - Developed by ${AUTHOR}" 2

########################################################################################################################################################
#                                                       Check if Custom Apps Loader is installed                                                       #
########################################################################################################################################################

progress 5
output "Checking if Custom Apps Loader is installed..." 2

if ! grep -q "$DEPENDENCY" /fs/mp/etc/installed_mods.txt 2>/dev/null; then
    output "ERROR Custom Apps Loader not installed. Please install it." 1
    installationTerminated
fi

########################################################################################################################################################
#                                                                    Remount FS as RW                                                                  #
########################################################################################################################################################

progress 15
output "Setting RW permissions to FS..." 1
remount_rw.sh
sleep 1

########################################################################################################################################################
#                                                                    Adding APP entry                                                                  #
########################################################################################################################################################

progress 20
output "Detecting previous ${APP_NAME} installation..." 2

if [ -z "$(jq -r --arg appId "$APP_ID" --arg appName "$APP_NAME" '.apps[] | select(.appId == $appId or .appName == $appName) | .appName' "$APIM_JSON_PATH" 2>/dev/null)" ]; then
    progress 25
    output "Previous installation not detected. Adding JSON entry for Apps Launcher..." 2
    mkdir -p "${APIM_APPS_PATH}/${APP_AUTHOR}/${APP_FOLDER}"

    jq --arg appId "${APP_ID}" \
       --arg appName "${APP_NAME}" \
       --arg appAuthor "${APP_AUTHOR}" \
       --arg appFolder "${APP_FOLDER}" \
       --arg appFile "${APP_FILE}" \
       --arg appIcon "${APP_AUTHOR}/${APP_FOLDER}/Icon" \
       --arg appVersion "${APP_VERSION}" \
       --argjson appHideTitle "${APP_HIDETITLE}" \
       '.apps += [{"appId": $appId, "appName": $appName, "appFile": "\($appAuthor)/\($appFolder)/\($appFile)", "appIcon": $appIcon, "appVersion": $appVersion, "appHideTitle": $appHideTitle}]' \
       "$APIM_JSON_PATH" > /tmp/tmp.json && mv -f /tmp/tmp.json "$APIM_JSON_PATH" && chmod 644 "$APIM_JSON_PATH"
else
    progress 35
    output "Previous ${APP_NAME} version ${PREV_VERSION} detected. Updating to version ${APP_VERSION}..." 2

    jq --arg appId "${APP_ID}" \
       --arg appName "${APP_NAME}" \
       --arg appFile "${APP_AUTHOR}/${APP_FOLDER}/${APP_FILE}" \
       --arg appIcon "${APP_AUTHOR}/${APP_FOLDER}/Icon" \
       --arg appVersion "${APP_VERSION}" \
       --argjson appHideTitle "${APP_HIDETITLE}" \
       '(.apps[] | select(.appId == $appId or .appName == $appName)) |= (.appId = $appId | .appName = $appName | .appFile = $appFile | .appIcon = $appIcon | .appVersion = $appVersion | .appHideTitle = $appHideTitle)' \
       "$APIM_JSON_PATH" > /tmp/tmp.json && mv -f /tmp/tmp.json "$APIM_JSON_PATH" && chmod 644 "$APIM_JSON_PATH"
fi

########################################################################################################################################################
#                                                                    Copying new files                                                                 #
########################################################################################################################################################

progress 55
output "Stopping previous helper if running..." 1
slay -f "$DAEMON_SCRIPT" 2>/dev/null || true
slay -f "syncfilesd.sh" 2>/dev/null || true

# Migration unique v1.0 / v1.1 -> v2.0 (ne touche startup_gf.sh que si une ancienne ligne existe)
if [ -f /fs/mp/scripts/startup_gf.sh ] && grep -qE "(syncfiles_daemon\.sh|syncfilesd\.sh)" /fs/mp/scripts/startup_gf.sh 2>/dev/null; then
    grep -vE "(syncfiles_daemon\.sh|syncfilesd\.sh)" /fs/mp/scripts/startup_gf.sh > /tmp/startup_gf.tmp
    [ -s /tmp/startup_gf.tmp ] && mv -f /tmp/startup_gf.tmp /fs/mp/scripts/startup_gf.sh && chmod 755 /fs/mp/scripts/startup_gf.sh
fi
rm -f /fs/mp/scripts/syncfiles_daemon.sh /fs/mp/scripts/syncfilesd.sh 2>/dev/null || true
if [ -f /fs/mp/etc/installed_mods.txt ] && grep -qE "^SYNCFILES[[:space:]]*$" /fs/mp/etc/installed_mods.txt 2>/dev/null; then
    grep -vE "^SYNCFILES[[:space:]]*$" /fs/mp/etc/installed_mods.txt > /tmp/installed_mods.tmp
    [ -f /tmp/installed_mods.tmp ] && mv -f /tmp/installed_mods.tmp /fs/mp/etc/installed_mods.txt && chmod 644 /fs/mp/etc/installed_mods.txt
fi

progress 65
output "Copying SyncFiles App files..." 1
rm -rf "${APIM_APPS_PATH}/${APP_AUTHOR}/${APP_FOLDER:?}/"*
cp -R "${LOCAL_APP_PATH}"/* "${APIM_APPS_PATH}/${APP_AUTHOR}/${APP_FOLDER}/"
chmod -R 755 "${APIM_APPS_PATH}/${APP_AUTHOR}/${APP_FOLDER}" 2>/dev/null || true
chmod -R a+r "${APIM_APPS_PATH}/${APP_AUTHOR}/${APP_FOLDER}" 2>/dev/null || true
chmod 755 "${APIM_APPS_PATH}/${APP_AUTHOR}/${APP_FOLDER}/uninstall.sh" 2>/dev/null || true

progress 75
output "Installing helper & data to fmods_apps_data..." 1
mkdir -p "$FMODS_SCRIPTS_DIR" /fs/images/fmods_apps_data "$DATA_DIR" "${DATA_DIR}/langs" "${DATA_DIR}/docs"
cp -f "${LOCAL_SCRIPT_PATH}/${DAEMON_SCRIPT}" "${FMODS_SCRIPTS_DIR}/${DAEMON_SCRIPT}"
chmod 755 "${FMODS_SCRIPTS_DIR}/${DAEMON_SCRIPT}"

# Migration config.json v1.1 -> fmods_apps_data/SyncFiles
if [ -f "${OLD_DATA_DIR}/config.json" ] && [ ! -f "${DATA_DIR}/config.json" ]; then
    cp -f "${OLD_DATA_DIR}/config.json" "${DATA_DIR}/config.json" 2>/dev/null || true
fi
if [ -d "${OLD_DATA_DIR}" ]; then
    rm -rf "${OLD_DATA_DIR}/langs" "${OLD_DATA_DIR}/docs" "${OLD_DATA_DIR}/syncfilesd.sh" 2>/dev/null || true
    rm -f "${OLD_DATA_DIR}/config.json" 2>/dev/null || true
    rmdir "${OLD_DATA_DIR}" 2>/dev/null || true
fi

if [ -f "$LOCAL_SHORTCUTS" ] && [ ! -f "${DATA_DIR}/shortcuts.json" ]; then
    cp -f "$LOCAL_SHORTCUTS" "${DATA_DIR}/shortcuts.json"
fi
cp -f "${LOCAL_LANG_PATH}"/*.json "${DATA_DIR}/langs/" 2>/dev/null || true
cp -f "${LOCAL_DOCS_PATH}"/*.md "${DATA_DIR}/docs/" 2>/dev/null || true
chmod 755 /fs/images/fmods_apps_data "$DATA_DIR" "${DATA_DIR}/langs" "${DATA_DIR}/docs"
chmod 644 "${DATA_DIR}/"*.json "${DATA_DIR}/langs/"*.json "${DATA_DIR}/docs/"*.md 2>/dev/null || true

########################################################################################################################################################
#                                                                   Remount FS as RO                                                                   #
########################################################################################################################################################

progress 85
output "Setting RO permissions to FS..." 1
remount_ro.sh
sync
sync
sync

########################################################################################################################################################
#                                                           Display success image and reboot                                                           #
########################################################################################################################################################

progress 100
output "Installation completed. Please remove the USB stick to reboot." 1
installationTerminated
