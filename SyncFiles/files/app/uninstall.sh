#!/bin/sh
################################################################################
# SyncFiles uninstall hook (called by Custom Apps Loader app_delete.sh)
################################################################################

PATH=/fs/rwdata/dev:/bin:/usr/bin:/sbin:/usr/sbin:$PATH
MODNAME="SYNCFILES"
DATA_DIR="/fs/images/fmods_mods_data/syncfiles"
IPC_DIR="/fs/tmpfs/syncfiles"
STARTUP="/fs/mp/scripts/startup_gf.sh"
INSTALLED_MODS="/fs/mp/etc/installed_mods.txt"

slay -f syncfilesd.sh 2>/dev/null || true
rm -rf -- "${IPC_DIR}" 2>/dev/null || true

if [ -f "${STARTUP}" ]; then
    sed -i '/syncfilesd\.sh/d' "${STARTUP}" 2>/dev/null || true
fi

if [ -f "${INSTALLED_MODS}" ]; then
    sed -i "/^${MODNAME}$/d" "${INSTALLED_MODS}" 2>/dev/null || true
fi

rm -f -- "${DATA_DIR}/syncfilesd.sh" 2>/dev/null || true
rm -f -- "/fs/mp/scripts/syncfiles_daemon.sh" 2>/dev/null || true
rm -rf -- "${DATA_DIR}/langs" "${DATA_DIR}/docs" 2>/dev/null || true
