#!/bin/sh
################################################################################
# SyncFiles - Installation / Uninstallation Script (Auto-Toggle)
# Author       : GaRy delaMer
# Requires     : FMods Tools >= 3.3 + CUSTOM_APPS_LOADER
################################################################################

PATH=/fs/rwdata/dev:/bin:/usr/bin:/sbin:/usr/sbin:$PATH

MODNAME="SYNCFILES"
FANCYNAME="SyncFiles"
VERSION="1.0"
AUTHOR="GaRy delaMer"

APP_ID="com.garydelamer.syncfiles"
APP_AUTHOR="GaRyDelaMer"
APP_NAME="SyncFiles"
APP_FOLDER="SyncFiles"
APP_FILE="SyncFiles.qml"
APP_HIDETITLE="false"

MODTOOLS="FMODS_TOOLS"
MIN_MODTOOLS_VERSION="3.3"
DEPENDENCY="CUSTOM_APPS_LOADER"

SCRIPT_DIR="${0%/*}"
LOCAL_APP_DIR="${SCRIPT_DIR}/files/app"
LOCAL_SCRIPT_DIR="${SCRIPT_DIR}/files/scripts"
LOCAL_LANG_DIR="${SCRIPT_DIR}/files/langs"
LOCAL_DOCS_DIR="${SCRIPT_DIR}/files/docs"

APIM_APPS_PATH="/fs/mp/fordhmi/qml/hmicustomapps/apps"
APIM_APP_TARGET="${APIM_APPS_PATH}/${APP_AUTHOR}/${APP_FOLDER}"
APIM_JSON_PATH="/fs/mp/fordhmi/qml/hmicustomapps/apps.json"
DATA_DIR="/fs/images/fmods_mods_data/syncfiles"
IPC_DIR="/fs/tmpfs/syncfiles"
STARTUP="/fs/mp/scripts/startup_gf.sh"
INSTALLED_MODS="/fs/mp/etc/installed_mods.txt"

DISPLAY="/fs/tmpfs/status"
POPUP="/tmp/popup.txt"

output() {
    echo "${1}" > "${DISPLAY}"
    [ -n "${2}" ] && sleep "${2}"
}

progress() {
    echo "PROGRESS ${1}" > "${DISPLAY}"
}

displayMessage() {
    echo "${1}" > "${POPUP}"
    utserviceutility popup "${POPUP}"
    exit 0
}

abortWithImage() {
    msg="$1"
    [ -f "${SCRIPT_DIR}/installation_aborted.png" ] && cp -f "${SCRIPT_DIR}/installation_aborted.png" /tmp/installation_aborted.png 2>/dev/null
    progress 100
    output "ERROR ${msg}" 1
    while [ -e /fs/usb0 ]; do
        sleep 1
    done
    output "REBOOT" 3
    exit 0
}

finishAndWait() {
    msg="$1"
    progress 100
    output "${msg}" 1
    while [ -e /fs/usb0 ]; do
        sleep 1
    done
    output "REBOOT" 3
    exit 0
}

# ---- Verification FMods Tools >= 3.3 ----
if ! grep -q "${MODTOOLS}" /fs/rwdata/dev/mods_tools.txt 2>/dev/null; then
    displayMessage "FMods Tools not found. Installation aborted."
else
    LINE=$(grep "${MODTOOLS}" /fs/rwdata/dev/mods_tools.txt)
    MODS_TOOLS_VERSION=$(echo "${LINE}" | awk -F'_' '{print $NF}')
    if ! awk 'BEGIN {exit !('"$MODS_TOOLS_VERSION"' >= '"$MIN_MODTOOLS_VERSION"') }'; then
        displayMessage "FMods Tools ${MIN_MODTOOLS_VERSION} or higher required."
    fi
fi

# ---- Copie images 800x480 vers /tmp & lancement instutility ----
cp -f "${SCRIPT_DIR}"/installation_*.png /tmp/ 2>/dev/null || true
instutility &
sleep 2

output "DEV ${FANCYNAME} v${VERSION} - by ${AUTHOR}" 2

# ---- Verification Custom Apps Loader ----
progress 5
output "Checking Custom Apps Loader..." 1
if ! grep -q "${DEPENDENCY}" "${INSTALLED_MODS}" 2>/dev/null; then
    abortWithImage "${DEPENDENCY} is required. Please install it first."
fi

# ---- Detection installation existante (auto-bascule) ----
IS_INSTALLED=0
if grep -q "^${MODNAME}$" "${INSTALLED_MODS}" 2>/dev/null; then
    IS_INSTALLED=1
elif [ -f "${APIM_JSON_PATH}" ] && [ -n "$(jq -r --arg appId "${APP_ID}" '.apps[] | select(.appId == $appId) | .appId' "${APIM_JSON_PATH}" 2>/dev/null)" ]; then
    IS_INSTALLED=1
fi

if [ "${IS_INSTALLED}" -eq 1 ]; then
    # Compte a rebours 6 s avant desinstallation
    for i in 6 5 4 3 2 1; do
        output "${FANCYNAME} detected. Uninstalling in ${i}s (remove USB to cancel)..." 1
    done

    progress 25
    output "Remounting FS as RW..." 1
    remount_rw.sh
    sleep 1

    progress 40
    output "Stopping ${FANCYNAME} daemon..." 1
    slay -f syncfilesd.sh 2>/dev/null || true
    rm -rf -- "${IPC_DIR}" 2>/dev/null || true

    progress 55
    output "Removing startup hook and app files..." 1
    if [ -f "${STARTUP}" ]; then
        sed -i '/syncfilesd\.sh/d' "${STARTUP}" 2>/dev/null || true
    fi
    rm -rf -- "${APIM_APP_TARGET}" 2>/dev/null || true
    rm -f -- "${DATA_DIR}/syncfilesd.sh" 2>/dev/null || true
    rm -rf -- "${DATA_DIR}/langs" "${DATA_DIR}/docs" 2>/dev/null || true

    progress 75
    output "Cleaning apps.json and installed_mods.txt..." 1
    if [ -f "${APIM_JSON_PATH}" ]; then
        jq --arg appId "${APP_ID}" --arg appFile "${APP_AUTHOR}/${APP_FOLDER}/${APP_FILE}" \
            '.apps |= map(select(.appId != $appId and .appFile != $appFile))' \
            "${APIM_JSON_PATH}" > /tmp/apps_tmp.json && mv -f /tmp/apps_tmp.json "${APIM_JSON_PATH}"
    fi
    if [ -f "${INSTALLED_MODS}" ]; then
        sed -i "/^${MODNAME}$/d" "${INSTALLED_MODS}" 2>/dev/null || true
    fi

    progress 90
    output "Setting RO permissions to FS..." 1
    remount_ro.sh
    sync; sync; sync

    finishAndWait "${FANCYNAME} v${VERSION} uninstalled. Remove USB to reboot."
fi

# ---- INSTALLATION ----
progress 15
output "Validating USB package files..." 1
for req in \
    "${LOCAL_APP_DIR}/${APP_FILE}" \
    "${LOCAL_APP_DIR}/Icon_active.png" \
    "${LOCAL_APP_DIR}/Icon_activepressed.png" \
    "${LOCAL_SCRIPT_DIR}/syncfilesd.sh"; do
    if [ ! -f "${req}" ]; then
        abortWithImage "Missing file: ${req##*/}"
    fi
done

progress 25
output "Setting RW permissions to FS..." 1
remount_rw.sh
sleep 1

progress 35
output "Stopping previous daemon if running..." 1
slay -f syncfilesd.sh 2>/dev/null || true

progress 45
output "Installing QML application files..." 1
mkdir -p -- "${APIM_APP_TARGET}"
rm -rf -- "${APIM_APP_TARGET:?}/"*
cp -R -- "${LOCAL_APP_DIR}/"* "${APIM_APP_TARGET}/"
chmod +x "${APIM_APP_TARGET}/uninstall.sh" 2>/dev/null || true

progress 60
output "Installing daemon, languages and docs to /fs/images..." 1
mkdir -p -- "${DATA_DIR}/langs" "${DATA_DIR}/docs"
cp -f -- "${LOCAL_SCRIPT_DIR}/syncfilesd.sh" "${DATA_DIR}/syncfilesd.sh"
chmod 755 "${DATA_DIR}/syncfilesd.sh"
cp -f -- "${LOCAL_LANG_DIR}/"*.json "${DATA_DIR}/langs/" 2>/dev/null || true
cp -f -- "${LOCAL_DOCS_DIR}/"*.md "${DATA_DIR}/docs/" 2>/dev/null || true

progress 72
output "Registering ${FANCYNAME} in Custom Apps Loader..." 1
if [ -z "$(jq -r --arg appId "${APP_ID}" '.apps[] | select(.appId == $appId) | .appId' "${APIM_JSON_PATH}")" ]; then
    jq \
        --arg appId "${APP_ID}" \
        --arg appName "${APP_NAME}" \
        --arg appFile "${APP_AUTHOR}/${APP_FOLDER}/${APP_FILE}" \
        --arg appIcon "${APP_AUTHOR}/${APP_FOLDER}/Icon" \
        --arg appVersion "${VERSION}" \
        --argjson appHideTitle "${APP_HIDETITLE}" \
        '.apps += [{"appId": $appId, "appName": $appName, "appFile": $appFile, "appIcon": $appIcon, "appVersion": $appVersion, "appHideTitle": $appHideTitle}]' \
        "${APIM_JSON_PATH}" > /tmp/apps_tmp.json && mv -f /tmp/apps_tmp.json "${APIM_JSON_PATH}"
else
    jq \
        --arg appId "${APP_ID}" \
        --arg appName "${APP_NAME}" \
        --arg appFile "${APP_AUTHOR}/${APP_FOLDER}/${APP_FILE}" \
        --arg appIcon "${APP_AUTHOR}/${APP_FOLDER}/Icon" \
        --arg appVersion "${VERSION}" \
        --argjson appHideTitle "${APP_HIDETITLE}" \
        '(.apps[] | select(.appId == $appId)) |= (.appName = $appName | .appFile = $appFile | .appIcon = $appIcon | .appVersion = $appVersion | .appHideTitle = $appHideTitle)' \
        "${APIM_JSON_PATH}" > /tmp/apps_tmp.json && mv -f /tmp/apps_tmp.json "${APIM_JSON_PATH}"
fi

progress 82
output "Adding startup hook and mod entry..." 1
if [ -f "${STARTUP}" ] && ! grep -q 'syncfilesd\.sh' "${STARTUP}" 2>/dev/null; then
    echo "sh ${DATA_DIR}/syncfilesd.sh &" >> "${STARTUP}"
fi
if ! grep -q "^${MODNAME}$" "${INSTALLED_MODS}" 2>/dev/null; then
    echo "${MODNAME}" >> "${INSTALLED_MODS}"
fi

progress 92
output "Setting RO permissions to FS..." 1
remount_ro.sh
sync; sync; sync

finishAndWait "Installation completed. Remove USB stick to reboot."
