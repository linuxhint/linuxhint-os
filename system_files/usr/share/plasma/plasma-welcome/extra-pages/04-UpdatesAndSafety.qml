/*
 *  SPDX-FileCopyrightText: 2026 LinuxHint
 *  SPDX-License-Identifier: GPL-2.0-or-later
 *
 *  Welcome page: how updates work here, in three short points, with a
 *  button that opens the Updates app.
 */

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts

import org.kde.kirigami as Kirigami

import org.kde.plasma.welcome as Welcome

Welcome.Page {
    id: root

    heading: "Updates and safety"
    description: "Your computer keeps itself up to date, and an update can never leave you stuck."

    readonly property var points: [
        {
            icon: "update-none",
            title: "Updates arrive quietly",
            text: "They download in the background and are used the next time you restart. Your computer never restarts by itself."
        },
        {
            icon: "security-high",
            title: "A bad update undoes itself",
            text: "If the computer cannot start properly after an update, it goes back to the version that worked. You do not have to do anything."
        },
        {
            icon: "edit-undo",
            title: "You can go back too",
            text: "Something not right after an update? Open Updates and choose \"Restore the previous version\". Your files are not touched."
        }
    ]

    ColumnLayout {
        anchors.fill: parent
        spacing: Kirigami.Units.largeSpacing

        Repeater {
            model: root.points

            RowLayout {
                id: point

                required property var modelData

                Layout.fillWidth: true
                spacing: Kirigami.Units.largeSpacing

                Kirigami.Icon {
                    Layout.alignment: Qt.AlignTop
                    source: point.modelData.icon
                    implicitWidth: Kirigami.Units.iconSizes.medium
                    implicitHeight: Kirigami.Units.iconSizes.medium
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    Kirigami.Heading {
                        Layout.fillWidth: true
                        level: 3
                        text: point.modelData.title
                        wrapMode: Text.WordWrap
                    }

                    QQC2.Label {
                        Layout.fillWidth: true
                        text: point.modelData.text
                        wrapMode: Text.WordWrap
                    }
                }
            }
        }

        Item {
            Layout.fillHeight: true
        }

        QQC2.Button {
            Layout.alignment: Qt.AlignHCenter
            text: "Open Updates"
            icon.name: "system-software-update"
            onClicked: Welcome.Utils.launchApp("org.linuxhint.updates")
        }

        Item {
            Layout.fillHeight: true
        }
    }
}
