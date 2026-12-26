#!/bin/sh
################################################################################
# SyncFiles Daemon (QNX 6.x / Ford SYNC 3.4)
# Author : GaRy delaMer
# Role   : Secure file operations, USB/df-k probing, large log slicing
# Rules  : Zero writes when idle; RAM IPC (/fs/tmpfs/syncfiles); strict whitelist
################################################################################

PATH=/fs/rwdata/dev:/bin:/usr/bin:/sbin:/usr/sbin:$PATH

DATA_DIR="/fs/images/fmods_mods_data/syncfiles"
IPC_DIR="/fs/tmpfs/syncfiles"
CMD_FILE="${IPC_DIR}/cmd.txt"
CMD_WORK="${IPC_DIR}/cmd.work"
STATUS_FILE="${IPC_DIR}/status.json"
STATUS_TMP="${IPC_DIR}/status.json.tmp"
SLICE_FILE="${IPC_DIR}/slice.txt"
SLICE_TMP="${IPC_DIR}/slice.txt.tmp"
PID_FILE="${IPC_DIR}/daemon.pid"

# Reserve de securite sur /fs/images (20 Mo en Ko)
IMAGES_MIN_FREE_KB=20480
# Limite d'octet pour READ_HEAD / READ_TAIL (128 Ko)
SLICE_MAX_BYTES=131072
SLICE_LINES=300

mkdir -p -- "${DATA_DIR}" "${IPC_DIR}"
echo "$$" > "${PID_FILE}"

# ------------------------------------------------------------------------------
# Utilitaires JSON / Chemins / Validation
# ------------------------------------------------------------------------------

json_escape() {
    printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g' | tr '\r\n\t' '   '
}

has_bad_chars() {
    case "$1" in
        *[![:print:]]*) return 0 ;;
    esac
    return 1
}

strip_trailing_slash() {
    p="$1"
    while [ "${p}" != "/" ] && [ "${p%/}" != "${p}" ]; do
        p="${p%/}"
    done
    printf '%s' "${p}"
}

# Resout le chemin physique canonique d'un dossier existant via cd -P / pwd -P
resolve_existing_dir() {
    d=$(strip_trailing_slash "$1")
    [ -d "${d}" ] || return 1
    (cd -P -- "${d}" 2>/dev/null && pwd -P)
}

# Resout le chemin canonique d'un element existant (fichier ou dossier, sans suivre un symlink final)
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

# Resout le chemin canonique d'une cible potentiellement inexistante (parent doit exister)
resolve_target_path() {
    raw=$(strip_trailing_slash "$1")
    case "${raw}" in
        /*) ;;
        *) return 1 ;;
    esac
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

# Verifie si le nom de fichier simple est sain (pas de slash, pas . ou ..)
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
# Whitelist stricte Anti-Brick (Lecture vs Ecriture)
# ------------------------------------------------------------------------------

# Lecture seule autorisee : /fs/usb0..3, /fs/images, /fs/mp, /fs/rwdata
# Exclut strictement /fs/usb8 (virtual_usb.img de Custom Apps Loader)
is_readable_path() {
    case "$1" in
        /fs/usb0|/fs/usb0/*|\
        /fs/usb1|/fs/usb1/*|\
        /fs/usb2|/fs/usb2/*|\
        /fs/usb3|/fs/usb3/*|\
        /fs/images|/fs/images/*|\
        /fs/mp|/fs/mp/*|\
        /fs/rwdata|/fs/rwdata/*)
            return 0 ;;
        *)
            return 1 ;;
    esac
}

# Dossier parent autorise en ecriture (y compris la racine /fs/usb0..3 ou /fs/images/fmods_mods_data)
is_writable_parent() {
    case "$1" in
        /fs/usb0|/fs/usb0/*|\
        /fs/usb1|/fs/usb1/*|\
        /fs/usb2|/fs/usb2/*|\
        /fs/usb3|/fs/usb3/*|\
        /fs/images/fmods_mods_data|/fs/images/fmods_mods_data/*)
            return 0 ;;
        *)
            return 1 ;;
    esac
}

# Element cible modifiable / supprimable (jamais les racines usbX ni fmods_mods_data ni syncfiles)
is_writable_item() {
    case "$1" in
        /fs/images/fmods_mods_data/syncfiles|/fs/images/fmods_mods_data/syncfiles/*)
            return 1 ;;
        /fs/usb0/*|/fs/usb1/*|/fs/usb2/*|/fs/usb3/*|\
        /fs/images/fmods_mods_data/*)
            return 0 ;;
        *)
            return 1 ;;
    esac
}

# Pour COPY/MKDIR dans le dossier syncfiles : autorise creation de sous-dossiers/copies
# sans jamais ecraser les fichiers du demon
is_protected_self() {
    case "$1" in
        /fs/images/fmods_mods_data/syncfiles|\
        /fs/images/fmods_mods_data/syncfiles/syncfilesd.sh|\
        /fs/images/fmods_mods_data/syncfiles/langs|\
        /fs/images/fmods_mods_data/syncfiles/langs/*|\
        /fs/images/fmods_mods_data/syncfiles/docs|\
        /fs/images/fmods_mods_data/syncfiles/docs/*)
            return 0 ;;
        *)
            return 1 ;;
    esac
}

# ------------------------------------------------------------------------------
# Parsing fiable df -k QNX (jeton avant %) + Probe USB RW
# ------------------------------------------------------------------------------

# Renvoie "total_kb avail_kb pct mount" pour un chemin donne
get_df_info() {
    target="$1"
    line=$(df -k "${target}" 2>/dev/null | awk '
        NR > 1 {
            for (i = 1; i <= NF; i++) {
                if ($i ~ /%$/ && i >= 4) {
                    pct = $i
                    sub(/%/, "", pct)
                    avail = $(i - 1)
                    total = $(i - 3)
                    mnt = ""
                    if (i < NF) mnt = $(i + 1)
                    if (total ~ /^[0-9]+$/ && avail ~ /^[0-9]+$/) {
                        printf "%s %s %s %s\n", total, avail, pct, mnt
                        exit
                    }
                }
            }
        }
    ')
    [ -n "${line}" ] && printf '%s' "${line}"
}

# Verifie qu'un port USB est reellement monte (mountpoint == /fs/usbX) et teste RW
probe_usb_port() {
    u="$1"
    upath="/fs/usb${u}"
    if [ ! -d "${upath}" ]; then
        printf '{"port":"usb%s","path":"%s","mounted":false,"rw":false,"totalKb":0,"availKb":0}' "${u}" "${upath}"
        return
    fi

    df_res=$(get_df_info "${upath}")
    if [ -z "${df_res}" ]; then
        printf '{"port":"usb%s","path":"%s","mounted":false,"rw":false,"totalKb":0,"availKb":0}' "${u}" "${upath}"
        return
    fi

    set -- ${df_res}
    tot_kb="$1"
    avl_kb="$2"
    mnt="$4"

    if [ "${mnt}" != "${upath}" ]; then
        printf '{"port":"usb%s","path":"%s","mounted":false,"rw":false,"totalKb":0,"availKb":0}' "${u}" "${upath}"
        return
    fi

    rw="false"
    probe="${upath}/.syncfiles_rw_probe_$$"
    if ( : > "${probe}" ) 2>/dev/null; then
        rm -f -- "${probe}" 2>/dev/null
        rw="true"
    fi

    printf '{"port":"usb%s","path":"%s","mounted":true,"rw":%s,"totalKb":%s,"availKb":%s}' \
        "${u}" "${upath}" "${rw}" "${tot_kb}" "${avl_kb}"
}

scan_storage_json() {
    u0=$(probe_usb_port 0)
    u1=$(probe_usb_port 1)
    u2=$(probe_usb_port 2)
    u3=$(probe_usb_port 3)

    img_tot=0
    img_avl=0
    img_df=$(get_df_info "/fs/images/fmods_mods_data")
    if [ -n "${img_df}" ]; then
        set -- ${img_df}
        img_tot="$1"
        img_avl="$2"
    fi

    printf '{"usbs":[%s,%s,%s,%s],"imagesTotalKb":%s,"imagesAvailKb":%s}' \
        "${u0}" "${u1}" "${u2}" "${u3}" "${img_tot}" "${img_avl}"
}

# Cache stockage en memoire RAM (mis a jour au demarrage + sur SCAN ou apres ecriture)
STORAGE_JSON=$(scan_storage_json)

write_status() {
    req_id="$1"
    state="$2"
    action="$3"
    code="$4"
    msg="$5"
    ts=$(date +%s 2>/dev/null || echo 0)

    esc_req=$(json_escape "${req_id}")
    esc_st=$(json_escape "${state}")
    esc_act=$(json_escape "${action}")
    esc_code=$(json_escape "${code}")
    esc_msg=$(json_escape "${msg}")

    printf '{"pid":%s,"ts":%s,"reqId":"%s","state":"%s","action":"%s","code":"%s","message":"%s","storage":%s}\n' \
        "$$" "${ts}" "${esc_req}" "${esc_st}" "${esc_act}" "${esc_code}" "${esc_msg}" "${STORAGE_JSON}" \
        > "${STATUS_TMP}" && mv -f "${STATUS_TMP}" "${STATUS_FILE}"
}

# Controle l'espace libre destination avant COPY / MOVE
check_dest_space() {
    src_path="$1"
    dst_dir="$2"

    src_kb=$(du -sk -- "${src_path}" 2>/dev/null | awk 'NR==1{print $1}')
    [ -z "${src_kb}" ] && src_kb=0

    df_res=$(get_df_info "${dst_dir}")
    [ -z "${df_res}" ] && return 1
    set -- ${df_res}
    avl_kb="$2"

    need_kb="${src_kb}"
    case "${dst_dir}" in
        /fs/images|/fs/images/*)
            need_kb=$((src_kb + IMAGES_MIN_FREE_KB))
            ;;
    esac

    if [ "${avl_kb}" -lt "${need_kb}" ]; then
        return 1
    fi
    return 0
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
            STORAGE_JSON=$(scan_storage_json)
            write_status "${req_id}" "done" "SCAN" "OK" "Storage refreshed."
            ;;

        MKDIR)
            # arg1 = dossier parent, arg2 = nom du nouveau dossier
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
            # arg1 = chemin complet source, arg2 = nouveau nom simple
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
            # arg1 = chemin complet cible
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
            # arg1 = chemin complet source, arg2 = dossier parent destination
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
            if cp -RP -- "${r_src}" "${target}" 2>/dev/null; then
                sync
                STORAGE_JSON=$(scan_storage_json)
                write_status "${req_id}" "done" "COPY" "OK" "Copied successfully."
            else
                rm -rf -- "${target}" 2>/dev/null
                write_status "${req_id}" "error" "COPY" "ERR_IO" "Copy failed."
            fi
            ;;

        MOVE)
            # arg1 = chemin complet source, arg2 = dossier parent destination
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
            # Si meme filesystem rapide sinon verification espace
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
            # arg1 = chemin fichier lisible
            r_src=$(resolve_existing_item "${arg1}")
            if [ -z "${r_src}" ] || ! is_readable_path "${r_src}" || [ ! -f "${r_src}" ]; then
                write_status "${req_id}" "error" "${action}" "ERR_NOT_FOUND" "File unreadable or not found."
                return
            fi
            write_status "${req_id}" "busy" "${action}" "BUSY" "Reading file preview..."
            if [ "${action}" = "READ_HEAD" ]; then
                head -n "${SLICE_LINES}" -- "${r_src}" 2>/dev/null | dd bs=1 count="${SLICE_MAX_BYTES}" 2>/dev/null > "${SLICE_TMP}"
            else
                tail -n "${SLICE_LINES}" -- "${r_src}" 2>/dev/null | tail -c "${SLICE_MAX_BYTES}" 2>/dev/null > "${SLICE_TMP}"
            fi
            if [ -f "${SLICE_TMP}" ]; then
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
# Initialisation & Boucle Principale (0 ecriture flash au repos)
# ------------------------------------------------------------------------------

write_status "boot" "idle" "INIT" "OK" "SyncFiles daemon ready."

while true; do
    if [ -f "${CMD_FILE}" ]; then
        # Attend que le marqueur __END__ soit ecrit par QML (max ~1s)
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
    sleep 1
done
