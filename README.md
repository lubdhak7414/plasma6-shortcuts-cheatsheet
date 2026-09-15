# Shortcuts Cheat Sheet

Plasma 6 applet that lists your current global keyboard shortcuts, read live from KGlobalAccel.
See `SPEC.md` for the design/scope.

## Status

Verified working against a live Plasma 6 session via `plasmoidviewer`: installs, fetches all
global shortcuts through `busctl`/KGlobalAccel, and renders readable key-combo text. Milestones 1
and 2 are done. Search/filter (milestone 3) is wired; component-dropdown filter and the
customized-vs-default badge (milestones 3b/4) are still open — see SPEC.md.

Live verification turned up several real bugs beyond what the original scaffold anticipated (not
just the busctl JSON-shape risk called out below):
- `busctl --json=short` wraps every return value in an extra one-element array — needed an
  unwrap in `parseJsonData()`.
- `allActionsForComponent`'s real D-Bus signature takes `as` (array of strings), not a plain `s`.
- `keycodes.js`'s modifier bitmasks were wrong (Meta/Alt swapped, Shift mask collided with the
  special-key range) — fixed against real captured shortcuts (Alt+F4, Meta+W, bare Meta press).
- Three QML import/API mismatches against the installed Plasma 6 SDK: the module is
  `org.kde.plasma.plasma5support` (not `org.kde.plasma5support`), `org.kde.plasma.plasmoid` (not
  `org.kde.plasmoid`), and `PlasmaExtras.ScrollArea` no longer exists — replaced with
  `QtQuick.Controls`'s `ScrollView`.
- `toolTipMainText`/`toolTipSubText`/`expanded` are `PlasmoidItem`'s own properties, not part of
  the `Plasmoid` attached object (only `icon` lives there).
- `applyFilter()` referenced `searchField.text` directly, but `searchField` lives inside
  `fullRepresentation`'s own Component scope and isn't visible from root - crashed with
  `ReferenceError` before ever rendering. Fixed via a `searchQuery` property mirrored from the
  field.
- `refresh()` was only triggered by `onExpandedChanged`, which never fires if the item starts out
  already expanded (true in `plasmoidviewer` and possibly some panel contexts) - added a
  `Component.onCompleted` fetch too.

## Layout

```
metadata.json                  - plugin id, name, description
contents/ui/main.qml           - applet UI + the D-Bus fetch/parse logic
contents/ui/keycodes.js        - Qt key-int -> "Ctrl+Shift+S" style decoding
contents/ui/ConfigGeneral.qml  - settings page (hide-unbound toggle)
contents/config/main.xml       - KConfigXT schema backing the settings page
contents/config/config.qml     - registers the settings page
```

## If you're on a different distro/Plasma build

The D-Bus shapes and QML module names above were confirmed on this machine (systemd + Plasma 6.7).
If `busctl` isn't available on your distro, swap the commands in `mkCmd()` for `qdbus6` (or
`qdbus-qt6`) and write a small text parser for its nested-list output instead of `JSON.parse`. If
QML import errors resurface, check the actual module name on disk first:

```sh
find /usr/lib*/qt6/qml/org/kde/plasma -maxdepth 2 -name qmldir | xargs grep '^module'
```

## Install / test loop

```sh
# One-time install into ~/.local/share/plasma/plasmoids/
kpackagetool6 -t Plasma/Applet -i .

# Fast iteration without restarting plasmashell:
plasmoidviewer -a org.kde.plasma.shortcutscheatsheet

# After edits, if installed (not using plasmoidviewer):
kpackagetool6 -t Plasma/Applet -u .

# Full reload if you need the real panel/desktop context:
plasmashell --replace &
```

Add it to a panel via the usual "Add Widgets" dialog once installed — it'll show up as "Shortcuts
Cheat Sheet".

## Next steps (see SPEC.md milestones)

1. Add the component-name dropdown filter (search-by-text is already wired).
2. "Customized vs default" badge using `defaultShortcutKeys()`.
3. Package for store.kde.org once milestones 1-4 are solid.
