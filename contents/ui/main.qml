import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.plasma.plasmoid
import org.kde.plasma.components as PlasmaComponents3
import org.kde.plasma.extras as PlasmaExtras
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasma5support as P5Support
import "keycodes.js" as KeyCodes

PlasmoidItem {
    id: root

    Plasmoid.icon: "preferences-desktop-keyboard-shortcuts"
    // toolTipMainText/toolTipSubText are PlasmoidItem's own properties (types.h), not part of
    // the Plasmoid attached object - only icon lives there.
    toolTipMainText: i18n("Shortcuts Cheat Sheet")
    toolTipSubText: busy ? i18n("Refreshing…") : i18np("%1 global shortcut", "%1 global shortcuts", allShortcuts.length)

    property bool busy: false
    property string errorMessage: ""
    property var allShortcuts: []       // [{component, action, shortcut, defaultShortcut, isCustomized}]
    property var accumulatedShortcuts: []
    property var filteredShortcuts: []
    // Mirrors the search field's text. fullRepresentation is a separate Component scope, so
    // applyFilter() (defined on root) can't reach an id declared inside it directly.
    property string searchQuery: ""
    property var pendingComponents: []
    property int failedComponents: 0
    property var availableComponents: [i18n("All Components")]
    property string selectedComponent: i18n("All Components")

    // "expanded" is PlasmoidItem's own property, not part of the Plasmoid attached object.
    onExpandedChanged: {
        if (root.expanded && !root.busy) {
            refresh();
        }
    }

    // onExpandedChanged only fires on a transition, so if the item starts out already expanded
    // (e.g. planar/standalone hosts like plasmoidviewer) it never fires - do an initial fetch too.
    Component.onCompleted: refresh()

    // --- Data fetching: org.kde.kglobalaccel via busctl (--json=short gives us clean JSON to
    // parse, avoiding a hand-rolled parser for qdbus's nested-list text output). See SPEC.md for
    // the D-Bus method reference and README.md for how to sanity-check these calls by hand. ---

    P5Support.DataSource {
        id: exec
        engine: "executable"
        connectedSources: []
        onNewData: (sourceName, data) => {
            disconnectSource(sourceName);
            const exitCode = data ? data["exit code"] : -1;
            const stderr = ((data && data["stderr"]) || "").toString().trim();
            const raw = ((data && data["stdout"]) || "").toString().trim();

            if (exitCode !== 0) {
                console.warn("shortcutscheatsheet: command failed (exit " + exitCode + "):", stderr || sourceName);
                if (sourceName.indexOf("allShortcutInfos") !== -1) {
                    // Skip failed component and continue
                    failedComponents++;
                    fetchNextComponentShortcuts();
                } else if (busy) {
                    errorMessage = stderr
                        ? i18n("Error: %1", stderr.split("\n")[0])
                        : i18n("Could not fetch shortcuts — is busctl installed?");
                    busy = false;
                }
                return;
            }

            if (sourceName.indexOf("allComponents") !== -1) {
                const paths = parseJsonData(raw);
                if (Array.isArray(paths)) {
                    pendingComponents = paths.filter(Boolean);
                    fetchNextComponentShortcuts();
                } else {
                    errorMessage = i18n("Failed to parse component list from system D-Bus.");
                    busy = false;
                }
            } else if (sourceName.indexOf("allShortcutInfos") !== -1) {
                const infos = parseJsonData(raw);
                if (Array.isArray(infos)) {
                    const mapped = infos.map(info => {
                        const activeKeys = (info && info[6]) || [];
                        const defaultKeys = (info && info[7]) || [];
                        return {
                            component: (info && (info[3] || info[2])) || "",
                            action: (info && (info[1] || info[0])) || "",
                            shortcut: KeyCodes.decodeFlatShortcutList(activeKeys, i18n),
                            defaultShortcut: KeyCodes.decodeFlatShortcutList(defaultKeys, i18n),
                            isCustomized: isCustomized(activeKeys, defaultKeys)
                        };
                    });
                    accumulatedShortcuts = accumulatedShortcuts.concat(mapped);
                } else {
                    console.warn("shortcutscheatsheet: expected array of shortcut infos, got:", typeof infos);
                    failedComponents++;
                }
                fetchNextComponentShortcuts();
            }
        }
    }

    function mkCmd(method, argsStr) {
        // NOTE: assumes `busctl` is available (systemd). If it isn't on your distro, swap this
        // for `qdbus6`/`qdbus-qt6` and add a text parser for its nested-list output instead —
        // see SPEC.md "Risks".
        return "busctl --user call org.kde.kglobalaccel /kglobalaccel org.kde.KGlobalAccel "
             + method + (argsStr ? " " + argsStr : "") + " --json=short";
    }

    function parseJsonData(raw) {
        if (!raw) return null;
        try {
            // busctl --json=short always wraps return values in a "data" array, one element per
            // D-Bus out-arg. Every method we call here has exactly one out-arg, so unwrap it.
            const parsed = JSON.parse(raw);
            if (parsed && Array.isArray(parsed.data) && parsed.data.length > 0) {
                return parsed.data[0];
            }
            return null;
        } catch (e) {
            console.warn("shortcutscheatsheet: could not parse busctl output:", raw, e);
            return null;
        }
    }

    function quoteArg(s) {
        // Wraps argument in single quotes, escaping any single quotes inside it.
        // This is shell-independent and prevents any shell interpretation or command injection.
        return "'" + String(s).replace(/'/g, "'\\''") + "'";
    }

    function refresh() {
        if (busy) return;
        busy = true;
        allShortcuts = [];
        accumulatedShortcuts = [];
        errorMessage = "";
        pendingComponents = [];
        failedComponents = 0;
        exec.connectSource(mkCmd("allComponents", ""));
    }

    function fetchNextComponentShortcuts() {
        if (pendingComponents && pendingComponents.length > 0) {
            const path = pendingComponents.shift();
            const cmd = "busctl --user call org.kde.kglobalaccel " + quoteArg(path) + " org.kde.kglobalaccel.Component allShortcutInfos --json=short";
            exec.connectSource(cmd);
        } else {
            allShortcuts = accumulatedShortcuts;
            if (failedComponents > 0 && allShortcuts.length === 0) {
                errorMessage = i18n("Could not read any shortcuts from KGlobalAccel.");
            }
            updateUniqueComponents();
            busy = false;
            applyFilter();
        }
    }

    function isCustomized(active, defaultKeys) {
        const act = (Array.isArray(active) ? active : []).filter(v => v !== 0);
        const def = (Array.isArray(defaultKeys) ? defaultKeys : []).filter(v => v !== 0);
        if (act.length !== def.length) return true;
        for (let i = 0; i < act.length; i++) {
            if (act[i] !== def[i]) return true;
        }
        return false;
    }

    function updateUniqueComponents() {
        const comps = {};
        for (let i = 0; i < allShortcuts.length; i++) {
            const c = allShortcuts[i].component;
            if (c) {
                comps[c] = true;
            }
        }
        const sorted = Object.keys(comps).sort();
        if (sorted.indexOf(selectedComponent) === -1) {
            selectedComponent = i18n("All Components");
        }
        sorted.unshift(i18n("All Components"));
        availableComponents = sorted;
    }

    // --- Filtering ---

    function applyFilter() {
        const query = root.searchQuery.toLowerCase();
        const hideUnbound = Plasmoid.configuration.hideUnbound;
        const compFilter = root.selectedComponent;
        const allCompsLabel = i18n("All Components");

        filteredShortcuts = allShortcuts.filter(s => {
            if (hideUnbound && !s.shortcut) return false;
            if (compFilter && compFilter !== allCompsLabel && s.component !== compFilter) return false;
            if (!query) return true;
            return s.action.toLowerCase().indexOf(query) !== -1
                || s.component.toLowerCase().indexOf(query) !== -1
                || (s.shortcut && s.shortcut.toLowerCase().indexOf(query) !== -1);
        });
    }

    onAllShortcutsChanged: applyFilter()

    Connections {
        target: Plasmoid.configuration
        function onHideUnboundChanged() { root.applyFilter(); }
    }

    fullRepresentation: Item {
        Layout.preferredWidth: Kirigami.Units.gridUnit * 26
        Layout.preferredHeight: Kirigami.Units.gridUnit * 32

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: Kirigami.Units.smallSpacing
            spacing: Kirigami.Units.smallSpacing

            RowLayout {
                id: controlsRow
                Layout.fillWidth: true

                PlasmaComponents3.TextField {
                    id: searchField
                    Layout.fillWidth: true
                    placeholderText: i18n("Search shortcuts…")
                    onTextChanged: {
                        root.searchQuery = text;
                        root.applyFilter();
                    }
                }

                PlasmaComponents3.BusyIndicator {
                    running: root.busy
                    visible: root.busy
                    implicitWidth: Kirigami.Units.iconSizes.small
                    implicitHeight: Kirigami.Units.iconSizes.small
                }

                PlasmaComponents3.ToolButton {
                    icon.name: "view-refresh"
                    text: i18n("Refresh")
                    display: QQC2.AbstractButton.IconOnly
                    enabled: !root.busy
                    onClicked: root.refresh()
                }
            }

            RowLayout {
                id: filterRow
                Layout.fillWidth: true
                visible: !root.busy && root.allShortcuts.length > 0 && !root.errorMessage
                spacing: Kirigami.Units.smallSpacing

                PlasmaComponents3.Label {
                    text: i18n("Component:")
                }

                PlasmaComponents3.ComboBox {
                    id: componentComboBox
                    Layout.fillWidth: true
                    model: root.availableComponents
                    currentIndex: root.availableComponents.indexOf(root.selectedComponent)
                    // A new model resets currentIndex to 0 after the binding above has already
                    // run, so re-establish it or the box can disagree with the active filter.
                    onModelChanged: currentIndex = Qt.binding(() => root.availableComponents.indexOf(root.selectedComponent))
                    onActivated: {
                        root.selectedComponent = currentText;
                        root.applyFilter();
                    }
                }
            }

            PlasmaComponents3.Label {
                Layout.fillWidth: true
                visible: !root.busy && root.failedComponents > 0 && !root.errorMessage
                text: i18np("%1 component could not be read, so this list is incomplete.",
                            "%1 components could not be read, so this list is incomplete.",
                            root.failedComponents)
                color: Kirigami.Theme.neutralTextColor
                font: Kirigami.Theme.smallFont
                wrapMode: Text.WordWrap
            }

            PlasmaExtras.PlaceholderMessage {
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: !root.busy && (root.filteredShortcuts.length === 0 || root.errorMessage)
                iconName: root.errorMessage
                    ? "dialog-error"
                    : "preferences-desktop-keyboard-shortcuts"
                text: root.errorMessage
                    ? root.errorMessage
                    : (root.allShortcuts.length === 0
                        ? i18n("No shortcuts loaded yet")
                        : i18n("No shortcuts match your search"))
            }

            QQC2.ScrollView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: !root.busy && root.filteredShortcuts.length > 0 && !root.errorMessage

                ListView {
                    id: shortcutView
                    model: root.filteredShortcuts
                    clip: true
                    spacing: Kirigami.Units.smallSpacing

                    delegate: RowLayout {
                        width: shortcutView.width

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: Kirigami.Units.smallSpacing

                                PlasmaComponents3.Label {
                                    text: modelData.action
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }

                                Rectangle {
                                    visible: modelData.isCustomized
                                    // Alpha on the colour only: item opacity would also fade the label.
                                    color: Qt.alpha(Kirigami.Theme.textColor, 0.15)
                                    radius: Kirigami.Units.smallSpacing / 2
                                    implicitWidth: customLabel.implicitWidth + Kirigami.Units.smallSpacing * 2
                                    implicitHeight: customLabel.implicitHeight + Kirigami.Units.smallSpacing
                                    Layout.alignment: Qt.AlignVCenter

                                    PlasmaComponents3.Label {
                                        id: customLabel
                                        anchors.centerIn: parent
                                        text: i18n("Custom")
                                        font.pointSize: Kirigami.Theme.smallFont.pointSize
                                        font.bold: true
                                    }
                                }
                            }

                            PlasmaComponents3.Label {
                                text: modelData.component
                                opacity: 0.6
                                font: Kirigami.Theme.smallFont
                            }
                        }

                        PlasmaComponents3.Label {
                            text: modelData.shortcut || "—"
                            font.family: "monospace"
                            horizontalAlignment: Text.AlignRight
                        }
                    }
                }
            }
        }
    }
}
