#!/bin/sh
################################################################################
# SyncFiles - Installation / Uninstallation Script (Auto-Toggle)
# Author       : GaRy delaMer
# Requires     : FMods Tools >= 3.3 + CUSTOM_APPS_LOADER
################################################################################

PATH=/fs/rwdata/dev:$PATH

MODNAME="SYNCFILES"
FANCYNAME="SyncFiles"
AUTHOR="GaRy delaMer"
APP_VERSION="${VERSION}"
VERSION="${APP_VERSION}"
[ -f "${LOCAL_APP_DIR}/version.txt" ] && VERSION=$(tr -d '\r\n' < "${LOCAL_APP_DIR}/version.txt")

APP_ID="com.garydelamer.syncfiles"
APP_AUTHOR="GaRyDelaMer"
APP_NAME="SyncFiles"
APP_FOLDER="SyncFiles"
APP_FILE="SyncFiles.qml"
APP_HIDETITLE="false"

DAEMON_SCRIPT="syncfiles_daemon.sh"
LEGACY_DAEMON="syncfilesd.sh"

MODTOOLS="FMODS_TOOLS"
MIN_MODTOOLS_VERSION="3.3"
DEPENDENCY="CUSTOM_APPS_LOADER"

SCRIPT_DIR="${0%/*}"
LOCAL_APP_DIR="${SCRIPT_DIR}/files/app"
LOCAL_SCRIPT_DIR="${SCRIPT_DIR}/files/scripts"
LOCAL_LANG_DIR="${SCRIPT_DIR}/files/langs"
LOCAL_DOCS_DIR="${SCRIPT_DIR}/files/docs"

DAEMON_TARGET="/fs/mp/scripts/${DAEMON_SCRIPT}"
APIM_APPS_PATH="/fs/mp/fordhmi/qml/hmicustomapps/apps"
APIM_APP_TARGET="${APIM_APPS_PATH}/${APP_AUTHOR}/${APP_FOLDER}"
APIM_JSON_PATH="/fs/mp/fordhmi/qml/hmicustomapps/apps.json"
DATA_DIR="/fs/images/fmods_mods_data/syncfiles"
IPC_DIR="/fs/tmpfs/syncfiles"
STARTUP="/fs/mp/scripts/startup_gf.sh"
INSTALLED_MODS="/fs/mp/etc/installed_mods.txt"

DISPLAY="/fs/tmpfs/status"
POPUP="/tmp/popup.txt"

output() { echo "${1}" > "$DISPLAY"; [ -n "$2" ] && sleep "$2"; }
progress() { echo "PROGRESS ${1}" > "$DISPLAY"; }
displayMessage() { echo "${1}" > "$POPUP"; utserviceutility popup "$POPUP"; exit 0; }

installationTerminated() {
    IMG_STATUS="${1:-completed}"
    IMG_FILE="${SCRIPT_DIR}/installation_${IMG_STATUS}.png"
    if [ -f "$IMG_FILE" ]; then
        slay APP_SUM
        slay -s 9 NAV_Manager
        slay -s 9 fordhmi
        slay HMI_AL
        slay instutility
        display_image -file="$IMG_FILE" -display=2 &
        while [ -e /fs/usb0 ]; do sleep 1; done
        shutdown
    else
        output "Done! Remove USB stick to reboot." 2
        while [ -e /fs/usb0 ]; do sleep 1; done
        output "REBOOT" 3
        shutdown 2>/dev/null || /fs/rwdata/dev/utserviceutility reboot 2>/dev/null
    fi
    exit 0
}

stopDaemons() {
    slay -f "${DAEMON_SCRIPT}" 2>/dev/null || true
    slay -f "${LEGACY_DAEMON}" 2>/dev/null || true
}

cleanStartupHooks() {
    if [ -f "$STARTUP" ]; then
        grep -vE "(${DAEMON_SCRIPT}|${LEGACY_DAEMON})" "$STARTUP" > /tmp/startup_gf.tmp
        [ -s /tmp/startup_gf.tmp ] && mv -f /tmp/startup_gf.tmp "$STARTUP" && chmod 755 "$STARTUP"
    fi
}

# ---- Verification FMods Tools >= 3.3 ----
if ! grep -q "$MODTOOLS" /fs/rwdata/dev/mods_tools.txt 2>/dev/null; then
    displayMessage "FMods Tools not found. Installation aborted."
else
    LINE=$(grep "$MODTOOLS" /fs/rwdata/dev/mods_tools.txt)
    MODS_TOOLS_VERSION=$(echo "$LINE" | awk -F'_' '{print $NF}')
    if ! awk 'BEGIN {exit !('"$MODS_TOOLS_VERSION"' >= '"$MIN_MODTOOLS_VERSION"') }'; then
        displayMessage "FMods Tools ${MIN_MODTOOLS_VERSION} or higher required."
    fi
fi
chmod a+x /fs/rwdata/dev/*

instutility &
sleep 2

output "DEV ${FANCYNAME} v${VERSION} - by ${AUTHOR}" 2
progress 5

# ---- Verification Custom Apps Loader ----
output "Checking Custom Apps Loader..." 1
if ! grep -q "$DEPENDENCY" "$INSTALLED_MODS" 2>/dev/null; then
    output "ERROR: ${DEPENDENCY} is required. Please install it first." 2
    installationTerminated "aborted"
fi

# ---- Detection installation existante (Install / Update / Uninstall) ----
IS_INSTALLED=0
PREV_VERSION=""
if [ -f "$APIM_JSON_PATH" ]; then
    PREV_VERSION=$(jq -r --arg appId "$APP_ID" '.apps[] | select(.appId == $appId) | .appVersion // ""' "$APIM_JSON_PATH" 2>/dev/null)
fi

if [ -f "$INSTALLED_MODS" ] && grep -qE "^${MODNAME}[[:space:]]*$" "$INSTALLED_MODS"; then
    IS_INSTALLED=1
elif [ -n "$PREV_VERSION" ]; then
    IS_INSTALLED=1
fi

MODE="install"
if [ "$IS_INSTALLED" -eq 1 ]; then
    if [ -f "/fs/usb0/dev/FORCE_UPDATE" ] || [ -f "/fs/usb0/FORCE_UPDATE" ] || [ -f "${SCRIPT_DIR}/FORCE_UPDATE" ]; then
        MODE="update"
        output "FORCE_UPDATE detected: updating ${FANCYNAME} to v${VERSION}..." 2
    elif [ -n "$PREV_VERSION" ] && [ "$PREV_VERSION" != "$VERSION" ]; then
        MODE="update"
        output "${FANCYNAME} v${PREV_VERSION} detected: updating to v${VERSION}..." 2
    else
        MODE="uninstall"
    fi
fi

if [ "$MODE" = "uninstall" ]; then
    output "${FANCYNAME} v${VERSION} detected. Uninstalling in 6s (remove USB to cancel)..." 1
    for sec in 5 4 3 2 1; do
        if [ ! -e /fs/usb0 ]; then
            output "Uninstall cancelled." 2
            exit 0
        fi
        output "Uninstalling in ${sec}s... (remove USB to cancel)" 1
    done

    progress 25
    output "Setting RW permissions..." 1
    remount_rw.sh
    sleep 1

    progress 40
    output "Stopping ${FANCYNAME} daemon..." 1
    stopDaemons
    rm -rf -- "$IPC_DIR" 2>/dev/null || true

    progress 55
    output "Removing startup hook and app files..." 1
    cleanStartupHooks
    rm -f -- "$DAEMON_TARGET" "${DATA_DIR}/${LEGACY_DAEMON}" "${DATA_DIR}/${DAEMON_SCRIPT}" 2>/dev/null || true
    rm -rf -- "$APIM_APP_TARGET" "${DATA_DIR}/langs" "${DATA_DIR}/docs" 2>/dev/null || true

    progress 75
    output "Cleaning apps.json and installed_mods.txt..." 1
    if [ -f "$APIM_JSON_PATH" ]; then
        jq --arg appId "$APP_ID" --arg appFile "${APP_AUTHOR}/${APP_FOLDER}/${APP_FILE}" \
            '.apps |= map(select(.appId != $appId and .appFile != $appFile))' \
            "$APIM_JSON_PATH" > /tmp/apps_tmp.json && mv -f /tmp/apps_tmp.json "$APIM_JSON_PATH" && chmod 644 "$APIM_JSON_PATH"
    fi
    if [ -f "$INSTALLED_MODS" ]; then
        grep -vE "^${MODNAME}[[:space:]]*$" "$INSTALLED_MODS" > /tmp/installed_mods.tmp
        if [ -f /tmp/installed_mods.tmp ]; then
            mv -f /tmp/installed_mods.tmp "$INSTALLED_MODS"
            chmod 644 "$INSTALLED_MODS"
        fi
    fi

    progress 90
    output "Setting RO permissions..." 1
    remount_ro.sh
    sync; sync; sync

    progress 100
    output "${FANCYNAME} v${VERSION} uninstalled. Remove USB stick to reboot." 1
    installationTerminated "uninstalled"
fi

# ---- INSTALLATION ----
progress 15
output "Validating USB package files..." 1
for req in \
    "${LOCAL_APP_DIR}/${APP_FILE}" \
    "${LOCAL_APP_DIR}/Icon_active.png" \
    "${LOCAL_APP_DIR}/Icon_activepressed.png" \
    "${LOCAL_SCRIPT_DIR}/${DAEMON_SCRIPT}"; do
    if [ ! -f "$req" ]; then
        output "ERROR: Missing file ${req##*/}" 2
        installationTerminated "aborted"
    fi
done

progress 25
output "Setting RW permissions..." 1
remount_rw.sh
sleep 1

progress 35
output "Stopping previous daemon if running..." 1
stopDaemons

progress 45
output "Installing QML application files..." 1
mkdir -p -- "$APIM_APP_TARGET"
rm -rf -- "${APIM_APP_TARGET:?}/"*
cp -R -- "${LOCAL_APP_DIR}/"* "${APIM_APP_TARGET}/"
chmod -R 755 "$APIM_APP_TARGET" 2>/dev/null || true
chmod -R a+r "$APIM_APP_TARGET" 2>/dev/null || true
chmod 755 "${APIM_APP_TARGET}/uninstall.sh" 2>/dev/null || true

progress 60
output "Installing daemon, languages and docs..." 1
mkdir -p -- /fs/images/fmods_mods_data "$DATA_DIR" "${DATA_DIR}/langs" "${DATA_DIR}/docs"
chmod 755 /fs/images/fmods_mods_data "$DATA_DIR" "${DATA_DIR}/langs" "${DATA_DIR}/docs"
cp -f -- "${LOCAL_SCRIPT_DIR}/${DAEMON_SCRIPT}" "$DAEMON_TARGET"
chmod 755 "$DAEMON_TARGET"
rm -f -- "${DATA_DIR}/${LEGACY_DAEMON}" "${DATA_DIR}/${DAEMON_SCRIPT}" 2>/dev/null || true
cp -f -- "${LOCAL_LANG_DIR}/"*.json "${DATA_DIR}/langs/" 2>/dev/null || true
chmod 644 "${DATA_DIR}/langs/"*.json 2>/dev/null || true
cp -f -- "${LOCAL_DOCS_DIR}/"*.md "${DATA_DIR}/docs/" 2>/dev/null || true
chmod 644 "${DATA_DIR}/docs/"*.md 2>/dev/null || true

progress 72
output "Registering ${FANCYNAME} in Custom Apps Loader..." 1
if [ -z "$(jq -r --arg appId "$APP_ID" '.apps[] | select(.appId == $appId) | .appId' "$APIM_JSON_PATH")" ]; then
    jq \
        --arg appId "$APP_ID" \
        --arg appName "$APP_NAME" \
        --arg appFile "${APP_AUTHOR}/${APP_FOLDER}/${APP_FILE}" \
        --arg appIcon "${APP_AUTHOR}/${APP_FOLDER}/Icon" \
        --arg appVersion "$VERSION" \
        --argjson appHideTitle "$APP_HIDETITLE" \
        '.apps += [{"appId": $appId, "appName": $appName, "appFile": $appFile, "appIcon": $appIcon, "appVersion": $appVersion, "appHideTitle": $appHideTitle}]' \
        "$APIM_JSON_PATH" > /tmp/apps_tmp.json && mv -f /tmp/apps_tmp.json "$APIM_JSON_PATH" && chmod 644 "$APIM_JSON_PATH"
else
    jq \
        --arg appId "$APP_ID" \
        --arg appName "$APP_NAME" \
        --arg appFile "${APP_AUTHOR}/${APP_FOLDER}/${APP_FILE}" \
        --arg appIcon "${APP_AUTHOR}/${APP_FOLDER}/Icon" \
        --arg appVersion "$VERSION" \
        --argjson appHideTitle "$APP_HIDETITLE" \
        '(.apps[] | select(.appId == $appId)) |= (.appName = $appName | .appFile = $appFile | .appIcon = $appIcon | .appVersion = $appVersion | .appHideTitle = $appHideTitle)' \
        "$APIM_JSON_PATH" > /tmp/apps_tmp.json && mv -f /tmp/apps_tmp.json "$APIM_JSON_PATH" && chmod 644 "$APIM_JSON_PATH"
fi

progress 82
output "Adding startup hook and mod entry..." 1
if [ -f "$STARTUP" ]; then
    cleanStartupHooks
    echo "${DAEMON_TARGET} &" >> "$STARTUP"
    chmod 755 "$STARTUP"
fi
touch "$INSTALLED_MODS"
if ! grep -qE "^${MODNAME}[[:space:]]*$" "$INSTALLED_MODS"; then
    echo "$MODNAME" >> "$INSTALLED_MODS"
    chmod 644 "$INSTALLED_MODS"
fi

progress 92
output "Setting RO permissions..." 1
remount_ro.sh
sync; sync; sync

progress 100
if [ "$MODE" = "update" ]; then
    output "Update to v${VERSION} completed. Remove USB stick to reboot." 1
    installationTerminated "updated"
else
    output "Installation completed. Remove USB stick to reboot." 1
    installationTerminated "completed"
fi
