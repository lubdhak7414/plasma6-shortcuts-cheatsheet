import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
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
    property var allShortcuts: []       // [{component, action, shortcut}]
    property var filteredShortcuts: []
    // Mirrors the search field's text. fullRepresentation is a separate Component scope, so
    // applyFilter() (defined on root) can't reach an id declared inside it directly.
    property string searchQuery: ""
    property var pendingComponents: []
    property var pendingActionTuples: []
    property var pendingShortcutQueue: []

    // "expanded" is PlasmoidItem's own property, not part of the Plasmoid attached object.
    onExpandedChanged: {
        if (expanded && !busy) {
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
                if (busy) {
                    errorMessage = stderr
                        ? i18n("Error: %1", stderr.split("\n")[0])
                        : i18n("Could not fetch shortcuts — is busctl installed?");
                    busy = false;
                }
                return;
            }

            if (sourceName.indexOf("allMainComponents") !== -1) {
                // Each entry is [componentUnique, componentFriendly, "", ""]; we only need the
                // unique id to fetch that component's actions.
                const tuples = parseJsonData(raw) || [];
                pendingComponents = tuples.map(t => t[0]).filter(Boolean);
                fetchNextComponentActions();
            } else if (sourceName.indexOf("allActionsForComponent") !== -1) {
                const tuples = parseJsonData(raw) || [];
                pendingActionTuples = pendingActionTuples.concat(tuples);
                fetchNextComponentActions();
            } else if (sourceName.indexOf("shortcutKeys") !== -1) {
                const sequences = parseJsonData(raw) || [];
                const tuple = pendingShortcutQueue.shift();
                if (tuple) {
                    allShortcuts = allShortcuts.concat([{
                        component: tuple[2] || tuple[0] || "",
                        action: tuple[3] || tuple[1] || "",
                        shortcut: KeyCodes.decodeShortcutList(sequences)
                    }]);
                }
                fetchNextShortcut();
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
            return JSON.parse(raw).data[0];
        } catch (e) {
            console.warn("shortcutscheatsheet: could not parse busctl output:", raw, e);
            return null;
        }
    }

    function quoteArg(s) {
        // Builds a double-quoted shell argument for the "executable" DataSource, which runs the
        // command through a shell. Escape everything double-quotes still let the shell interpret
        // ($ expansion, backticks, nested quotes, backslash) so a component/action name containing
        // shell metacharacters can't break out of the argument.
        return "\"" + String(s).replace(/[\\"$`]/g, "\\$&") + "\"";
    }

    function refresh() {
        busy = true;
        allShortcuts = [];
        errorMessage = "";
        pendingComponents = [];
        pendingActionTuples = [];
        pendingShortcutQueue = [];
        exec.connectSource(mkCmd("allMainComponents", ""));
    }

    function fetchNextComponentActions() {
        if (pendingComponents.length > 0) {
            const comp = pendingComponents.shift();
            // allActionsForComponent's D-Bus signature takes "as" (array of strings), not "s" -
            // it wants the componentUnique wrapped in a 1-element array.
            exec.connectSource(mkCmd("allActionsForComponent", "as 1 " + quoteArg(comp)));
        } else {
            pendingShortcutQueue = pendingActionTuples.slice();
            fetchNextShortcut();
        }
    }

    function fetchNextShortcut() {
        if (pendingShortcutQueue.length === 0) {
            busy = false;
            applyFilter();
            return;
        }
        const tuple = pendingShortcutQueue[0]; // peek — shifted in onNewData once the reply lands
        const argStr = "as 4 " + tuple.map(quoteArg).join(" ");
        exec.connectSource(mkCmd("shortcutKeys", argStr));
    }

    // --- Filtering ---

    function applyFilter() {
        const query = root.searchQuery.toLowerCase();
        const hideUnbound = Plasmoid.configuration.hideUnbound;
        filteredShortcuts = allShortcuts.filter(s => {
            if (hideUnbound && !s.shortcut) return false;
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
                    onClicked: root.refresh()
                }
            }

            PlasmaExtras.PlaceholderMessage {
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: !root.busy && (root.filteredShortcuts.length === 0 || root.errorMessage)
                icon.name: root.errorMessage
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

                            PlasmaComponents3.Label {
                                text: modelData.action
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                            PlasmaComponents3.Label {
                                text: modelData.component
                                opacity: 0.6
                                font: Kirigami.Theme.smallFont
                            }
                        }

                        PlasmaComponents3.Label {
                            text: modelData.shortcut || "—"
                            font.family: fixedFont.family
                            horizontalAlignment: Text.AlignRight
                        }
                    }
                }
            }
        }
    }

    // Resolved monospace/fixed-pitch font — avoids hardcoding a family name that may not
    // exist on every system. Qt resolves "fixedFont" from the platform's defaults.
    FontLoader {
        id: fixedFont
        name: "monospace"
    }
}
