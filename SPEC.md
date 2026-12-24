# Shortcuts Cheat Sheet — Plasma 6 Applet Spec

## Problem

KDE Bugzilla [#390067](https://bugs.kde.org/show_bug.cgi?id=390067) (filed 2018, still CONFIRMED/wishlist,
no implementation) asks for an applet that shows the user's current keyboard shortcuts. Nothing on
store.kde.org fills this. Users who remap shortcuts forget their own bindings and have no quick
reference without opening System Settings → Shortcuts.

## Goal

A panel/popup applet that lists **live** global keyboard shortcuts — read from the running system,
not hardcoded — so it never goes stale when the user rebinds something.

## Scope (MVP)

- List all global shortcuts registered with KGlobalAccel, grouped by owning component
  (kwin, plasmashell, systemsettings, etc.), showing: action name, current key sequence.
- Search/filter box (filter by action name or component).
- Toggle: hide actions with no shortcut assigned (most components register many unbound actions).
- Manual refresh action (shortcuts can change while the applet is open if the user edits them
  in System Settings in another window).

## Explicit non-goals (v1)

- **Per-application (non-global) shortcuts.** These live in each app's own KXmlGui `.rc`/config
  files, not in KGlobalAccel — there's no live D-Bus introspection for them. Aggregating them
  generically would mean parsing arbitrary per-app XML on disk, which is fragile and only covers
  KXmlGui apps (misses GTK/Electron apps entirely). Tracked as a possible v2 stretch, not MVP.
- **Editing shortcuts from the applet.** Read-only. Deep-link to System Settings' Shortcuts KCM
  instead of reimplementing shortcut editing.

## Data source

`org.kde.kglobalaccel` D-Bus interface (already used internally by `kglobalaccel5/6 --list` and the
System Settings Shortcuts KCM — this is the same backend they use, not a reverse-engineered path):

- `org.kde.KGlobalAccel.allComponents()` → list of component D-Bus object paths.
- Per component object (`org.kde.kglobalaccel.Component`): `allActions()` → list of action unique
  IDs; `friendlyName()` for the component's display name.
- Per action: `org.kde.kglobalaccel.allActionsForComponent(componentUnique)` returns actions as
  4-element string lists `[componentUnique, actionUnique, componentFriendly, actionFriendly]`.
- `org.kde.KGlobalAccel.shortcutKeys(actionId)` → list of ints (Qt key + modifier bitmask) for the
  currently assigned shortcut. `defaultShortcutKeys(actionId)` gives the default binding for
  comparison ("customized" badge is a nice v1.1 touch).

No compiled backend is required — this is called via a QML `P5Support.DataSource` (`engine:
"executable"`) shelling out to `qdbus6`, the same trick used by existing command-runner plasmoids
(e.g. Zren's plasma-applet-commandoutput). This avoids depending on any private/unstable QML D-Bus
import.

Key-code decoding (Qt key int → human string like "Meta+Shift+S") is a bitmask decode against
`Qt::KeyboardModifier` + `Qt::Key`, done in plain JS — see `contents/ui/keycodes.js`. No external
library needed; only the display path, no editing.

## UI

- Compact representation: default icon-only popup button (`Plasmoid.icon`), no custom compact
  representation needed.
- Full representation: search field → component filter dropdown → scrollable list, delegate shows
  action name + component + shortcut badge(s).

## Milestones

1. **List components + action names** (no shortcuts yet) — validates the D-Bus/qdbus plumbing.
   *Done, verified against a live session via plasmoidviewer.*
2. **Decode shortcut key ints → readable strings**, wire into the list. *Done — modifiers and
   common/multimedia keys covered, falls back to raw hex for anything unmapped (verified against
   real bindings: Alt+F4, Meta+W, bare Meta, VolumeUp/Down, etc).*
3. Search/filter (done) + "hide unbound" toggle (done). Component-name dropdown filter (done).
4. Polish: per-component icons (open), "customized vs default" badge (done), empty-state messaging.
5. Package + submit to store.kde.org.

## Testing

- `plasmoidviewer -a org.kde.plasma.shortcutscheatsheet` for live iteration without restarting
  plasmashell.
- Sanity-check against `qdbus6 org.kde.kglobalaccel /kglobalaccel org.kde.KGlobalAccel.allComponents`
  run manually in a terminal to confirm expected output shape on the dev machine's actual Plasma
  version before debugging QML parsing.

## Risks

- The applet shells out to `busctl --json=short` (systemd) rather than `qdbus`, specifically to
  get clean JSON instead of hand-parsing qdbus's nested string-list text output. `busctl` is
  present on effectively all modern systemd-based distros, but if you're on a non-systemd system
  you'll need to swap it for `qdbus6`/`qdbus-qt6` plus a real parser for the nested-list format.
- Verified live (Plasma 6.7, systemd): the D-Bus method names/shapes matched the XML, but
  `busctl --json=short` wraps every return value in an extra one-element array (needed unwrapping
  in `parseJsonData()`), and `allActionsForComponent` actually takes `as` (array of strings), not
  a plain `s`. See README.md "Status" for the full list of bugs this surfaced, including three
  wrong QML module/property names against the installed Plasma 6 SDK.
