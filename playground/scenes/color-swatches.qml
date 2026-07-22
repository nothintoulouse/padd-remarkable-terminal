// Part of the PADD e-ink playground.
// Copyright (C) 2026 Brayden Toulouse.
//
// This program is free software; you can redistribute it and/or modify it
// under the terms of the GNU General Public License version 2 as published
// by the Free Software Foundation. There is NO WARRANTY. See
// ../LICENSES/GPL-2.0.txt and playground/README.md.
//
// Original work for this project; not derived from any upstream file.

// Color gamut reachability. Full-saturation sRGB swatches by group, each labeled
// with its hex (in black, so the label stays legible if the swatch washes out).
// Expect R/O/Y close to intent; green/blue desaturated & dark; a swatch that reads
// gray is outside the CMYW gamut. Color waveform. Static (one full-flash on entry).
import QtQuick
import xofm.libs.epaper
import Playground 1.0
Item {
    id: root
    anchors.fill: parent
    Rectangle { anchors.fill: parent; color: "white" }
    ScreenModeItem {
        anchors.fill: parent
        mode: ScreenModeItem.Color
        Column {
            anchors.fill: parent
            anchors.margins: 12
            spacing: 8
            property var groups: [
                ["Primaries",   [["#FF0000","Red"],["#00FF00","Green"],["#0000FF","Blue"]]],
                ["Secondaries", [["#00FFFF","Cyan"],["#FF00FF","Mag"],["#FFFF00","Yellow"]]],
                ["Tertiaries",  [["#FF7F00","Orange"],["#7F00FF","Violet"],["#7FFF00","Chart"],["#00FF7F","Spring"]]],
                ["Skin",        [["#FFDBAC",""],["#F1C27D",""],["#E0AC69",""],["#C68642",""],["#8D5524",""]]],
                ["Neutrals",    [["#000000",""],["#404040",""],["#808080",""],["#BFBFBF",""],["#FFFFFF",""]]],
                ["ACeP 8",      [["#000000","K"],["#FFFFFF","W"],["#FF0000","R"],["#00FF00","G"],["#0000FF","B"],["#FFFF00","Y"],["#00FFFF","C"],["#FF00FF","M"]]]
            ]
            Repeater {
                model: parent.groups
                Row {
                    width: parent.width
                    height: (root.height - 24) / 6 - 8
                    spacing: 8
                    Text { text: modelData[0]; width: 130; font.pixelSize: 22; font.bold: true
                        anchors.verticalCenter: parent.verticalCenter }
                    Repeater {
                        model: modelData[1]
                        Rectangle {
                            width: 150; height: parent.height
                            color: modelData[0]; border.width: 1; border.color: "#888"
                            Text { anchors.bottom: parent.bottom; anchors.horizontalCenter: parent.horizontalCenter
                                text: modelData[1] + " " + modelData[0]; color: "black"; font.pixelSize: 13
                                style: Text.Outline; styleColor: "white" }
                        }
                    }
                }
            }
        }
    }
    Rectangle { z: 99; x: root.width - 158; y: 8; width: 150; height: 48; color: "#e8e8e8"; border.width: 2
        Text { anchors.centerIn: parent; text: "‹ TESTS"; font.pixelSize: 24; font.bold: true }
        MouseArea { anchors.fill: parent; onClicked: Metrics.loadScene("index") } }
    Component.onCompleted: Metrics.logEvent("color-swatches", "loaded")
}
