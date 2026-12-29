#!/bin/sh
################################################################################
# SyncFiles v2.0 uninstall hook (called by Custom Apps Loader app_delete.sh)
################################################################################

PATH=/fs/rwdata/dev:$PATH
DATA_DIR="/fs/images/fmods_apps_data/SyncFiles"
OLD_DATA_DIR="/fs/images/fmods_mods_data/syncfiles"
IPC_DIR="/fs/tmpfs/syncfiles"
FMODS_DAEMON="/fs/mp/scripts/fmods/syncfiles_daemon.sh"

slay -f syncfiles_daemon.sh 2>/dev/null || true
slay -f syncfilesd.sh 2>/dev/null || true
rm -rf -- "${IPC_DIR}" 2>/dev/null || true
rm -f -- "${FMODS_DAEMON}" "/fs/mp/scripts/syncfiles_daemon.sh" "/fs/mp/scripts/syncfilesd.sh" 2>/dev/null || true
rm -rf -- "${DATA_DIR}/langs" "${DATA_DIR}/docs" "${OLD_DATA_DIR}/langs" "${OLD_DATA_DIR}/docs" 2>/dev/null || true

# Nettoyage uniquement si une ancienne entree v1.0/v1.1 etait restee
if [ -f /fs/mp/scripts/startup_gf.sh ] && grep -qE "(syncfiles_daemon\.sh|syncfilesd\.sh)" /fs/mp/scripts/startup_gf.sh 2>/dev/null; then
    grep -vE "(syncfiles_daemon\.sh|syncfilesd\.sh)" /fs/mp/scripts/startup_gf.sh > /tmp/startup_gf.tmp
    [ -s /tmp/startup_gf.tmp ] && mv -f /tmp/startup_gf.tmp /fs/mp/scripts/startup_gf.sh && chmod 755 /fs/mp/scripts/startup_gf.sh
fi
if [ -f /fs/mp/etc/installed_mods.txt ] && grep -qE "^SYNCFILES[[:space:]]*$" /fs/mp/etc/installed_mods.txt 2>/dev/null; then
    grep -vE "^SYNCFILES[[:space:]]*$" /fs/mp/etc/installed_mods.txt > /tmp/installed_mods.tmp
    [ -f /tmp/installed_mods.tmp ] && mv -f /tmp/installed_mods.tmp /fs/mp/etc/installed_mods.txt && chmod 644 /fs/mp/etc/installed_mods.txt
fi
