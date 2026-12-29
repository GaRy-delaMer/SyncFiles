#!/bin/sh
################################################################################
# SyncFiles Helper Daemon v2.0 (QNX 6.x / Ford SYNC 3.4)
# Author : GaRy delaMer
# Path   : /fs/mp/scripts/fmods/syncfiles_daemon.sh (via fmodslauncher.sh)
# Rules  : RAM IPC (/fs/tmpfs/syncfiles); strict RO/RW whitelist; 0 idle writes
################################################################################

PATH=/proc/boot:/bin:/usr/bin:/sbin:/usr/sbin:/fs/mp/bin:/fs/mp/usr/bin:/fs/rwdata/dev:$PATH

DATA_DIR="/fs/images/fmods_apps_data/SyncFiles"
IPC_DIR="/fs/tmpfs/syncfiles"
CMD_FILE="${IPC_DIR}/cmd.txt"
CMD_WORK="${IPC_DIR}/cmd.work"
STATUS_FILE="${IPC_DIR}/status.json"
STATUS_TMP="${IPC_DIR}/status.json.tmp"
SLICE_FILE="${IPC_DIR}/slice.txt"
SLICE_TMP="${IPC_DIR}/slice.txt.tmp"
PID_FILE="${IPC_DIR}/daemon.pid"
LOG_FILE="${IPC_DIR}/daemon.log"

# Reserve de securite sur /fs/images (150 Mo en Ko, aligne SyncShot / mises a jour SYNC 3)
IMAGES_MIN_FREE_KB=153600
SLICE_MAX_KB=128
SLICE_LINES=300
USB_PORTS="0 1 2 3 4 5 6 7"

# Evite une double instance
if [ -f "${PID_FILE}" ]; then
    OLD_PID=$(cat "${PID_FILE}" 2>/dev/null)
    if [ -n "${OLD_PID}" ] && kill -0 "${OLD_PID}" 2>/dev/null; then
        exit 0
    fi
fi

# Attend /fs/tmpfs au boot (max 30 s)
_w=0
while [ ! -d /fs/tmpfs ] && [ "${_w}" -lt 30 ]; do
    sleep 1
    _w=$((_w + 1))
done

mkdir -p -- "${IPC_DIR}" 2>/dev/null
chmod 777 "${IPC_DIR}" 2>/dev/null
echo "$$" > "${PID_FILE}" 2>/dev/null
chmod 644 "${PID_FILE}" 2>/dev/null

log_ram() {
    _ts=$(date +%H:%M:%S 2>/dev/null || echo "00:00:00")
    echo "[${_ts}] $1" >> "${LOG_FILE}" 2>/dev/null
    chmod 644 "${LOG_FILE}" 2>/dev/null
    if [ -f "${LOG_FILE}" ]; then
        _lc=$(wc -l < "${LOG_FILE}" 2>/dev/null || echo 0)
        case "${_lc}" in
            ''|*[!0-9]*) _lc=0 ;;
        esac
        if [ "${_lc}" -gt 80 ]; then
            tail -n 40 "${LOG_FILE}" > "${LOG_FILE}.tmp" 2>/dev/null && mv -f "${LOG_FILE}.tmp" "${LOG_FILE}" 2>/dev/null
            chmod 644 "${LOG_FILE}" 2>/dev/null
        fi
    fi
}

log_ram "Starting syncfiles_daemon.sh v2.0 pid=$$"

# ------------------------------------------------------------------------------
# Utilitaires JSON / Chemins / Validation (pur sh QNX)
# ------------------------------------------------------------------------------

json_escape() {
    printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g' | tr '\r\n\t' '   '
}

has_bad_chars() {
    _raw="$1"
    _clean=$(printf '%s' "${_raw}" | tr -d '\001-\037\177')
    [ "${_raw}" != "${_clean}" ] && return 0
    return 1
}

strip_trailing_slash() {
    p="$1"
    while [ "${p}" != "/" ] && [ "${p%/}" != "${p}" ]; do
        p="${p%/}"
    done
    printf '%s' "${p}"
}

resolve_existing_dir() {
    d=$(strip_trailing_slash "$1")
    [ -d "${d}" ] || return 1
    (cd -P -- "${d}" 2>/dev/null && pwd -P)
}

resolve_existing_item() {
    raw=$(strip_trailing_slash "$1")
    case "${raw}" in
        /*) ;;
        *) return 1 ;;
    esac
    if [ "${raw}" = "/" ]; then
        printf '/'
        return 0
    fi
    if [ -d "${raw}" ] && [ ! -L "${raw}" ]; then
        resolve_existing_dir "${raw}"
        return $?
    fi
    parent="${raw%/*}"
    [ -z "${parent}" ] && parent="/"
    base="${raw##*/}"
    [ -z "${base}" ] && return 1
    [ "${base}" = "." ] || [ "${base}" = ".." ] && return 1
    r_parent=$(resolve_existing_dir "${parent}") || return 1
    if [ "${r_parent}" = "/" ]; then
        printf '/%s' "${base}"
    else
        printf '%s/%s' "${r_parent}" "${base}"
    fi
}

is_valid_name() {
    n="$1"
    [ -z "${n}" ] && return 1
    [ "${n}" = "." ] || [ "${n}" = ".." ] && return 1
    case "${n}" in
        */*) return 1 ;;
    esac
    has_bad_chars "${n}" && return 1
    return 0
}

# ------------------------------------------------------------------------------
# Whitelist stricte Anti-Brick (excluant toujours /fs/usb8 virtual_usb.img)
# ------------------------------------------------------------------------------

is_readable_path() {
    case "$1" in
        /fs/usb0|/fs/usb0/*|\
        /fs/usb1|/fs/usb1/*|\
        /fs/usb2|/fs/usb2/*|\
        /fs/usb3|/fs/usb3/*|\
        /fs/usb4|/fs/usb4/*|\
        /fs/usb5|/fs/usb5/*|\
        /fs/usb6|/fs/usb6/*|\
        /fs/usb7|/fs/usb7/*|\
        /fs/images|/fs/images/*|\
        /fs/mp|/fs/mp/*|\
        /fs/rwdata|/fs/rwdata/*|\
        /fs/tmpfs|/fs/tmpfs/*)
            return 0 ;;
        *)
            return 1 ;;
    esac
}

is_writable_parent() {
    case "$1" in
        /fs/usb0|/fs/usb0/*|\
        /fs/usb1|/fs/usb1/*|\
        /fs/usb2|/fs/usb2/*|\
        /fs/usb3|/fs/usb3/*|\
        /fs/usb4|/fs/usb4/*|\
        /fs/usb5|/fs/usb5/*|\
        /fs/usb6|/fs/usb6/*|\
        /fs/usb7|/fs/usb7/*|\
        /fs/images/fmods_mods_data|/fs/images/fmods_mods_data/*|\
        /fs/images/fmods_apps_data|/fs/images/fmods_apps_data/*)
            return 0 ;;
        *)
            return 1 ;;
    esac
}

is_writable_item() {
    case "$1" in
        /fs/images/fmods_apps_data/SyncFiles|/fs/images/fmods_apps_data/SyncFiles/*)
            return 1 ;;
        /fs/usb0/*|/fs/usb1/*|/fs/usb2/*|/fs/usb3/*|\
        /fs/usb4/*|/fs/usb5/*|/fs/usb6/*|/fs/usb7/*|\
        /fs/images/fmods_mods_data/*|\
        /fs/images/fmods_apps_data/*)
            return 0 ;;
        *)
            return 1 ;;
    esac
}

is_protected_self() {
    case "$1" in
        /fs/images/fmods_apps_data/SyncFiles|\
        /fs/images/fmods_apps_data/SyncFiles/langs|\
        /fs/images/fmods_apps_data/SyncFiles/langs/*|\
        /fs/images/fmods_apps_data/SyncFiles/docs|\
        /fs/images/fmods_apps_data/SyncFiles/docs/*|\
        /fs/images/fmods_apps_data/SyncFiles/shortcuts.json|\
        /fs/images/fmods_apps_data/SyncFiles/config.json)
            return 0 ;;
        *)
            return 1 ;;
    esac
}

# ------------------------------------------------------------------------------
# Parsing df -k QNX eprouve + Probe USB 0..7 (usb8 exclu)
# ------------------------------------------------------------------------------

get_avail_kb() {
    DF_RAW=$(df -k "$1" 2>/dev/null)
    IS_512=0
    if [ -z "${DF_RAW}" ]; then
        DF_RAW=$(df "$1" 2>/dev/null)
        case "${DF_RAW}" in
            *512-blocks*|*512\ blocks*) IS_512=1 ;;
        esac
    fi

    PREV=""
    FOUND=""
    for tok in ${DF_RAW}; do
        case "${tok}" in
            *%)
                case "${PREV}" in
                    ''|*[!0-9]*) ;;
                    *) FOUND="${PREV}" ;;
                esac
                ;;
        esac
        PREV="${tok}"
    done

    [ -z "${FOUND}" ] && echo "" && return 1
    if [ "${IS_512}" = "1" ]; then
        echo $((FOUND / 2))
    else
        echo "${FOUND}"
    fi
}

get_usb_signature() {
    SIG=""
    for u in ${USB_PORTS}; do
        up="/fs/usb${u}"
        [ -d "${up}" ] && SIG="${SIG}${up};"
    done
    echo "${SIG}"
}

probe_usb_port() {
    u="$1"
    upath="/fs/usb${u}"
    if [ ! -d "${upath}" ]; then
        printf '{"port":"usb%s","path":"%s","mounted":false,"rw":false,"totalKb":0,"availKb":0}' "${u}" "${upath}"
        return
    fi

    avl_kb=$(get_avail_kb "${upath}")
    case "${avl_kb}" in
        ''|*[!0-9]*) avl_kb="" ;;
    esac

    if [ -z "${avl_kb}" ]; then
        printf '{"port":"usb%s","path":"%s","mounted":false,"rw":false,"totalKb":0,"availKb":0}' "${u}" "${upath}"
        return
    fi

    rw="false"
    probe="${upath}/.syncfiles_rw_probe_$$"
    if touch "${probe}" 2>/dev/null; then
        rm -f -- "${probe}" 2>/dev/null
        rw="true"
    fi

    printf '{"port":"usb%s","path":"%s","mounted":true,"rw":%s,"totalKb":0,"availKb":%s}' \
        "${u}" "${upath}" "${rw}" "${avl_kb}"
}

scan_storage_json() {
    usbs_json=""
    for u in ${USB_PORTS}; do
        item=$(probe_usb_port "${u}")
        if [ -z "${usbs_json}" ]; then
            usbs_json="${item}"
        else
            usbs_json="${usbs_json},${item}"
        fi
    done

    img_avl=$(get_avail_kb "/fs/images")
    case "${img_avl}" in
        ''|*[!0-9]*) img_avl=0 ;;
    esac

    printf '{"usbs":[%s],"imagesTotalKb":0,"imagesAvailKb":%s}' "${usbs_json}" "${img_avl}"
}

LAST_USB_SIG=$(get_usb_signature)
STORAGE_JSON=$(scan_storage_json)
log_ram "Initial scan sig=${LAST_USB_SIG}"

ST_SEQ=0

write_status() {
    req_id="$1"
    state="$2"
    action="$3"
    code="$4"
    msg="$5"
    ST_SEQ=$((ST_SEQ + 1))
    ts=$(date +%H%M%S 2>/dev/null || echo "0")

    esc_req=$(json_escape "${req_id}")
    esc_st=$(json_escape "${state}")
    esc_act=$(json_escape "${action}")
    esc_code=$(json_escape "${code}")
    esc_msg=$(json_escape "${msg}")

    printf '{"pid":%s,"seq":%s,"ts":"%s","reqId":"%s","state":"%s","action":"%s","code":"%s","message":"%s","storage":%s}\n' \
        "$$" "${ST_SEQ}" "${ts}" "${esc_req}" "${esc_st}" "${esc_act}" "${esc_code}" "${esc_msg}" "${STORAGE_JSON}" \
        > "${STATUS_TMP}" 2>/dev/null
    chmod 644 "${STATUS_TMP}" 2>/dev/null
    mv -f "${STATUS_TMP}" "${STATUS_FILE}" 2>/dev/null
}

check_dest_space() {
    src_path="$1"
    dst_dir="$2"

    set -- $(du -sk -- "${src_path}" 2>/dev/null)
    src_kb="$1"
    case "${src_kb}" in
        ''|*[!0-9]*) src_kb=0 ;;
    esac

    avl_kb=$(get_avail_kb "${dst_dir}")
    case "${avl_kb}" in
        ''|*[!0-9]*) return 1 ;;
    esac

    need_kb="${src_kb}"
    case "${dst_dir}" in
        /fs/images|/fs/images/*)
            need_kb=$((src_kb + IMAGES_MIN_FREE_KB))
            ;;
    esac

    [ "${avl_kb}" -ge "${need_kb}" ]
}

# ------------------------------------------------------------------------------
# Execution des actions
# ------------------------------------------------------------------------------

process_command() {
    req_id="$1"
    action="$2"
    arg1="$3"
    arg2="$4"

    if has_bad_chars "${req_id}" || has_bad_chars "${action}" || has_bad_chars "${arg1}" || has_bad_chars "${arg2}"; then
        write_status "${req_id}" "error" "${action}" "ERR_INVALID_CHARS" "Invalid control characters in request."
        return
    fi

    case "${action}" in
        SCAN)
            write_status "${req_id}" "busy" "SCAN" "BUSY" "Scanning USB ports..."
            LAST_USB_SIG=$(get_usb_signature)
            STORAGE_JSON=$(scan_storage_json)
            log_ram "SCAN sig=${LAST_USB_SIG}"
            write_status "${req_id}" "done" "SCAN" "OK" "Storage refreshed."
            ;;

        MKDIR)
            if ! is_valid_name "${arg2}"; then
                write_status "${req_id}" "error" "MKDIR" "ERR_INVALID_NAME" "Invalid folder name."
                return
            fi
            r_parent=$(resolve_existing_dir "${arg1}")
            if [ -z "${r_parent}" ] || ! is_writable_parent "${r_parent}"; then
                write_status "${req_id}" "error" "MKDIR" "ERR_READ_ONLY" "Target directory is read-only or invalid."
                return
            fi
            target="${r_parent}/${arg2}"
            if [ -e "${target}" ]; then
                write_status "${req_id}" "error" "MKDIR" "ERR_EXISTS" "A file or folder with this name already exists."
                return
            fi
            write_status "${req_id}" "busy" "MKDIR" "BUSY" "Creating folder..."
            if mkdir -- "${target}" 2>/dev/null; then
                STORAGE_JSON=$(scan_storage_json)
                write_status "${req_id}" "done" "MKDIR" "OK" "Folder created."
            else
                write_status "${req_id}" "error" "MKDIR" "ERR_IO" "Failed to create folder."
            fi
            ;;

        RENAME)
            if ! is_valid_name "${arg2}"; then
                write_status "${req_id}" "error" "RENAME" "ERR_INVALID_NAME" "Invalid target name."
                return
            fi
            r_src=$(resolve_existing_item "${arg1}")
            if [ -z "${r_src}" ] || ! is_writable_item "${r_src}" || is_protected_self "${r_src}"; then
                write_status "${req_id}" "error" "RENAME" "ERR_READ_ONLY" "Source is protected or read-only."
                return
            fi
            r_parent="${r_src%/*}"
            target="${r_parent}/${arg2}"
            if [ -e "${target}" ]; then
                write_status "${req_id}" "error" "RENAME" "ERR_EXISTS" "Target name already exists."
                return
            fi
            write_status "${req_id}" "busy" "RENAME" "BUSY" "Renaming..."
            if mv -- "${r_src}" "${target}" 2>/dev/null; then
                write_status "${req_id}" "done" "RENAME" "OK" "Renamed successfully."
            else
                write_status "${req_id}" "error" "RENAME" "ERR_IO" "Rename failed."
            fi
            ;;

        DELETE)
            r_src=$(resolve_existing_item "${arg1}")
            if [ -z "${r_src}" ] || ! is_writable_item "${r_src}" || is_protected_self "${r_src}"; then
                write_status "${req_id}" "error" "DELETE" "ERR_READ_ONLY" "Target is protected or read-only."
                return
            fi
            if [ ! -e "${r_src}" ] && [ ! -L "${r_src}" ]; then
                write_status "${req_id}" "error" "DELETE" "ERR_NOT_FOUND" "Target not found."
                return
            fi
            write_status "${req_id}" "busy" "DELETE" "BUSY" "Deleting..."
            if rm -rf -- "${r_src}" 2>/dev/null; then
                sync
                STORAGE_JSON=$(scan_storage_json)
                write_status "${req_id}" "done" "DELETE" "OK" "Deleted successfully."
            else
                write_status "${req_id}" "error" "DELETE" "ERR_IO" "Delete failed."
            fi
            ;;

        COPY)
            r_src=$(resolve_existing_item "${arg1}")
            r_dst_dir=$(resolve_existing_dir "${arg2}")
            if [ -z "${r_src}" ] || ! is_readable_path "${r_src}"; then
                write_status "${req_id}" "error" "COPY" "ERR_NOT_FOUND" "Source is invalid or inaccessible."
                return
            fi
            if [ ! -e "${r_src}" ]; then
                write_status "${req_id}" "error" "COPY" "ERR_NOT_FOUND" "Source does not exist."
                return
            fi
            if [ -z "${r_dst_dir}" ] || ! is_writable_parent "${r_dst_dir}"; then
                write_status "${req_id}" "error" "COPY" "ERR_READ_ONLY" "Destination is read-only or invalid."
                return
            fi
            base="${r_src##*/}"
            target="${r_dst_dir}/${base}"
            if is_protected_self "${target}"; then
                write_status "${req_id}" "error" "COPY" "ERR_READ_ONLY" "Protected SyncFiles path."
                return
            fi
            case "${target}" in
                "${r_src}"|"${r_src}/"*)
                    write_status "${req_id}" "error" "COPY" "ERR_SELF_COPY" "Cannot copy a folder into itself."
                    return ;;
            esac
            if [ -e "${target}" ]; then
                write_status "${req_id}" "error" "COPY" "ERR_EXISTS" "Target already exists in destination."
                return
            fi
            if ! check_dest_space "${r_src}" "${r_dst_dir}"; then
                write_status "${req_id}" "error" "COPY" "ERR_NO_SPACE" "Not enough free space in destination."
                return
            fi
            write_status "${req_id}" "busy" "COPY" "BUSY" "Copying..."
            if cp -RP -- "${r_src}" "${target}" 2>/dev/null || cp -R -- "${r_src}" "${target}" 2>/dev/null; then
                sync
                STORAGE_JSON=$(scan_storage_json)
                write_status "${req_id}" "done" "COPY" "OK" "Copied successfully."
            else
                rm -rf -- "${target}" 2>/dev/null
                write_status "${req_id}" "error" "COPY" "ERR_IO" "Copy failed."
            fi
            ;;

        MOVE)
            r_src=$(resolve_existing_item "${arg1}")
            r_dst_dir=$(resolve_existing_dir "${arg2}")
            if [ -z "${r_src}" ] || ! is_writable_item "${r_src}" || is_protected_self "${r_src}"; then
                write_status "${req_id}" "error" "MOVE" "ERR_READ_ONLY" "Source is protected or read-only."
                return
            fi
            if [ ! -e "${r_src}" ] && [ ! -L "${r_src}" ]; then
                write_status "${req_id}" "error" "MOVE" "ERR_NOT_FOUND" "Source does not exist."
                return
            fi
            if [ -z "${r_dst_dir}" ] || ! is_writable_parent "${r_dst_dir}"; then
                write_status "${req_id}" "error" "MOVE" "ERR_READ_ONLY" "Destination is read-only or invalid."
                return
            fi
            base="${r_src##*/}"
            target="${r_dst_dir}/${base}"
            if is_protected_self "${target}"; then
                write_status "${req_id}" "error" "MOVE" "ERR_READ_ONLY" "Protected SyncFiles path."
                return
            fi
            case "${target}" in
                "${r_src}"|"${r_src}/"*)
                    write_status "${req_id}" "error" "MOVE" "ERR_SELF_COPY" "Cannot move a folder into itself."
                    return ;;
            esac
            if [ -e "${target}" ]; then
                write_status "${req_id}" "error" "MOVE" "ERR_EXISTS" "Target already exists in destination."
                return
            fi
            if ! check_dest_space "${r_src}" "${r_dst_dir}"; then
                write_status "${req_id}" "error" "MOVE" "ERR_NO_SPACE" "Not enough free space in destination."
                return
            fi
            write_status "${req_id}" "busy" "MOVE" "BUSY" "Moving..."
            if mv -- "${r_src}" "${target}" 2>/dev/null; then
                sync
                STORAGE_JSON=$(scan_storage_json)
                write_status "${req_id}" "done" "MOVE" "OK" "Moved successfully."
            else
                write_status "${req_id}" "error" "MOVE" "ERR_IO" "Move failed."
            fi
            ;;

        READ_HEAD|READ_TAIL)
            r_src=$(resolve_existing_item "${arg1}")
            if [ -z "${r_src}" ] || ! is_readable_path "${r_src}" || [ ! -f "${r_src}" ]; then
                write_status "${req_id}" "error" "${action}" "ERR_NOT_FOUND" "File unreadable or not found."
                return
            fi
            write_status "${req_id}" "busy" "${action}" "BUSY" "Reading file preview..."
            if [ "${action}" = "READ_HEAD" ]; then
                head -n "${SLICE_LINES}" -- "${r_src}" 2>/dev/null | dd bs=1024 count="${SLICE_MAX_KB}" 2>/dev/null > "${SLICE_TMP}"
            else
                tail -n "${SLICE_LINES}" -- "${r_src}" 2>/dev/null | tail -c $((SLICE_MAX_KB * 1024)) 2>/dev/null > "${SLICE_TMP}"
            fi
            if [ -f "${SLICE_TMP}" ]; then
                chmod 644 "${SLICE_TMP}" 2>/dev/null
                mv -f -- "${SLICE_TMP}" "${SLICE_FILE}"
                write_status "${req_id}" "done" "${action}" "OK" "Preview ready."
            else
                write_status "${req_id}" "error" "${action}" "ERR_IO" "Unable to read file."
            fi
            ;;

        *)
            write_status "${req_id}" "error" "${action}" "ERR_UNKNOWN_CMD" "Unknown daemon action."
            ;;
    esac
}

# ------------------------------------------------------------------------------
# Boucle Principale
# ------------------------------------------------------------------------------

write_status "boot" "idle" "INIT" "OK" "SyncFiles daemon v2.0 ready."
log_ram "Ready, entering main loop"

while true; do
    if [ -f "${CMD_FILE}" ]; then
        if grep -q '^__END__$' "${CMD_FILE}" 2>/dev/null; then
            mv -f -- "${CMD_FILE}" "${CMD_WORK}" 2>/dev/null
            if [ -f "${CMD_WORK}" ]; then
                req_id=""
                action=""
                arg1=""
                arg2=""
                {
                    IFS= read -r req_id
                    IFS= read -r action
                    IFS= read -r arg1
                    IFS= read -r arg2
                } < "${CMD_WORK}"
                rm -f -- "${CMD_WORK}"
                process_command "${req_id}" "${action}" "${arg1}" "${arg2}"
            fi
        fi
    fi

    CUR_SIG=$(get_usb_signature)
    if [ "${CUR_SIG}" != "${LAST_USB_SIG}" ]; then
        sleep 1
        CUR_SIG=$(get_usb_signature)
        LAST_USB_SIG="${CUR_SIG}"
        STORAGE_JSON=$(scan_storage_json)
        log_ram "USB change sig=${CUR_SIG}"
        write_status "auto" "idle" "SCAN" "OK" "USB storage updated."
    elif [ -n "${CUR_SIG}" ]; then
        case "${STORAGE_JSON}" in
            *'"mounted":true'*) ;;
            *)
                STORAGE_JSON=$(scan_storage_json)
                log_ram "USB late mount retry sig=${CUR_SIG}"
                write_status "auto" "idle" "SCAN" "OK" "USB storage updated."
                ;;
        esac
    fi

    sleep 1
done
