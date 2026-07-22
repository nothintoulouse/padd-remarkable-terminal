// Part of the PADD e-ink playground.
// Copyright (C) 2026 Brayden Toulouse.
//
// This program is free software; you can redistribute it and/or modify it
// under the terms of the GNU General Public License version 2 as published
// by the Free Software Foundation. There is NO WARRANTY. See
// ../LICENSES/GPL-2.0.txt and playground/README.md.
//
// Original work for this project; not derived from any upstream file.

// Geometry probe. Answers the question every px-based test depends on: is one QML
// logical pixel one panel pixel? If Screen.devicePixelRatio != 1, then dpi-lines,
// checkers and dpi-text are measuring scaled pixels and their numbers are fiction.
// Logs to metrics.log AND prints on-panel. Static.
import QtQuick
import QtQuick.Window
import Playground 1.0
Item {
    id: root
    anchors.fill: parent
    Rectangle { anchors.fill: parent; color: "white" }

    property string report:
        "root item:  " + root.width + " x " + root.height + "\n" +
        "Screen:     " + Screen.width + " x " + Screen.height + "\n" +
        "Screen.devicePixelRatio: " + Screen.devicePixelRatio + "\n" +
        "Screen.pixelDensity: " + Screen.pixelDensity.toFixed(4) + " px/mm" +
        "  (=> " + (Screen.pixelDensity * 25.4).toFixed(1) + " PPI)\n" +
        "logicalPixelDensity: " + Screen.logicalPixelDensity.toFixed(4) + "\n" +
        "panel is 1696x954 @264PPI — if root != that, px tests are SCALED"

    Column {
        anchors.centerIn: parent
        spacing: 20
        Text { text: "GEOMETRY PROBE"; font.pixelSize: 34; font.bold: true }
        Text { text: root.report; font.family: "monospace"; font.pixelSize: 22 }

        // A 100-logical-px ruler. Measure it with a real ruler: 100 panel px at
        // 264 PPI = 9.62 mm. If it measures ~19.2 mm, devicePixelRatio is 2.
        Column {
            spacing: 4
            Text { text: "ruler: this bar is 100 logical px wide"; font.pixelSize: 18 }
            Rectangle { width: 100; height: 24; color: "black" }
            Text { text: "at DPR=1 it should measure 9.6 mm"; font.pixelSize: 16; color: "#555" }
        }

        // 1-logical-px lines: if DPR>1 these render as fat/soft lines.
        Column {
            spacing: 4
            Text { text: "eight 1px black lines, 1px white gaps:"; font.pixelSize: 18 }
            Row {
                spacing: 1
                Repeater { model: 8; Rectangle { width: 1; height: 40; color: "black" } }
            }
        }
    }

    Rectangle { z: 99; x: root.width - 158; y: 8; width: 150; height: 48; color: "#e8e8e8"; border.width: 2
        Text { anchors.centerIn: parent; text: "‹ TESTS"; font.pixelSize: 24; font.bold: true }
        MouseArea { anchors.fill: parent; onClicked: Metrics.loadScene("index") } }

    Component.onCompleted: Metrics.logEvent("probe", root.report.replace(/\n/g, " | "))
}
