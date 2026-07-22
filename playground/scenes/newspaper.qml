// Part of the PADD e-ink playground.
// Copyright (C) 2026 Brayden Toulouse.
//
// This program is free software; you can redistribute it and/or modify it
// under the terms of the GNU General Public License version 2 as published
// by the Free Software Foundation. There is NO WARRANTY. See
// ../LICENSES/GPL-2.0.txt and playground/README.md.
//
// Original work for this project; not derived from any upstream file.

// "Better than a newspaper?" — dense small black body text in columns (≈7–8pt at
// 264PPI) plus a clustered-dot halftone image, to judge the panel vs newsprint.
// 264PPI black-on-white should beat newsprint on crispness; white point is greyer.
// Grayscale (default mode), static.
import QtQuick
import Playground 1.0
Item {
    id: root
    anchors.fill: parent
    property string lorem: "Lorem ipsum dolor sit amet, consectetur adipiscing elit. Sed do eiusmod tempor incididunt ut labore et dolore magna aliqua. Ut enim ad minim veniam, quis nostrud exercitation ullamco laboris nisi ut aliquip ex ea commodo consequat. Duis aute irure dolor in reprehenderit in voluptate velit esse cillum dolore eu fugiat nulla pariatur. Excepteur sint occaecat cupidatat non proident, sunt in culpa qui officia deserunt mollit anim id est laborum. Curabitur pretium tincidunt lacus. Nulla gravida orci a odio nullam varius turpis et commodo pharetra est eros bibendum elit."
    Rectangle { anchors.fill: parent; color: "white" }
    Column {
        anchors.fill: parent
        anchors.margins: 16
        spacing: 8
        Text { text: "THE E-INK TIMES"; font.pixelSize: 52; font.bold: true; font.family: "serif" }
        Rectangle { width: parent.width; height: 3; color: "black" }
        Text { text: "264 PPI · Gallery 3 · " + "grayscale body text at ~7–8pt vs newsprint"; font.pixelSize: 14; font.italic: true }
        Row {
            width: parent.width
            height: parent.height - 110
            spacing: 16
            Text { width: (parent.width - 32) / 3; height: parent.height
                text: root.lorem + " " + root.lorem; wrapMode: Text.Wrap; font.pixelSize: 14; font.family: "serif" }
            Item {
                width: (parent.width - 32) / 3; height: parent.height
                Canvas {
                    anchors.fill: parent
                    onPaint: {
                        var ctx = getContext("2d")
                        ctx.fillStyle = "#fff"; ctx.fillRect(0, 0, width, height)
                        var cell = 7, cx = width / 2, cy = height * 0.42, rr = Math.min(width, height) * 0.42
                        ctx.fillStyle = "#000"
                        for (var y = 0; y < height; y += cell) {
                            for (var x = 0; x < width; x += cell) {
                                var dx = x - cx, dy = y - cy, d = Math.sqrt(dx*dx + dy*dy)
                                var lum = Math.max(0, Math.min(1, d / rr))      // bright center, dark edge
                                var r = (cell / 2) * Math.sqrt(1 - lum)
                                if (r > 0.3) { ctx.beginPath(); ctx.arc(x + cell/2, y + cell/2, r, 0, 2*Math.PI); ctx.fill() }
                            }
                        }
                        ctx.font = "12px sans-serif"; ctx.fillText("halftone (clustered dot, 7px)", 4, height - 4)
                    }
                }
            }
            Text { width: (parent.width - 32) / 3; height: parent.height
                text: root.lorem + " " + root.lorem; wrapMode: Text.Wrap; font.pixelSize: 14; font.family: "serif" }
        }
    }
    Rectangle { z: 99; x: root.width - 158; y: 8; width: 150; height: 48; color: "#e8e8e8"; border.width: 2
        Text { anchors.centerIn: parent; text: "‹ TESTS"; font.pixelSize: 24; font.bold: true }
        MouseArea { anchors.fill: parent; onClicked: Metrics.loadScene("index") } }
    Component.onCompleted: Metrics.logEvent("newspaper", "loaded")
}
