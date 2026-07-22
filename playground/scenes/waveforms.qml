// Part of the PADD e-ink playground.
// Copyright (C) 2026 Brayden Toulouse.
//
// This program is free software; you can redistribute it and/or modify it
// under the terms of the GNU General Public License version 2 as published
// by the Free Software Foundation. There is NO WARRANTY. See
// ../LICENSES/GPL-2.0.txt and playground/README.md.
//
// Original work for this project; not derived from any upstream file.

// Flagship waveform test. Three vertical strips, IDENTICAL static content, each
// wrapped in a ScreenModeItem with a different mode: Mono | FastGrayscale | Color.
// Purely static (no Timer) so the only refreshes are the one-time per-strip paints.
// Read: how many gray steps each mode resolves (Mono should threshold to ~2, Color
// full), whether color swatches show as color or gray, and what FastGrayscale is.
import QtQuick
import xofm.libs.epaper
import Playground 1.0
Item {
    id: root
    anchors.fill: parent
    Rectangle { anchors.fill: parent; color: "white" }

    // identical content, instantiated inside each strip
    Component {
        id: content
        Item {
            property string label: ""
            Column {
                anchors.fill: parent
                anchors.margins: 12
                spacing: 10
                Text { text: label; font.pixelSize: 30; font.bold: true }

                Text { text: "16-step gray ramp:"; font.pixelSize: 16 }
                Row {
                    width: parent.width; height: 60
                    Repeater {
                        model: 16
                        Rectangle { width: (parent.width) / 16; height: 60
                            color: Qt.rgba(index/15, index/15, index/15, 1) }
                    }
                }

                Text { text: "smooth gray gradient:"; font.pixelSize: 16 }
                Rectangle { width: parent.width; height: 40
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: "black" }
                        GradientStop { position: 1.0; color: "white" }
                    } }

                Text { text: "color swatches:"; font.pixelSize: 16 }
                Row {
                    width: parent.width; height: 44; spacing: 4
                    Repeater {
                        model: ["#e00000","#00a000","#0000d0","#d0c000","#c000c0","#00c0c0"]
                        Rectangle { width: (parent.width-20)/6; height: 44; color: modelData }
                    }
                }

                Text { text: "body text 14px — the quick brown fox jumps over the lazy dog 0123456789";
                    width: parent.width; wrapMode: Text.Wrap; font.pixelSize: 14; color: "black" }
                Text { text: "bold 18px sample"; font.pixelSize: 18; font.bold: true }
            }
        }
    }

    Row {
        anchors.fill: parent
        // MONO
        ScreenModeItem {
            width: root.width/3; height: root.height
            mode: ScreenModeItem.Mono
            Rectangle { anchors.fill: parent; color: "white"; border.width: 2 }
            Loader { anchors.fill: parent; sourceComponent: content; onLoaded: item.label = "MONO" }
        }
        // FAST GRAYSCALE
        ScreenModeItem {
            width: root.width/3; height: root.height
            mode: ScreenModeItem.FastGrayscale
            Rectangle { anchors.fill: parent; color: "white"; border.width: 2 }
            Loader { anchors.fill: parent; sourceComponent: content; onLoaded: item.label = "FAST GRAY" }
        }
        // COLOR
        ScreenModeItem {
            width: root.width/3; height: root.height
            mode: ScreenModeItem.Color
            Rectangle { anchors.fill: parent; color: "white"; border.width: 2 }
            Loader { anchors.fill: parent; sourceComponent: content; onLoaded: item.label = "COLOR" }
        }
    }

    // back button (on top)
    Rectangle {
        z: 10; x: root.width/2 - 90; y: 8
        width: 180; height: 52; color: "#e8e8e8"; border.width: 2
        Text { anchors.centerIn: parent; text: "‹ TESTS"; font.pixelSize: 26; font.bold: true }
        MouseArea { anchors.fill: parent; onClicked: Metrics.loadScene("index") }
    }
    Component.onCompleted: Metrics.logEvent("waveforms", "loaded")
}
