// Part of the PADD e-ink playground.
// Copyright (C) 2026 Brayden Toulouse.
//
// This program is free software; you can redistribute it and/or modify it
// under the terms of the GNU General Public License version 2 as published
// by the Free Software Foundation. There is NO WARRANTY. See
// ../LICENSES/GPL-2.0.txt and playground/README.md.
//
// Original work for this project; not derived from any upstream file.

// Text rendering matrix: black-on-white vs white-on-black, weights, and font
// families at a few sizes. Reveals anti-aliasing, weight rendering, and which
// polarity/família reads best on e-ink. Static.
import QtQuick
import Playground 1.0
Item {
    id: root
    anchors.fill: parent
    Rectangle { anchors.fill: parent; color: "white" }
    Column {
        anchors.fill: parent
        anchors.margins: 16
        spacing: 14
        Text { text: "Text rendering matrix"; font.pixelSize: 24; font.bold: true }

        // polarity
        Row {
            width: parent.width; height: 90; spacing: 0
            Rectangle { width: parent.width/2; height: parent.height; color: "white"
                Text { anchors.centerIn: parent; text: "Black on white — Sphinx of black quartz"; font.pixelSize: 30 } }
            Rectangle { width: parent.width/2; height: parent.height; color: "black"
                Text { anchors.centerIn: parent; text: "White on black — Sphinx of black quartz"; color: "white"; font.pixelSize: 30 } }
        }

        // weights
        Text { text: "Weights (24px):"; font.pixelSize: 16; color: "#666" }
        Row {
            width: parent.width; spacing: 30
            Text { text: "Light"; font.pixelSize: 24; font.weight: Font.Light }
            Text { text: "Normal"; font.pixelSize: 24; font.weight: Font.Normal }
            Text { text: "Medium"; font.pixelSize: 24; font.weight: Font.Medium }
            Text { text: "Bold"; font.pixelSize: 24; font.bold: true }
            Text { text: "Black"; font.pixelSize: 24; font.weight: Font.Black }
        }

        // families
        Text { text: "Families (28px):"; font.pixelSize: 16; color: "#666" }
        Column {
            spacing: 6
            Text { text: "sans-serif — The quick brown fox 0123"; font.family: "sans-serif"; font.pixelSize: 28 }
            Text { text: "serif — The quick brown fox 0123"; font.family: "serif"; font.pixelSize: 28 }
            Text { text: "monospace — The quick brown fox 0123"; font.family: "monospace"; font.pixelSize: 28 }
        }

        // small-size anti-alias check
        Text { text: "Anti-alias / hinting at small sizes:"; font.pixelSize: 16; color: "#666" }
        Row {
            width: parent.width; spacing: 24
            Repeater {
                model: [12, 13, 14, 16, 18]
                Text { text: modelData + "px illlII"; font.pixelSize: modelData }
            }
        }
    }
    Rectangle { z: 99; x: root.width - 158; y: 8; width: 150; height: 48; color: "#e8e8e8"; border.width: 2
        Text { anchors.centerIn: parent; text: "‹ TESTS"; font.pixelSize: 24; font.bold: true }
        MouseArea { anchors.fill: parent; onClicked: Metrics.loadScene("index") } }
    Component.onCompleted: Metrics.logEvent("text-matrix", "loaded")
}
