/*
    SPDX-FileCopyrightText: 2026 LinuxHint
    SPDX-License-Identifier: GPL-2.0-or-later

    The screen between logging in and the desktop: the LinuxHint mark on a
    dark background. The bulb is the light source. An orange halo behind it
    slowly grows and fades, and the bulb brightens with it.

    The stage handling follows the Breeze splash screen of Plasma 6.8
    (plasma-workspace, lookandfeel/org.kde.breeze/contents/splash/Splash.qml).
    The pictures come from branding/make-assets.sh. See docs/BRANDING.md.
*/

import QtQuick

Rectangle {
    id: root
    color: "#0b0d10"

    // Set by ksplashqml: 1 to 6 as the desktop starts.
    property int stage

    // These three must match branding/make-assets.sh.
    // Centre of the bulb as a fraction of the mark, and halo width / mark width.
    readonly property real bulbX: 0.8256
    readonly property real bulbY: 0.2341
    readonly property real glowRatio: 2

    // Height / width of the mark.
    readonly property real markRatio: 1132 / 1514
    // About a third of the screen height, within sensible limits.
    readonly property int markWidth: Math.round(Math.max(200, Math.min(640, height * 0.3)))

    // Halo and bulb at rest and at full strength.
    readonly property real glowMin: 0.42
    readonly property real litMax: 0.6
    readonly property int breathDuration: 2600

    onStageChanged: {
        if (stage == 2) {
            introAnimation.running = true;
        }
    }

    Item {
        id: content
        anchors.fill: parent
        opacity: 0

        Item {
            id: logo
            width: root.markWidth
            height: Math.round(root.markWidth * root.markRatio)
            anchors.centerIn: parent

            Item {
                id: glowHolder
                anchors.fill: parent
                opacity: 0

                Image {
                    id: glow
                    width: root.markWidth * root.glowRatio
                    height: width
                    x: Math.round(logo.width * root.bulbX - width / 2)
                    y: Math.round(logo.height * root.bulbY - height / 2)
                    source: "images/glow.png"
                    smooth: true
                }
            }

            Image {
                id: mark
                anchors.fill: parent
                source: "images/mark.png"
                smooth: true
                mipmap: true
            }

            Item {
                id: litHolder
                anchors.fill: parent
                opacity: 0

                Image {
                    id: lit
                    anchors.fill: parent
                    opacity: root.litMax
                    source: "images/lit.png"
                    smooth: true
                    mipmap: true
                }
            }
        }
    }

    // The mark appears, the bulb switches on, then the breathing starts.
    // Animators keep running smoothly while the desktop is busy loading.
    SequentialAnimation {
        id: introAnimation
        running: false

        OpacityAnimator {
            target: content
            from: 0
            to: 1
            duration: 800
            easing.type: Easing.InOutQuad
        }
        ParallelAnimation {
            OpacityAnimator {
                target: glowHolder
                from: 0
                to: 1
                duration: 1400
                easing.type: Easing.InOutSine
            }
            OpacityAnimator {
                target: litHolder
                from: 0
                to: 1
                duration: 1400
                easing.type: Easing.InOutSine
            }
        }
        ScriptAction {
            script: breathAnimation.running = true
        }
    }

    SequentialAnimation {
        id: breathAnimation
        running: false
        loops: Animation.Infinite

        ParallelAnimation {
            OpacityAnimator {
                target: glow
                from: 1
                to: root.glowMin
                duration: root.breathDuration
                easing.type: Easing.InOutSine
            }
            OpacityAnimator {
                target: lit
                from: root.litMax
                to: 0
                duration: root.breathDuration
                easing.type: Easing.InOutSine
            }
        }
        ParallelAnimation {
            OpacityAnimator {
                target: glow
                from: root.glowMin
                to: 1
                duration: root.breathDuration
                easing.type: Easing.InOutSine
            }
            OpacityAnimator {
                target: lit
                from: 0
                to: root.litMax
                duration: root.breathDuration
                easing.type: Easing.InOutSine
            }
        }
    }
}
