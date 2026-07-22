// Part of the PADD e-ink playground.
// Copyright (C) 2026 Brayden Toulouse.
//
// This program is free software; you can redistribute it and/or modify it
// under the terms of the GNU General Public License version 2 as published
// by the Free Software Foundation. There is NO WARRANTY. See
// ../LICENSES/GPL-2.0.txt and playground/README.md.
//
// Original work for this project; not derived from any upstream file.

// Font legibility ramp (proportional, labeled in pt @264PPI) + monospace terminal
// cell sizes with the resulting cols×rows in 1696×954 landscape. 264PPI: px = pt×3.667.
// Find the smallest row where 0O/1lI/5S/8B stay unambiguous. Static.
import QtQuick
import Playground 1.0
Item {
    id: root
    anchors.fill: parent
    Rectangle { anchors.fill: parent; color: "white" }
    Row {
        anchors.fill: parent
        anchors.margins: 16
        spacing: 18
        Column {
            width: (parent.width - 18) * 0.56
            spacing: 6
            Text { text: "Proportional legibility"; font.pixelSize: 24; font.bold: true }
            Repeater {
                model: [[29,"8pt"],[33,"9pt"],[37,"10pt"],[40,"11pt"],[44,"12pt"],[51,"14pt"],[59,"16pt"],[73,"20pt"]]
                Row {
                    spacing: 10
                    Text { text: modelData[1]; font.pixelSize: 16; color: "#666"; width: 46
                        anchors.verticalCenter: parent.verticalCenter }
                    Text { text: "The quick brown fox — 0O 1lI 5S 8B"; font.pixelSize: modelData[0] }
                }
            }
            Text { text: "newsprint ≈7–9pt · book/e-reader 10–12pt"; font.pixelSize: 15; color: "#888"; topPadding: 8 }
        }
        Rectangle { width: 2; height: parent.height; color: "#ccc" }
        Column {
            width: (parent.width - 18) * 0.4
            spacing: 12
            Text { text: "Monospace terminal cells"; font.pixelSize: 24; font.bold: true }
            Repeater {
                model: [[24,"~117 × 33"],[28,"~100 × 28"],[32,"88 × 24  ← target"],[36,"~78 × 22"]]
                Column {
                    spacing: 2
                    Text { text: modelData[0] + "px → " + modelData[1] + " cols×rows"; font.pixelSize: 15; color: "#666" }
                    Text { text: "0123456789 $ ls -la | grep"; font.family: "monospace"; font.pixelSize: modelData[0] }
                }
            }
        }
    }
    Rectangle { z: 99; x: root.width - 158; y: 8; width: 150; height: 48; color: "#e8e8e8"; border.width: 2
        Text { anchors.centerIn: parent; text: "‹ TESTS"; font.pixelSize: 24; font.bold: true }
        MouseArea { anchors.fill: parent; onClicked: Metrics.loadScene("index") } }
    Component.onCompleted: Metrics.logEvent("dpi-text", "loaded")
}
