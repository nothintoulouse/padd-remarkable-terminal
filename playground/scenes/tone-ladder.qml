// Part of the PADD e-ink playground.
// Copyright (C) 2026 Brayden Toulouse.
//
// This program is free software; you can redistribute it and/or modify it
// under the terms of the GNU General Public License version 2 as published
// by the Free Software Foundation. There is NO WARRANTY. See
// ../LICENSES/GPL-2.0.txt and playground/README.md.
//
// Original work for this project; not derived from any upstream file.

// Saturation ladder — how do you judge colour prep on a panel you have no reference for?
// You don't. You compare. Same crop, same gamma, four saturation multipliers.
//
// Built by scripts/gen-tone-ladder.py. Tap to swap between the panel's hard case (Vermeer:
// oil, skin tones, dark ground) and its easy case (Hokusai: woodblock, flat inks). The
// right answer may differ between them — if so, that itself is the finding.
//
// Whichever reads best goes into build-gallery.py's SATURATION, then rebuild from cache.
import QtQuick
import xofm.libs.epaper
import Playground 1.0
Item {
    id: root
    anchors.fill: parent
    property bool hokusai: false

    Rectangle { anchors.fill: parent; color: "white" }

    ScreenModeItem {
        anchors.fill: parent
        mode: ScreenModeItem.Color
        Image {
            id: img
            anchors.centerIn: parent
            source: "file:///home/root/playground/assets/tone-"
                    + (root.hokusai ? "hokusai" : "vermeer") + ".png"
            fillMode: Image.PreserveAspectFit
            width: Math.min(parent.width, sourceSize.width)
            height: Math.min(parent.height, sourceSize.height)
            smooth: false; mipmap: false; cache: false; asynchronous: true
            onStatusChanged: {
                if (status === Image.Ready)
                    Metrics.logEvent("tone-ladder", (root.hokusai ? "hokusai" : "vermeer") + " shown")
                else if (status === Image.Error)
                    Metrics.logEvent("tone-ladder", "MISSING tone-*.png — run gen-tone-ladder.py + pg-sync-scenes.sh")
            }
        }
    }

    Text {
        anchors.centerIn: parent
        visible: img.status === Image.Error
        horizontalAlignment: Text.AlignHCenter
        font.pixelSize: 22; font.bold: true; color: "#c00000"
        text: "tone-" + (root.hokusai ? "hokusai" : "vermeer") + ".png missing\n\nrun gen-tone-ladder.py, then pg-sync-scenes.sh"
    }

    MouseArea {
        anchors.fill: parent
        onClicked: { root.hokusai = !root.hokusai
                     Metrics.logEvent("tone-ladder", "swap -> " + (root.hokusai ? "hokusai" : "vermeer")) }
    }

    Rectangle {
        z: 99; anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom; anchors.bottomMargin: 6
        width: bar.width + 20; height: 34; color: "white"; border.width: 2
        Text { id: bar; anchors.centerIn: parent; font.pixelSize: 16; font.bold: true
               text: "TAP to swap  ·  " + (root.hokusai ? "HOKUSAI (flat inks)" : "VERMEER (oil)") }
    }

    Rectangle {
        z: 99; x: root.width - 150; y: 6; width: 144; height: 34
        color: "#e8e8e8"; border.width: 2
        Text { anchors.centerIn: parent; text: "‹ TESTS"; font.pixelSize: 19; font.bold: true }
        MouseArea { anchors.fill: parent; onClicked: Metrics.loadScene("index") }
    }
}
