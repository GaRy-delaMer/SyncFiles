import QtQuick 2.6

Item {
    id: root
    visible: false

    property string langMode: "auto"
    property string effectiveLang: "en"
    property string langsDir: "/fs/images/fmods_apps_data/SyncFiles/langs"
    property var externalDict: ({})

    property var fallbackDict: ({
        "shortcut_usb": "USB",
        "shortcut_apps": "Apps",
        "shortcut_mods": "Mods",
        "shortcut_mp": "MP",
        "shortcut_rwdata": "RWData",
        "shortcut_tmp": "TMP",
        "shortcut_about": "About",
        "sidebar_title": "Places",
        "sidebar_settings": "Settings & Info",
        "section_folders": "Folders ({0})",
        "section_files": "Files ({0})",
        "btn_expand": "Expand",
        "btn_restore": "Split",
        "label_usb_none": "No USB",
        "badge_ro": "READ ONLY",
        "badge_rw": "RW OK",
        "btn_up": "Up",
        "btn_sort_name": "Name",
        "btn_sort_size": "Size",
        "btn_sort_date": "Date",
        "btn_new_folder": "+ Folder",
        "btn_refresh": "Scan",
        "btn_copy": "Copy",
        "btn_cut": "Move",
        "btn_rename": "Rename",
        "btn_delete": "Delete",
        "btn_paste": "Paste here",
        "btn_clear": "Clear",
        "btn_cancel": "Cancel",
        "btn_close": "Close",
        "btn_ok": "OK",
        "btn_yes_delete": "Delete",
        "btn_info": "Info",
        "btn_wrap": "Wrap",
        "btn_head": "Start",
        "btn_tail": "End",
        "label_folder": "Folder",
        "label_empty": "Empty folder or restricted access.",
        "label_clipboard_copy": "Copy: {0}",
        "label_clipboard_cut": "Move: {0}",
        "label_busy": "Working...",
        "label_no_usb": "No USB stick detected (usb0-usb7).",
        "label_usb_ro": "RO",
        "label_usb_rw": "RW",
        "dlg_mkdir_title": "New folder",
        "dlg_rename_title": "Rename item",
        "dlg_delete_title": "Confirm deletion",
        "dlg_delete_msg": "Delete this item permanently?",
        "dlg_delete_other_mod": "Warning: this path belongs to another mod/app data folder!",
        "dlg_usb_title": "Select USB drive",
        "dlg_about_title": "About & Settings",
        "dlg_about_lang": "Language",
        "dlg_about_theme": "Theme",
        "dlg_about_sidebar": "Sidebar",
        "side_left": "Left",
        "side_right": "Right",
        "dlg_about_daemon": "Helper",
        "dlg_about_images_free": "Free (/fs/images)",
        "dlg_about_readme": "Documentation",
        "theme_auto": "Auto",
        "theme_dark": "Night",
        "theme_light": "Day",
        "lang_auto": "Auto",
        "daemon_active": "Active",
        "daemon_offline": "Offline",
        "viewer_too_large_img": "Image too large (> 10 MB) to open safely on SYNC 3.",
        "viewer_large_text": "Large file ({0}). Showing slice (max 300 lines / 128 KB).",
        "viewer_loading": "Loading...",
        "viewer_error": "Unable to read file.",
        "kb_space": "SPACE",
        "kb_del": "DEL",
        "kb_clr": "CLR",
        "busy_COPY": "Copying: {0}",
        "busy_MOVE": "Moving: {0}",
        "busy_DELETE": "Deleting: {0}",
        "busy_RENAME": "Renaming to: {0}",
        "busy_MKDIR": "Creating folder: {0}",
        "busy_SCAN": "Scanning USB ports...",
        "err_ERR_READ_ONLY": "Action blocked: read-only or protected path.",
        "err_ERR_NO_SPACE": "Not enough free space (150 MB reserve on /fs/images).",
        "err_ERR_EXISTS": "An item with this name already exists.",
        "err_ERR_SELF_COPY": "Cannot copy/move a folder into itself.",
        "err_ERR_INVALID_NAME": "Invalid file or folder name.",
        "err_ERR_INVALID_CHARS": "Invalid control characters.",
        "err_ERR_NOT_FOUND": "Item not found or unreadable.",
        "err_ERR_IO": "Input/output error.",
        "err_ERR_UNKNOWN_CMD": "Unknown helper command.",
        "ok_MKDIR": "Folder created.",
        "ok_RENAME": "Item renamed.",
        "ok_DELETE": "Item deleted.",
        "ok_COPY": "Copy completed.",
        "ok_MOVE": "Move completed.",
        "ok_SCAN": "USB storage refreshed."
    })

    function detectSystemLang() {
        try {
            var name = String(Qt.locale().name || "").toLowerCase()
            if (name.indexOf("fr") === 0) return "fr"
            if (name.indexOf("de") === 0) return "de"
        } catch (e) {}
        return "en"
    }

    function applyMode(mode) {
        var m = String(mode || "auto").toLowerCase()
        if (m !== "auto" && m !== "en" && m !== "fr" && m !== "de") m = "auto"
        langMode = m
        effectiveLang = (m === "auto") ? detectSystemLang() : m
        loadExternal(effectiveLang)
    }

    function loadExternal(code) {
        externalDict = ({})
        try {
            var xhr = new XMLHttpRequest()
            xhr.open("GET", "file://" + langsDir + "/" + code + ".json", false)
            xhr.send(null)
            if ((xhr.status === 0 || xhr.status === 200) && xhr.responseText) {
                var parsed = JSON.parse(xhr.responseText)
                if (parsed && typeof parsed === "object") externalDict = parsed
            }
        } catch (e) {}
    }

    function tr(key, fallback) {
        if (externalDict && externalDict[key] !== undefined && externalDict[key] !== null) {
            return String(externalDict[key])
        }
        if (fallbackDict && fallbackDict[key] !== undefined) {
            return String(fallbackDict[key])
        }
        return (fallback !== undefined) ? String(fallback) : String(key)
    }

    function trf(key, arg0, arg1) {
        var s = tr(key, key)
        if (arg0 !== undefined && arg0 !== null) s = s.replace("{0}", String(arg0))
        if (arg1 !== undefined && arg1 !== null) s = s.replace("{1}", String(arg1))
        return s
    }

    Component.onCompleted: {
        applyMode("auto")
    }
}
