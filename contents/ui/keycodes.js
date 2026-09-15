.pragma library

// Decodes the ints returned by org.kde.KGlobalAccel.shortcutKeys()/defaultShortcutKeys().
// Each int packs Qt::KeyboardModifier flags (upper bits) with a Qt::Key value (lower 25 bits),
// e.g. Qt::ControlModifier | Qt::Key_S. This is the same encoding QKeySequence uses internally.
// Verified against a live session: Alt+F4 (Window Close) = 0x09000033, Meta+W (Overview) =
// 0x10000057, bare Meta press (app launcher) = 0x01000022.

const MODIFIERS = [
    { mask: 0x10000000, label: "Meta" },   // Qt::MetaModifier
    { mask: 0x04000000, label: "Ctrl" },   // Qt::ControlModifier
    { mask: 0x08000000, label: "Alt" },    // Qt::AltModifier
    { mask: 0x02000000, label: "Shift" }   // Qt::ShiftModifier
];
const KEY_MASK = 0x01FFFFFF;

// Covers the common cases. Anything not listed here falls back to a hex code in decodeShortcut()
// rather than silently dropping the shortcut - see SPEC.md milestone 2.
const KEY_NAMES = {
    // Printable ASCII symbols
    0x20: "Space",
    0x21: "!",
    0x22: "\"",
    0x23: "#",
    0x24: "$",
    0x25: "%",
    0x26: "&",
    0x27: "'",
    0x28: "(",
    0x29: ")",
    0x2a: "*",
    0x2b: "+",
    0x2c: ",",
    0x2d: "-",
    0x2e: ".",
    0x2f: "/",
    
    // Numbers
    0x30: "0", 0x31: "1", 0x32: "2", 0x33: "3", 0x34: "4",
    0x35: "5", 0x36: "6", 0x37: "7", 0x38: "8", 0x39: "9",
    
    0x3a: ":",
    0x3b: ";",
    0x3c: "<",
    0x3d: "=",
    0x3e: ">",
    0x3f: "?",
    0x40: "@",

    // Letters (A-Z)
    0x41: "A", 0x42: "B", 0x43: "C", 0x44: "D", 0x45: "E", 0x46: "F", 0x47: "G",
    0x48: "H", 0x49: "I", 0x4a: "J", 0x4b: "K", 0x4c: "L", 0x4d: "M", 0x4e: "N",
    0x4f: "O", 0x50: "P", 0x51: "Q", 0x52: "R", 0x53: "S", 0x54: "T", 0x55: "U",
    0x56: "V", 0x57: "W", 0x58: "X", 0x59: "Y", 0x5a: "Z",
    
    0x5b: "[",
    0x5c: "\\",
    0x5d: "]",
    0x5e: "^",
    0x5f: "_",
    0x60: "`",
    0x7b: "{",
    0x7c: "|",
    0x7d: "}",
    0x7e: "~",

    // Special Keys (including swapped Return/Enter correction)
    0x01000000: "Escape",
    0x01000001: "Tab",
    0x01000002: "Backtab",
    0x01000003: "Backspace",
    0x01000004: "Return", // Qt::Key_Return is 0x01000004
    0x01000005: "Enter",  // Qt::Key_Enter is 0x01000005
    0x01000006: "Insert",
    0x01000007: "Delete",
    0x01000008: "Pause",
    0x01000009: "Print",
    0x0100000a: "SysReq",
    0x0100000b: "Clear",
    
    // Navigation Keys
    0x01000010: "Home",
    0x01000011: "End",
    0x01000012: "Left",
    0x01000013: "Up",
    0x01000014: "Right",
    0x01000015: "Down",
    0x01000016: "PageUp",
    0x01000017: "PageDown",
    
    // Modifiers
    0x01000020: "Shift",
    0x01000021: "Ctrl",
    0x01000022: "Meta",
    0x01000023: "Alt",
    0x01000024: "CapsLock",
    0x01000025: "NumLock",
    0x01000026: "ScrollLock",
    
    // Function Keys
    0x01000030: "F1", 0x01000031: "F2", 0x01000032: "F3", 0x01000033: "F4",
    0x01000034: "F5", 0x01000035: "F6", 0x01000036: "F7", 0x01000037: "F8",
    0x01000038: "F9", 0x01000039: "F10", 0x0100003a: "F11", 0x0100003b: "F12",
    0x0100003c: "F13", 0x0100003d: "F14", 0x0100003e: "F15", 0x0100003f: "F16",
    0x01000040: "F17", 0x01000041: "F18", 0x01000042: "F19", 0x01000043: "F20",
    0x01000044: "F21", 0x01000045: "F22", 0x01000046: "F23", 0x01000047: "F24",
    0x01000048: "F25", 0x01000049: "F26", 0x0100004a: "F27", 0x0100004b: "F28",
    0x0100004c: "F29", 0x0100004d: "F30", 0x0100004e: "F31", 0x0100004f: "F32",
    0x01000050: "F33", 0x01000051: "F34", 0x01000052: "F35",
    
    // Super / Hyper / Menu
    0x01000053: "Super",
    0x01000054: "Super", // Right Super key
    0x01000055: "Menu",
    0x01000056: "Hyper",
    0x01000057: "Hyper",
    0x01000058: "Help",
    
    // Media / Hardware Keys
    0x01000061: "Back",
    0x01000062: "Forward",
    0x01000063: "Stop",
    0x01000064: "Refresh",
    0x01000070: "VolumeDown",
    0x01000071: "VolumeMute",
    0x01000072: "VolumeUp",
    0x01000073: "BassBoost",
    0x01000074: "BassUp",
    0x01000075: "BassDown",
    0x01000076: "TrebleUp",
    0x01000077: "TrebleDown",
    0x01000080: "MediaPlay",
    0x01000081: "MediaStop",
    0x01000082: "MediaPrevious",
    0x01000083: "MediaNext",
    0x01000084: "MediaRecord",
    0x01000085: "MediaPause",
    0x01000086: "MediaTogglePlayPause",
    
    // Launch Keys
    0x01000090: "HomePage",
    0x01000091: "Favorites",
    0x01000092: "Search",
    0x01000093: "Standby",
    0x01000094: "OpenUrl",
    0x01000095: "LaunchMail",
    0x01000096: "LaunchMedia",
    0x01000097: "Launch0",
    0x01000098: "Launch1"
};

function decodeShortcut(intVal, i18nFunc) {
    if (intVal === 0 || intVal === undefined || intVal === null) {
        return "";
    }

    const parts = [];
    for (const mod of MODIFIERS) {
        if (intVal & mod.mask) {
            parts.push(i18nFunc ? i18nFunc(mod.label) : mod.label);
        }
    }

    const keyCode = intVal & KEY_MASK;
    const keyName = KEY_NAMES[keyCode];
    const resolvedKeyName = keyName !== undefined 
        ? (i18nFunc ? i18nFunc(keyName) : keyName) 
        : ("0x" + keyCode.toString(16).toUpperCase());

    // Deduplicate if resolvedKeyName is already in parts to avoid e.g. "Meta+Meta"
    if (parts.indexOf(resolvedKeyName) === -1) {
        parts.push(resolvedKeyName);
    }

    return parts.join("+");
}

// Decodes one QKeySequence: up to 4 chained key-presses (e.g. "Ctrl+K, Ctrl+S"), 0 = unused slot.
function decodeKeySequence(ints, i18nFunc) {
    if (!ints || ints.length === 0) {
        return "";
    }
    return ints
        .filter(v => v !== 0)
        .map(v => decodeShortcut(v, i18nFunc))
        .join(", ");
}

// shortcutKeys()/defaultShortcutKeys() return a QSet<QKeySequence> - alternate bindings for the
// same action. busctl --json=short marshals each QKeySequence as a 1-element array wrapping its
// "ai" field (a struct-with-one-field artifact), so each entry here looks like [[k1,k2,k3,k4]].
function decodeShortcutList(rawSequences, i18nFunc) {
    if (!rawSequences || rawSequences.length === 0) {
        return "";
    }
    return rawSequences
        .map(seq => decodeKeySequence((seq && seq[0]) || [], i18nFunc))
        .filter(s => s.length > 0)
        .join(" / ");
}

// Decodes a flat list of alternate shortcut key combinations (e.g. [key1, key2]).
// This format is returned by allShortcutInfos() in the component interface.
function decodeFlatShortcutList(ints, i18nFunc) {
    if (!ints || ints.length === 0) {
        return "";
    }
    return ints
        .filter(v => v !== 0)
        .map(v => decodeShortcut(v, i18nFunc))
        .filter(s => s.length > 0)
        .join(" / ");
}
