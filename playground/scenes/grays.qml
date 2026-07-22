// Part of the PADD e-ink playground.
// Copyright (C) 2026 Brayden Toulouse.
//
// This program is free software; you can redistribute it and/or modify it
// under the terms of the GNU General Public License version 2 as published
// by the Free Software Foundation. There is NO WARRANTY. See
// ../LICENSES/GPL-2.0.txt and playground/README.md.
//
// Original work for this project; not derived from any upstream file.

// Grayscale depth. Stacked ramps quantized to 2,4,8,16,32,64 steps + a continuous
// reference. Count the last ramp where every adjacent pair is still a distinct hard
// edge → ≈ native gray depth (Gallery 3 is reduced vs Carta; expect ~8–16, more via
// dither). Watch for banding (exceeded native depth) or grain (driver dithering).
// FastGrayscale waveform. Static.
import QtQuick
import xofm.libs.epaper
import Playground 1.0
Item {
    id: root
    anchors.fill: parent
    Rectangle { anchors.fill: parent; color: "white" }
    ScreenModeItem {
        anchors.fill: parent
        mode: ScreenModeItem.FastGrayscale
        Column {
            anchors.fill: parent
            Repeater {
                model: [2, 4, 8, 16, 32, 64, 0]   // 0 = continuous
                Item {
                    width: parent.width
                    height: parent.height / 7
                    property int n: modelData
                    property int cells: n === 0 ? 256 : n
                    Row {
                        anchors.fill: parent
                        Repeater {
                            model: parent.parent.cells
                            Rectangle {
                                width: parent.width / parent.parent.cells
                                height: parent.height
                                property real g: parent.parent.cells === 1 ? 0 : index / (parent.parent.cells - 1)
                                color: Qt.rgba(g, g, g, 1)
                            }
                        }
                    }
                    Rectangle { x: 6; anchors.verticalCenter: parent.verticalCenter
                        width: lbl.width + 12; height: lbl.height + 8; color: "white"; border.width: 1
                        Text { id: lbl; anchors.centerIn: parent
                            text: parent.parent.n === 0 ? "continuous" : parent.parent.n + " steps"
                            font.pixelSize: 18; font.bold: true } }
                }
            }
        }
    }
    Rectangle { z: 99; x: root.width - 158; y: 8; width: 150; height: 48; color: "#e8e8e8"; border.width: 2
        Text { anchors.centerIn: parent; text: "‹ TESTS"; font.pixelSize: 24; font.bold: true }
        MouseArea { anchors.fill: parent; onClicked: Metrics.loadScene("index") } }
    Component.onCompleted: Metrics.logEvent("grays", "loaded")
}
