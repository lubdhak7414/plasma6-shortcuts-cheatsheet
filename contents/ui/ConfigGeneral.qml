import QtQuick
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents3

Kirigami.FormLayout {
    id: page

    property alias cfg_hideUnbound: hideUnboundCheck.checked

    PlasmaComponents3.CheckBox {
        id: hideUnboundCheck
        Kirigami.FormData.label: i18n("Filtering:")
        text: i18n("Hide actions with no shortcut assigned")
    }
}
