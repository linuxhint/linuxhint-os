/*
 *  SPDX-FileCopyrightText: 2026 LinuxHint
 *  SPDX-License-Identifier: GPL-2.0-or-later
 *
 *  Welcome page: tick what the computer is for and get the matching apps.
 *  The app lists live in /usr/share/linuxhint/apps/*.list and the work is
 *  done by /usr/libexec/linuxhint/apps-install-profile.
 */

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts

import org.kde.kirigami as Kirigami

import org.kde.plasma.welcome as Welcome

Welcome.Page {
    id: root

    heading: "What will you use this computer for?"
    description: "Tick what fits and the right apps are added for you. You can skip this: everything here is also in the App Store."

    readonly property string helper: "/usr/libexec/linuxhint/apps-install-profile"
    readonly property string infoHelper: "/usr/libexec/linuxhint/welcome-info"

    // Filled in by welcome-info. Until it answers, the page is careful:
    // no Gaming (it only exists for Intel and AMD computers).
    property string arch: ""
    property bool officeInstalled: false
    property var appNames: ({})

    property var chosen: ({})
    readonly property var chosenKeys: Object.keys(chosen).filter(key => chosen[key])

    property bool busy: false
    property int request: 0
    property string statusText: ""
    property bool statusIsProblem: false

    readonly property var profiles: [
        {
            key: "everyday",
            title: "Everyday",
            icon: "applications-internet",
            text: "For the web, videos and pictures. The web browser is already here."
        },
        {
            key: "office",
            title: "Office",
            icon: "applications-office",
            text: root.officeInstalled ? "LibreOffice is already installed." : ""
        },
        {
            key: "developer",
            title: "Developer",
            icon: "applications-development",
            text: "Sets up programming tools. A window opens to show the progress and may ask for your password."
        },
        {
            key: "gaming",
            title: "Gaming",
            icon: "applications-games",
            text: ""
        }
    ].filter(profile => profile.key !== "gaming" || root.arch === "x86_64")

    // "Adds VLC media player and KolourPaint."
    function addsText(key: string): string {
        const names = root.appNames[key] ?? [];
        if (names.length === 0) {
            return "";
        }
        if (names.length === 1) {
            return "Adds " + names[0] + ".";
        }
        return "Adds " + names.slice(0, -1).join(", ") + " and " + names[names.length - 1] + ".";
    }

    function toggle(key: string) {
        const next = Object.assign({}, root.chosen);
        next[key] = !next[key];
        root.chosen = next;
        if (!root.busy) {
            root.statusText = "";
            root.statusIsProblem = false;
        }
    }

    function setUp() {
        if (root.busy || root.chosenKeys.length === 0) {
            return;
        }
        root.busy = true;
        root.statusIsProblem = false;
        root.statusText = "Starting...";
        root.request += 1;
        const mine = root.request;
        watchdog.restart();

        Welcome.Utils.runCommand(root.helper + " --start " + root.chosenKeys.join(" "), (code, output) => {
            if (mine !== root.request) {
                return;
            }
            watchdog.stop();
            root.busy = false;
            if (code === 0) {
                root.chosen = ({});
                root.statusText = "Your apps are on their way. A small window shows the progress, and a message tells you when they are ready. You can carry on, or close Welcome.";
            } else if (code === 3) {
                root.statusText = "Apps are already being installed. Please wait until that has finished, then try again.";
            } else {
                root.statusIsProblem = true;
                root.statusText = "That could not be started. Please try again, or add the apps from the App Store.";
            }
        });
    }

    Component.onCompleted: {
        Welcome.Utils.runCommand(root.infoHelper, (code, output) => {
            if (code !== 0) {
                return;
            }
            try {
                const info = JSON.parse(output);
                root.arch = info.arch ?? "";
                root.officeInstalled = info.office_installed === true;
                root.appNames = info.profiles ?? ({});
            } catch (error) {
                console.warn("welcome-info gave an answer that could not be read:", error);
            }
        });
    }

    // Never leave "Starting..." on screen for ever.
    Timer {
        id: watchdog
        interval: 20000
        onTriggered: {
            root.request += 1;
            root.busy = false;
            root.statusIsProblem = true;
            root.statusText = "That did not start. Please try again, or add the apps from the App Store.";
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: Kirigami.Units.largeSpacing

        GridLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            columns: 2
            rowSpacing: Kirigami.Units.largeSpacing
            columnSpacing: Kirigami.Units.largeSpacing
            uniformCellWidths: true
            uniformCellHeights: true

            Repeater {
                model: root.profiles

                QQC2.AbstractButton {
                    id: card

                    required property var modelData
                    readonly property string key: modelData.key
                    readonly property bool ticked: root.chosen[key] === true
                    readonly property string details: [modelData.text, root.addsText(key)].filter(part => part.length > 0).join(" ")

                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.preferredWidth: Kirigami.Units.gridUnit * 14
                    Layout.minimumHeight: Kirigami.Units.gridUnit * 5

                    text: modelData.title
                    enabled: !root.busy
                    focusPolicy: Qt.StrongFocus
                    hoverEnabled: true
                    padding: Kirigami.Units.largeSpacing

                    Accessible.role: Accessible.CheckBox
                    Accessible.name: text + ". " + details
                    Accessible.checkable: true
                    Accessible.checked: ticked

                    onClicked: root.toggle(key)
                    Keys.onReturnPressed: clicked()
                    Keys.onEnterPressed: clicked()

                    background: Rectangle {
                        radius: Kirigami.Units.cornerRadius
                        color: card.ticked ? Qt.alpha(Kirigami.Theme.highlightColor, 0.15)
                             : card.hovered ? Qt.alpha(Kirigami.Theme.highlightColor, 0.07)
                             : Kirigami.Theme.backgroundColor
                        border.width: card.ticked || card.visualFocus ? 2 : 1
                        border.color: card.ticked || card.visualFocus
                            ? Kirigami.Theme.highlightColor
                            : Qt.alpha(Kirigami.Theme.textColor, 0.25)
                    }

                    contentItem: RowLayout {
                        spacing: Kirigami.Units.largeSpacing

                        Kirigami.Icon {
                            Layout.alignment: Qt.AlignTop
                            source: card.modelData.icon
                            implicitWidth: Kirigami.Units.iconSizes.medium
                            implicitHeight: Kirigami.Units.iconSizes.medium
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignTop
                            spacing: Kirigami.Units.smallSpacing

                            Kirigami.Heading {
                                Layout.fillWidth: true
                                level: 3
                                text: card.text
                                elide: Text.ElideRight
                            }

                            QQC2.Label {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                text: card.details
                                wrapMode: Text.WordWrap
                                verticalAlignment: Text.AlignTop
                                elide: Text.ElideRight
                                opacity: 0.8
                            }
                        }

                        // Looks like a tick box, but the whole card is the button.
                        QQC2.CheckBox {
                            Layout.alignment: Qt.AlignTop
                            checked: card.ticked
                            enabled: false
                            focusPolicy: Qt.NoFocus
                            opacity: 1
                            Accessible.ignored: true
                        }
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.minimumHeight: Kirigami.Units.gridUnit * 3
            spacing: Kirigami.Units.largeSpacing

            QQC2.Button {
                Layout.alignment: Qt.AlignTop
                text: "Set up"
                icon.name: "download-symbolic"
                enabled: !root.busy && root.chosenKeys.length > 0
                onClicked: root.setUp()
            }

            QQC2.BusyIndicator {
                Layout.alignment: Qt.AlignTop
                visible: root.busy
                running: root.busy
                implicitWidth: Kirigami.Units.iconSizes.smallMedium
                implicitHeight: Kirigami.Units.iconSizes.smallMedium
            }

            QQC2.Label {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignTop
                text: root.statusText.length > 0
                    ? root.statusText
                    : "Apps download in the background. On a slow connection this can take a while."
                color: root.statusIsProblem ? Kirigami.Theme.negativeTextColor : Kirigami.Theme.textColor
                opacity: root.statusText.length > 0 ? 1 : 0.8
                wrapMode: Text.WordWrap
            }
        }
    }
}
