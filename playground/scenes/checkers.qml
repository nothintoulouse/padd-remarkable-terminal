// Part of the PADD e-ink playground.
// Copyright (C) 2026 Brayden Toulouse.
//
// This program is free software; you can redistribute it and/or modify it
// under the terms of the GNU General Public License version 2 as published
// by the Free Software Foundation. There is NO WARRANTY. See
// ../LICENSES/GPL-2.0.txt and playground/README.md.
//
// Original work for this project; not derived from any upstream file.

// Multi-scale checkerboards: cell sizes 1,2,4,8,16 px in side-by-side panels.
// Contrast-at-frequency + reveals the panel's own pixel structure (moiré at 1px).
// Mono waveform, static.
import QtQuick
import xofm.libs.epaper
import Playground 1.0
Item {
    id: root
    anchors.fill: parent
    Rectangle { anchors.fill: parent; color: "white" }
    ScreenModeItem {
        anchors.fill: parent
        mode: ScreenModeItem.Mono
        Row {
            anchors.fill: parent
            Repeater {
                model: [1, 2, 4, 8, 16]
                Item {
                    width: root.width / 5
                    height: root.height
                    property int cell: modelData
                    Canvas {
                        anchors.fill: parent
                        anchors.bottomMargin: 44
                        onPaint: {
                            var ctx = getContext("2d")
                            ctx.fillStyle = "#ffffff"; ctx.fillRect(0, 0, width, height)
                            ctx.fillStyle = "#000000"
                            for (var y = 0; y < height; y += cell)
                                for (var x = 0; x < width; x += cell)
                                    if (((Math.floor(x / cell) + Math.floor(y / cell)) & 1) === 0)
                                        ctx.fillRect(x, y, cell, cell)
                        }
                    }
                    Text { anchors.bottom: parent.bottom; anchors.horizontalCenter: parent.horizontalCenter
                        text: cell + "px"; font.pixelSize: 26; font.bold: true }
                    Rectangle { anchors.right: parent.right; width: 2; height: parent.height; color: "#888" }
                }
            }
        }
    }
    Rectangle { z: 99; x: root.width - 158; y: 8; width: 150; height: 48; color: "#e8e8e8"; border.width: 2
        Text { anchors.centerIn: parent; text: "‹ TESTS"; font.pixelSize: 24; font.bold: true }
        MouseArea { anchors.fill: parent; onClicked: Metrics.loadScene("index") } }
    Component.onCompleted: Metrics.logEvent("checkers", "loaded")
}
