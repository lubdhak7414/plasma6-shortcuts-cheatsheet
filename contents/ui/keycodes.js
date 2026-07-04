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
    0x20: "Space", 0x30: "0", 0x31: "1", 0x32: "2", 0x33: "3", 0x34: "4",
    0x35: "5", 0x36: "6", 0x37: "7", 0x38: "8", 0x39: "9",
    0x41: "A", 0x42: "B", 0x43: "C", 0x44: "D", 0x45: "E", 0x46: "F", 0x47: "G",
    0x48: "H", 0x49: "I", 0x4A: "J", 0x4B: "K", 0x4C: "L", 0x4D: "M", 0x4E: "N",
    0x4F: "O", 0x50: "P", 0x51: "Q", 0x52: "R", 0x53: "S", 0x54: "T", 0x55: "U",
    0x56: "V", 0x57: "W", 0x58: "X", 0x59: "Y", 0x5A: "Z",
    0x01000000: "Escape", 0x01000001: "Tab", 0x01000003: "Backspace",
    0x01000004: "Enter", 0x01000005: "Return", 0x01000006: "Insert",
    0x01000007: "Delete", 0x01000009: "Print", 0x0100000A: "SysReq",
    0x01000010: "Home", 0x01000011: "End",
    0x01000012: "Left", 0x01000013: "Up", 0x01000014: "Right", 0x01000015: "Down",
    0x01000016: "PageUp", 0x01000017: "PageDown",
    0x01000020: "Shift", 0x01000021: "Ctrl", 0x01000022: "Meta", 0x01000023: "Alt",
    0x01000024: "CapsLock", 0x01000025: "NumLock", 0x01000026: "ScrollLock",
    0x01000030: "F1", 0x01000031: "F2", 0x01000032: "F3", 0x01000033: "F4",
    0x01000034: "F5", 0x01000035: "F6", 0x01000036: "F7", 0x01000037: "F8",
    0x01000038: "F9", 0x01000039: "F10", 0x0100003A: "F11", 0x0100003B: "F12",
    0x01000053: "Super", 0x01000055: "Menu",
    // Multimedia keys - common on real keyboards and the first entries most users will see
    // (Media Controller/Audio Volume components), so worth covering despite the hex fallback.
    0x01000070: "VolumeDown", 0x01000071: "VolumeMute", 0x01000072: "VolumeUp",
    0x01000080: "MediaPlay", 0x01000081: "MediaStop", 0x01000082: "MediaPrevious",
    0x01000083: "MediaNext", 0x01000084: "MediaRecord", 0x01000085: "MediaPause",
    0x01000086: "MediaTogglePlayPause"
};

function decodeShortcut(intVal) {
    if (intVal === 0 || intVal === undefined || intVal === null) {
        return "";
    }

    const parts = [];
    for (const mod of MODIFIERS) {
        if (intVal & mod.mask) {
            parts.push(mod.label);
        }
    }

    const keyCode = intVal & KEY_MASK;
    const keyName = KEY_NAMES[keyCode];
    // A bare modifier press (e.g. Meta alone) already has its name as the "key" itself, and the
    // MODIFIERS loop above wouldn't have added it since Qt doesn't set a key's own modifier bit
    // when that key is pressed alone - so don't dedupe here, just append.
    parts.push(keyName !== undefined ? keyName : ("0x" + keyCode.toString(16)));

    return parts.join("+");
}

// Decodes one QKeySequence: up to 4 chained key-presses (e.g. "Ctrl+K, Ctrl+S"), 0 = unused slot.
function decodeKeySequence(ints) {
    if (!ints || ints.length === 0) {
        return "";
    }
    return ints
        .filter(v => v !== 0)
        .map(decodeShortcut)
        .join(", ");
}

// shortcutKeys()/defaultShortcutKeys() return a QSet<QKeySequence> - alternate bindings for the
// same action. busctl --json=short marshals each QKeySequence as a 1-element array wrapping its
// "ai" field (a struct-with-one-field artifact), so each entry here looks like [[k1,k2,k3,k4]].
function decodeShortcutList(rawSequences) {
    if (!rawSequences || rawSequences.length === 0) {
        return "";
    }
    return rawSequences
        .map(seq => decodeKeySequence((seq && seq[0]) || []))
        .filter(s => s.length > 0)
        .join(" / ");
}

// Decodes a flat list of alternate shortcut key combinations (e.g. [key1, key2]).
// This format is returned by allShortcutInfos() in the component interface.
function decodeFlatShortcutList(ints) {
    if (!ints || ints.length === 0) {
        return "";
    }
    return ints
        .filter(v => v !== 0)
        .map(decodeShortcut)
        .filter(s => s.length > 0)
        .join(" / ");
}

