/*
 *  Stand-in for the Page type of Plasma's Welcome app, for tests only.
 *
 *  The real type is compiled into the plasma-welcome program, so there is
 *  nothing on disk for qmllint to read. This copy has the same properties
 *  and the same header as src/public/qml/Page.qml in plasma-welcome 6.8.3.
 *  Keep it in step when Plasma is updated.
 */

import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts

import org.kde.kirigami as Kirigami

Kirigami.Page {
    id: page

    required property string heading
    required property string description

    // This property can overridden to conditionally hide the page
    property bool show: true

    property alias topContent: topContentLayout.children

    title: heading
    topPadding: 0 // Provided by required header

    header: Item {
        height: layout.implicitHeight + (page.padding * 2)

        ColumnLayout {
            id: layout
            width: parent.width - (page.padding * 2)
            anchors.centerIn: parent

            QQC2.Label {
                focusPolicy: Qt.StrongFocus
                Layout.fillWidth: true
                text: page.description
                wrapMode: Text.WordWrap
            }

            ColumnLayout {
                id: topContentLayout
                visible: children.length > 0
            }
        }
    }
}
