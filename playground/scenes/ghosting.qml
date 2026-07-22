// Part of the PADD e-ink playground.
// Copyright (C) 2026 Brayden Toulouse.
//
// This program is free software; you can redistribute it and/or modify it
// under the terms of the GNU General Public License version 2 as published
// by the Free Software Foundation. There is NO WARRANTY. See
// ../LICENSES/GPL-2.0.txt and playground/README.md.
//
// Original work for this project; not derived from any upstream file.

// Ghosting (tap-driven A→B, not a free-running Timer). TAP anywhere to toggle
// between a high-contrast pattern and a flat gray field. Left half is Mono (fast,
// no full-flash → the pattern's ghost lingers in the gray field and darkens with
// each toggle). Right half is Color (full-flash each change → stays clean). The
// residual silhouette on the left IS the ghost; the right proves a flush clears it.
import QtQuick
import xofm.libs.epaper
import Playground 1.0
Item {
    id: root
    anchors.fill: parent
    property bool showPattern: true
    property int taps: 0
    Rectangle { anchors.fill: parent; color: "white" }

    Row {
        anchors.fill: parent
        Repeater {
            model: 2   // 0 = Mono, 1 = Color
            ScreenModeItem {
                width: root.width / 2
                height: root.height
                mode: index === 0 ? ScreenModeItem.Mono : ScreenModeItem.Color
                Rectangle {
                    anchors.fill: parent
                    color: root.showPattern ? "white" : "#808080"
                    border.width: 2; border.color: "#888"
                    Text { visible: root.showPattern; anchors.centerIn: parent
                        text: "GHOST"; font.pixelSize: 160; font.bold: true }
                    Rectangle { visible: root.showPattern
                        anchors.horizontalCenter: parent.horizontalCenter; y: parent.height * 0.12
                        width: 160; height: 160; radius: 80; color: "black" }
                    Text { anchors.bottom: parent.bottom; anchors.bottomMargin: 8
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: index === 0 ? "MONO — ghosts" : "COLOR — flushes clean"
                        font.pixelSize: 24; font.bold: true }
                }
            }
        }
    }

    // tap to toggle (below the top bar / back button in z-order)
    MouseArea { anchors.fill: parent; z: 5
        onClicked: { root.showPattern = !root.showPattern; root.taps++; Metrics.logEvent("ghosting", "tap " + root.taps) } }

    // status bar
    Rectangle { z: 50; anchors.horizontalCenter: parent.horizontalCenter; y: 8
        width: bar.width + 24; height: bar.height + 12; color: "white"; border.width: 2
        Text { id: bar; anchors.centerIn: parent
            text: "TAP to toggle  ·  taps: " + root.taps + "  ·  " + (root.showPattern ? "PATTERN" : "FLAT GRAY")
            font.pixelSize: 22; font.bold: true } }

    Rectangle { z: 99; x: root.width - 158; y: 8; width: 150; height: 48; color: "#e8e8e8"; border.width: 2
        Text { anchors.centerIn: parent; text: "‹ TESTS"; font.pixelSize: 24; font.bold: true }
        MouseArea { anchors.fill: parent; onClicked: Metrics.loadScene("index") } }
    Component.onCompleted: Metrics.logEvent("ghosting", "loaded")
}
