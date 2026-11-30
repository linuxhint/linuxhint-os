/*
 *  SPDX-FileCopyrightText: 2026 LinuxHint
 *  SPDX-License-Identifier: GPL-2.0-or-later
 *
 *  Welcome page: pick the Windows-style or the Mac-style layout, and light
 *  or dark colours. The work is done by /usr/libexec/linuxhint/welcome-layout.
 */

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts

import org.kde.kirigami as Kirigami

import org.kde.plasma.welcome as Welcome

Welcome.Page {
    id: root

    heading: "Choose your layout"
    description: "Pick the arrangement that feels most familiar. One click changes it, and you can come back and change it again at any time."

    readonly property string helper: "/usr/libexec/linuxhint/welcome-layout"
    readonly property string infoHelper: "/usr/libexec/linuxhint/welcome-info"

    // What is in use now. Windows-style and light are what the system
    // starts with; the real values are read when the page opens. Both are
    // "other" when a theme from somewhere else is in use, and then nothing
    // is marked.
    property string currentLayout: "windows"
    property string currentColours: "light"

    property bool busy: false
    property int request: 0
    property string statusText: ""
    property bool statusIsProblem: false

    function layoutName(key: string): string {
        return key === "mac" ? "Mac-style" : "Windows-style";
    }

    function change(kind: string, value: string) {
        if (root.busy) {
            return;
        }
        root.busy = true;
        root.statusIsProblem = false;
        root.statusText = kind === "layout" ? "Changing the layout..." : "Changing the colours...";
        root.request += 1;
        const mine = root.request;
        watchdog.restart();

        Welcome.Utils.runCommand(root.helper + " " + kind + " " + value, (code, output) => {
            if (mine !== root.request) {
                // The answer came after we stopped waiting. Show the truth.
                root.readCurrent();
                return;
            }
            watchdog.stop();
            root.busy = false;
            if (code === 0) {
                if (kind === "layout") {
                    root.currentLayout = value;
                    if (root.currentColours === "other") {
                        root.currentColours = "light";
                    }
                    root.statusText = "The " + root.layoutName(value) + " layout is now in use.";
                } else {
                    root.currentColours = value;
                    if (root.currentLayout === "other") {
                        root.currentLayout = "windows";
                    }
                    root.statusText = value === "dark" ? "Dark colours are now in use." : "Light colours are now in use.";
                }
            } else {
                root.statusIsProblem = true;
                root.statusText = "That could not be changed, so everything is as it was. You can try again now or later.";
            }
        });
    }

    function readCurrent() {
        Welcome.Utils.runCommand(root.infoHelper, (code, output) => {
            if (code !== 0) {
                return;
            }
            try {
                const info = JSON.parse(output);
                root.currentLayout = info.layout;
                root.currentColours = info.colours;
            } catch (error) {
                console.warn("welcome-info gave an answer that could not be read:", error);
            }
        });
    }

    Component.onCompleted: readCurrent()

    // Never leave "Changing..." on screen for ever.
    Timer {
        id: watchdog
        interval: 90000
        onTriggered: {
            root.request += 1;
            root.busy = false;
            root.statusIsProblem = true;
            root.statusText = "This is taking longer than it should. Look at your screen: if the layout has not changed, please try again.";
        }
    }

    // A big button with a drawing of the layout on it.
    component LayoutChoice: QQC2.AbstractButton {
        id: choice

        required property string key
        required property string summary
        readonly property bool current: root.currentLayout === key

        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.preferredWidth: Kirigami.Units.gridUnit * 14
        Layout.minimumHeight: Kirigami.Units.gridUnit * 10

        text: root.layoutName(key)
        enabled: !root.busy
        focusPolicy: Qt.StrongFocus
        hoverEnabled: true
        padding: Kirigami.Units.largeSpacing

        Accessible.role: Accessible.RadioButton
        Accessible.name: text + " layout. " + summary + (current ? " In use now." : "")
        Accessible.checked: current

        onClicked: root.change("layout", key)
        Keys.onReturnPressed: clicked()
        Keys.onEnterPressed: clicked()

        background: Rectangle {
            radius: Kirigami.Units.cornerRadius
            color: choice.down ? Qt.alpha(Kirigami.Theme.highlightColor, 0.2)
                 : choice.hovered ? Qt.alpha(Kirigami.Theme.highlightColor, 0.1)
                 : Kirigami.Theme.backgroundColor
            border.width: choice.current || choice.visualFocus ? 2 : 1
            border.color: choice.current || choice.visualFocus
                ? Kirigami.Theme.highlightColor
                : Qt.alpha(Kirigami.Theme.textColor, 0.25)
        }

        contentItem: ColumnLayout {
            spacing: Kirigami.Units.smallSpacing

            // The drawing: a small screen with the bars in the right places.
            Rectangle {
                id: screen

                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumHeight: Kirigami.Units.gridUnit * 5

                readonly property bool mac: choice.key === "mac"
                readonly property real bar: Math.max(6, Math.round(height * 0.1))
                readonly property bool dark: root.currentColours === "dark"
                readonly property color barColor: dark ? "#2c2836" : "#f6f4f2"
                readonly property color markColor: dark ? "#6f6b78" : "#b9b4c0"

                radius: 4
                clip: true
                // Shown until the wallpaper has loaded, or if it is missing.
                color: dark ? "#34124f" : "#ffd3b0"
                border.width: 1
                border.color: Qt.alpha(Kirigami.Theme.textColor, 0.3)

                // The real wallpaper of the chosen colours.
                Image {
                    anchors.fill: parent
                    anchors.margins: 1
                    source: "file:///usr/share/wallpapers/" + (screen.dark ? "LinuxHintDark" : "LinuxHint") + "/contents/images/1920x1080.jpg"
                    sourceSize.width: 640
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                }

                // An open window, to make it read as a desktop.
                Rectangle {
                    x: parent.width * 0.22
                    y: parent.height * 0.24
                    width: parent.width * 0.5
                    height: parent.height * 0.42
                    radius: 3
                    color: screen.dark ? "#1e1b26" : "#ffffff"

                    Rectangle {
                        width: parent.width
                        height: Math.max(4, parent.height * 0.16)
                        radius: 3
                        color: screen.barColor
                    }
                }

                // Windows-style: one floating bar along the bottom, start
                // menu and apps in the middle, clock on the right.
                Rectangle {
                    visible: !screen.mac
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.margins: 4
                    height: screen.bar * 1.4
                    radius: height / 3
                    color: Qt.alpha(screen.barColor, 0.92)

                    Row {
                        anchors.centerIn: parent
                        spacing: 4

                        // Start menu button, then a few apps.
                        Rectangle {
                            width: screen.bar
                            height: screen.bar
                            radius: 2
                            color: Kirigami.Theme.highlightColor
                        }
                        Repeater {
                            model: 4
                            Rectangle {
                                width: screen.bar
                                height: screen.bar
                                radius: 2
                                color: screen.markColor
                            }
                        }
                    }

                    // Clock.
                    Rectangle {
                        anchors.right: parent.right
                        anchors.rightMargin: 6
                        anchors.verticalCenter: parent.verticalCenter
                        width: screen.bar * 2.2
                        height: screen.bar * 0.6
                        radius: 2
                        color: screen.markColor
                    }
                }

                // Mac-style: a thin bar on top...
                Rectangle {
                    visible: screen.mac
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    height: screen.bar
                    color: Qt.alpha(screen.barColor, 0.92)

                    Rectangle {
                        anchors.left: parent.left
                        anchors.leftMargin: 4
                        anchors.verticalCenter: parent.verticalCenter
                        width: screen.bar * 0.6
                        height: screen.bar * 0.6
                        radius: 2
                        color: Kirigami.Theme.highlightColor
                    }
                    Rectangle {
                        anchors.right: parent.right
                        anchors.rightMargin: 4
                        anchors.verticalCenter: parent.verticalCenter
                        width: screen.bar * 2.2
                        height: screen.bar * 0.5
                        radius: 2
                        color: screen.markColor
                    }
                }

                // ...and a dock in the middle of the bottom edge.
                Rectangle {
                    visible: screen.mac
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 4
                    width: dockIcons.width + 10
                    height: screen.bar * 1.5
                    radius: height / 3
                    color: screen.barColor

                    Row {
                        id: dockIcons
                        anchors.centerIn: parent
                        spacing: 4

                        Repeater {
                            model: 5
                            Rectangle {
                                required property int index
                                width: screen.bar
                                height: screen.bar
                                radius: 2
                                color: index === 0 ? Kirigami.Theme.highlightColor : screen.markColor
                            }
                        }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing

                Kirigami.Heading {
                    Layout.fillWidth: true
                    level: 3
                    text: choice.text
                    elide: Text.ElideRight
                }

                Kirigami.Icon {
                    visible: choice.current
                    source: "emblem-ok-symbolic"
                    color: Kirigami.Theme.positiveTextColor
                    implicitWidth: Kirigami.Units.iconSizes.small
                    implicitHeight: Kirigami.Units.iconSizes.small
                }

                QQC2.Label {
                    visible: choice.current
                    text: "In use"
                    color: Kirigami.Theme.positiveTextColor
                }
            }

            QQC2.Label {
                Layout.fillWidth: true
                text: choice.summary
                wrapMode: Text.WordWrap
                opacity: 0.8
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: Kirigami.Units.largeSpacing

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: Kirigami.Units.largeSpacing

            LayoutChoice {
                key: "windows"
                summary: "One bar along the bottom, with the start menu and your apps in the middle."
            }

            LayoutChoice {
                key: "mac"
                summary: "Bar along the top, your apps in a dock at the bottom."
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing

            QQC2.Label {
                text: "Colours:"
            }

            // Radio buttons that always show what is really in use: the
            // dot only moves once the change has worked.
            QQC2.RadioButton {
                id: lightChoice
                text: "Light"
                enabled: !root.busy
                checked: root.currentColours === "light"
                onClicked: {
                    checked = Qt.binding(() => root.currentColours === "light");
                    if (root.currentColours !== "light") {
                        root.change("colours", "light");
                    }
                }
            }

            QQC2.RadioButton {
                id: darkChoice
                text: "Dark"
                enabled: !root.busy
                checked: root.currentColours === "dark"
                onClicked: {
                    checked = Qt.binding(() => root.currentColours === "dark");
                    if (root.currentColours !== "dark") {
                        root.change("colours", "dark");
                    }
                }
            }

            Item {
                Layout.fillWidth: true
            }
        }

        // Result line. Always takes up its space so nothing jumps around.
        RowLayout {
            Layout.fillWidth: true
            Layout.minimumHeight: Kirigami.Units.gridUnit * 2
            spacing: Kirigami.Units.smallSpacing

            QQC2.BusyIndicator {
                visible: root.busy
                running: root.busy
                implicitWidth: Kirigami.Units.iconSizes.smallMedium
                implicitHeight: Kirigami.Units.iconSizes.smallMedium
            }

            QQC2.Label {
                Layout.fillWidth: true
                text: root.statusText.length > 0
                    ? root.statusText
                    : "Changing the layout puts the taskbar back to its standard arrangement."
                color: root.statusIsProblem ? Kirigami.Theme.negativeTextColor : Kirigami.Theme.textColor
                opacity: root.statusText.length > 0 ? 1 : 0.8
                wrapMode: Text.WordWrap
                Accessible.role: Accessible.StaticText
            }
        }
    }
}
