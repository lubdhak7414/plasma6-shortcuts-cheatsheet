# Shortcuts Cheat Sheet

A KDE Plasma 6 widget that shows every global keyboard shortcut currently set on your system — read live from KGlobalAccel, so it's never out of date and never needs you to maintain a separate list by hand. Search by name, filter by app, and see exactly which key combo does what.

![Shortcuts Cheat Sheet widget](docs/screenshot.png)

## Why

Plasma's own shortcut settings live several menus deep and only show one app at a time. This puts the whole system in one searchable panel you can drop on a panel or the desktop.

## Status

Core functionality works end-to-end on a live Plasma 6 session: install it, and it fetches every global shortcut over D-Bus and renders it as readable text (`Ctrl+Shift+S` rather than a raw keycode). Search-by-text works; a component dropdown filter and a "customized vs. default" badge are the next two things planned (see `SPEC.md`).

Getting it working against the real D-Bus API surfaced several bugs that wouldn't have shown up against documentation alone — the kind of thing you only find by actually running it:

- `busctl --json=short` wraps every return value in an extra array layer that isn't obvious from the docs — needed an unwrap step before parsing.
- The real D-Bus method signature for listing an app's shortcuts takes an array of strings, not the plain string most examples assume.
- The modifier-key bitmasks were wrong out of the gate — Meta and Alt were swapped, and the Shift mask collided with the special-key range. Fixed by testing against real captured shortcuts (Alt+F4, Meta+W, a bare Meta press).
- Three QML module names had changed since the examples I started from were written — Plasma 6's SDK renamed a couple of imports and dropped a component I was relying on.
- A search-box reference crashed the applet before it ever rendered, because the field lived in a different QML scope than the code trying to read it.
- Shortcuts wouldn't refresh if the widget started out already expanded (the default in the preview tool) — the refresh was only wired to an "expanded" change event that never fired in that case.

## Layout

```
metadata.json                  - plugin id, name, description
contents/ui/main.qml           - applet UI + the D-Bus fetch/parse logic
contents/ui/keycodes.js        - Qt key-int -> "Ctrl+Shift+S" style decoding
contents/ui/ConfigGeneral.qml  - settings page (hide-unbound toggle)
contents/config/main.xml       - KConfigXT schema backing the settings page
contents/config/config.qml     - registers the settings page
```

## Install

```sh
# One-time install into ~/.local/share/plasma/plasmoids/
kpackagetool6 -t Plasma/Applet -i .
```

Then add it to a panel or desktop via the usual "Add Widgets" dialog — it shows up as "Shortcuts Cheat Sheet".

For fast iteration while developing, `plasmoidviewer -a org.kde.plasma.shortcutscheatsheet` opens it in a standalone preview window without needing to restart `plasmashell`.

## If you're on a different distro or Plasma build

The D-Bus commands and QML module names here were confirmed on systemd + Plasma 6.7. If `busctl` isn't available on your system, swap the commands in `mkCmd()` for `qdbus6` (or `qdbus-qt6`) and write a small parser for its output format instead of `JSON.parse`. If you hit QML import errors, check the actual module name on disk first:

```sh
find /usr/lib*/qt6/qml/org/kde/plasma -maxdepth 2 -name qmldir | xargs grep '^module'
```

## Roadmap

1. Component-name dropdown filter (search-by-text is already in).
2. A badge showing whether a shortcut has been customized from its default.
3. Package for store.kde.org once the above are solid.

See `SPEC.md` for the full design notes.
