/*
 *  SPDX-FileCopyrightText: 2026 LinuxHint
 *  SPDX-License-Identifier: GPL-2.0-or-later
 *
 *  Welcome page: where the familiar things from Windows are found here,
 *  and an honest note about running Windows programs.
 */

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts

import org.kde.kirigami as Kirigami

import org.kde.plasma.welcome as Welcome

Welcome.Page {
    id: root

    heading: "Coming from Windows?"
    description: "Most things are where you expect them. Here is where to find the ones with a new name."

    readonly property string helper: "/usr/libexec/linuxhint/apps-install-profile"
    readonly property string infoHelper: "/usr/libexec/linuxhint/welcome-info"

    // Filled in by welcome-info.
    property string arch: ""
    property string layout: "windows"
    property bool infoLoaded: false
    property bool bottlesInstalled: false
    // The name the start menu shows for the app that replaces Task Manager.
    property string monitorName: "System Monitor"
    // Its keyboard shortcut, if one is set on this computer.
    property string monitorShortcut: ""

    property bool busy: false
    property int request: 0
    property string statusText: ""
    property bool statusIsProblem: false

    readonly property var places: [
        {
            was: "Start menu",
            now: "Start menu",
            note: (root.layout === "mac" ? "Top left corner" : "On the bar at the bottom, the first icon") + ". Or press the Windows key."
        },
        { was: "File Explorer", now: "Files", note: "Your documents, pictures and USB sticks." },
        { was: "Control Panel and Settings", now: "Settings", note: "Wi-Fi, printers, screen, sound and the rest." },
        { was: "Microsoft Store", now: "App Store", note: "The safe place to get apps." },
        {
            was: "Task Manager",
            now: root.monitorName,
            note: root.monitorShortcut.length > 0
                ? "Press " + root.monitorShortcut + " to open it."
                : "Find it in the start menu."
        },
        { was: "Installing a program", now: "App Store", note: "No need to download installers from websites." }
    ]

    function installBottles() {
        if (root.busy) {
            return;
        }
        root.busy = true;
        root.statusIsProblem = false;
        root.statusText = "Starting...";
        root.request += 1;
        const mine = root.request;
        watchdog.restart();

        Welcome.Utils.runCommand(root.helper + " --start windows-apps", (code, output) => {
            if (mine !== root.request) {
                return;
            }
            watchdog.stop();
            root.busy = false;
            if (code === 0) {
                root.statusText = "Bottles is on its way. A message tells you when it is ready.";
            } else if (code === 3) {
                root.statusText = "Apps are already being installed. Please try again when that has finished.";
            } else {
                root.statusIsProblem = true;
                root.statusText = "That could not be started. You can also find Bottles in the App Store.";
            }
        });
    }

    Component.onCompleted: {
        // What Plasma has on record, as a first answer. Only real key
        // combinations count, never a placeholder such as "Unassigned".
        const shortcut = Welcome.Utils.globalShortcutText("org.kde.plasma-systemmonitor.desktop", "_launch");
        if (shortcut.indexOf("+") > 0) {
            root.monitorShortcut = shortcut;
        }

        Welcome.Utils.runCommand(root.infoHelper, (code, output) => {
            if (code !== 0) {
                return;
            }
            try {
                const info = JSON.parse(output);
                root.arch = info.arch ?? "";
                root.layout = info.layout === "mac" ? "mac" : "windows";
                root.bottlesInstalled = info.bottles_installed === true;
                if (typeof info.monitor === "string" && info.monitor.length > 0) {
                    root.monitorName = info.monitor;
                }
                // The shortcut the app itself asks for (Ctrl+Shift+Esc on
                // LinuxHint OS) is the one people know, so it wins.
                if (typeof info.monitor_shortcut === "string" && info.monitor_shortcut.indexOf("+") > 0) {
                    root.monitorShortcut = info.monitor_shortcut;
                }
                root.infoLoaded = true;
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
            root.statusText = "That did not start. You can also find Bottles in the App Store.";
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: Kirigami.Units.smallSpacing

        GridLayout {
            Layout.fillWidth: true
            columns: 3
            columnSpacing: Kirigami.Units.largeSpacing
            rowSpacing: Kirigami.Units.smallSpacing

            QQC2.Label {
                text: "On Windows"
                font.bold: true
            }
            QQC2.Label {
                text: "Here"
                font.bold: true
            }
            Item {
                Layout.fillWidth: true
            }

            Repeater {
                model: root.places

                QQC2.Label {
                    required property var modelData
                    required property int index
                    Layout.row: 1 + index
                    Layout.column: 0
                    text: modelData.was
                }
            }

            Repeater {
                model: root.places

                QQC2.Label {
                    required property var modelData
                    required property int index
                    Layout.row: 1 + index
                    Layout.column: 1
                    text: modelData.now
                    font.bold: true
                    color: Kirigami.Theme.highlightColor
                }
            }

            Repeater {
                model: root.places

                QQC2.Label {
                    required property var modelData
                    required property int index
                    Layout.row: 1 + index
                    Layout.column: 2
                    Layout.fillWidth: true
                    text: modelData.note
                    elide: Text.ElideRight
                    opacity: 0.8
                }
            }
        }

        Item {
            Layout.fillHeight: true
        }

        Kirigami.Separator {
            Layout.fillWidth: true
        }

        Kirigami.Heading {
            Layout.fillWidth: true
            Layout.topMargin: Kirigami.Units.smallSpacing
            level: 3
            text: "Need a Windows program?"
        }

        QQC2.Label {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            text: root.infoLoaded && root.arch !== "x86_64"
                ? "Windows programs are made for Intel and AMD computers, so they cannot run on this one. Look in the App Store for an app that does the same job."
                : "Many Windows programs can run here with a free tool called Bottles, but not all of them do. Try the one you need before you count on it, and look in the App Store first: there is often an app that does the same job."
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.minimumHeight: Kirigami.Units.gridUnit * 2
            visible: root.arch === "x86_64"
            spacing: Kirigami.Units.largeSpacing

            QQC2.Button {
                text: root.bottlesInstalled ? "Bottles is installed" : "Install Bottles"
                icon.name: root.bottlesInstalled ? "emblem-ok-symbolic" : "download-symbolic"
                enabled: !root.busy && !root.bottlesInstalled
                onClicked: root.installBottles()
            }

            QQC2.BusyIndicator {
                visible: root.busy
                running: root.busy
                implicitWidth: Kirigami.Units.iconSizes.smallMedium
                implicitHeight: Kirigami.Units.iconSizes.smallMedium
            }

            QQC2.Label {
                Layout.fillWidth: true
                text: root.statusText
                color: root.statusIsProblem ? Kirigami.Theme.negativeTextColor : Kirigami.Theme.textColor
                wrapMode: Text.WordWrap
            }
        }
    }
}
