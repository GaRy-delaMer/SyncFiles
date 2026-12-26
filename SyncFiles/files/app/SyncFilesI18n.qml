import QtQuick 2.6

Item {
    id: i18n

    property string dataDir: "/fs/images/fmods_mods_data/syncfiles"
    property string langsDir: dataDir + "/langs"
    property string configPath: dataDir + "/config.json"

    property string langMode: "auto"     // "auto", "en", "fr", "de"
    property string themeMode: "auto"    // "auto", "day", "night"
    property string activeLang: "en"
    property var translations: ({})

    // Fallback integre minimal (garantit 0 texte vide meme si JSON absent)
    property var fallbackEn: ({
        "shortcut_usb": "USB",
        "shortcut_mods": "Mods",
        "shortcut_mp": "MP (RO)",
        "shortcut_rw": "RW (RO)",
        "shortcut_about": "About",
        "badge_ro": "READ ONLY",
        "badge_rw": "RW OK",
        "btn_parent": "Up",
        "btn_refresh": "Refresh",
        "btn_new_folder": "+ Folder",
        "sort_name": "Name",
        "sort_size": "Size",
        "sort_type": "Type",
        "empty_folder": "Empty folder or restricted access",
        "folder_label": "DIR",
        "act_btn": "Select",
        "act_copy": "Copy",
        "act_cut": "Cut",
        "act_rename": "Rename",
        "act_delete": "Delete",
        "act_cancel": "Cancel",
        "act_paste": "Paste here",
        "act_clear": "Clear",
        "clip_copy": "Ready to copy:",
        "clip_move": "Ready to move:",
        "busy_working": "Operation in progress...",
        "err_ro_zone": "Action blocked: Read-Only system zone",
        "err_protected": "Action blocked: Protected SyncFiles file",
        "usb_none": "No USB drive detected (usb0-usb3)",
        "usb_select_title": "Select USB Port",
        "usb_free": "free",
        "usb_ro": "Read-Only",
        "confirm_delete_title": "Confirm Deletion",
        "confirm_delete_body": "Permanently delete this item?",
        "confirm_other_mod": "WARNING: This folder belongs to another installed mod!",
        "btn_confirm_delete": "Delete",
        "btn_close": "Close",
        "kb_new_folder": "New Folder Name",
        "kb_rename": "Rename Item",
        "kb_ok": "OK",
        "viewer_prev": "Prev",
        "viewer_next": "Next",
        "viewer_zoom": "Zoom",
        "viewer_wrap": "Wrap",
        "viewer_head": "Head (300L)",
        "viewer_tail": "Tail (300L)",
        "viewer_large_note": "Large file preview (truncated for safety)",
        "viewer_img_too_big": "Image > 10 MB skipped to protect SYNC 3 memory",
        "about_title": "About SyncFiles",
        "about_lang": "Language",
        "about_theme": "Theme",
        "about_daemon": "Daemon Status",
        "about_images_free": "Mods Partition Free",
        "about_readme": "Documentation",
        "opt_auto": "Auto",
        "opt_day": "Day",
        "opt_night": "Night",
        "status_active": "Active",
        "status_inactive": "Not running",
        "ERR_READ_ONLY": "Blocked: Read-Only destination or protected path",
        "ERR_NO_SPACE": "Not enough free space on destination",
        "ERR_EXISTS": "An item with this name already exists",
        "ERR_SELF_COPY": "Cannot copy or move a folder into itself",
        "ERR_INVALID_NAME": "Invalid name",
        "ERR_NOT_FOUND": "Source or target not found",
        "ERR_IO": "I/O error during operation"
    })

    function detectSystemLang() {
        var loc = ""
        try {
            loc = String(Qt.locale().name || "").toLowerCase()
        } catch (e) {
            loc = ""
        }
        if (loc.indexOf("fr") === 0) return "fr"
        if (loc.indexOf("de") === 0) return "de"
        return "en"
    }

    function readTextFile(path) {
        try {
            var xhr = new XMLHttpRequest()
            xhr.open("GET", "file://" + path, false)
            xhr.send(null)
            if (xhr.status === 0 || xhr.status === 200) {
                return xhr.responseText || ""
            }
        } catch (e) {}
        return ""
    }

    function writeTextFile(path, text) {
        try {
            var xhr = new XMLHttpRequest()
            xhr.open("PUT", "file://" + path, false)
            xhr.send(text)
            return true
        } catch (e) {}
        return false
    }

    function loadLanguage(code) {
        var target = (code === "auto") ? detectSystemLang() : code
        if (target !== "fr" && target !== "de" && target !== "en") {
            target = "en"
        }
        activeLang = target

        var loaded = ({})
        var raw = readTextFile(langsDir + "/" + target + ".json")
        if (raw.length > 0) {
            try {
                loaded = JSON.parse(raw)
            } catch (e) {
                loaded = ({})
            }
        }
        translations = loaded
    }

    function loadConfig() {
        var raw = readTextFile(configPath)
        if (raw.length > 0) {
            try {
                var cfg = JSON.parse(raw)
                if (cfg.langMode === "auto" || cfg.langMode === "en" || cfg.langMode === "fr" || cfg.langMode === "de") {
                    langMode = cfg.langMode
                }
                if (cfg.themeMode === "auto" || cfg.themeMode === "day" || cfg.themeMode === "night") {
                    themeMode = cfg.themeMode
                }
            } catch (e) {}
        }
        loadLanguage(langMode)
    }

    function saveConfig() {
        var obj = {
            langMode: langMode,
            themeMode: themeMode
        }
        writeTextFile(configPath, JSON.stringify(obj, null, 2) + "\n")
    }

    function setLangMode(mode) {
        langMode = mode
        loadLanguage(mode)
        saveConfig()
    }

    function setThemeMode(mode) {
        themeMode = mode
        saveConfig()
    }

    function t(key) {
        if (translations && translations[key] !== undefined && translations[key] !== "") {
            return String(translations[key])
        }
        if (fallbackEn[key] !== undefined) {
            return String(fallbackEn[key])
        }
        return String(key)
    }

    Component.onCompleted: {
        loadConfig()
    }
}
