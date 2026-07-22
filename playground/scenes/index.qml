// Part of the PADD e-ink playground.
// Copyright (C) 2026 Brayden Toulouse.
//
// This program is free software; you can redistribute it and/or modify it
// under the terms of the GNU General Public License version 2 as published
// by the Free Software Foundation. There is NO WARRANTY. See
// ../LICENSES/GPL-2.0.txt and playground/README.md.
//
// Original work for this project; not derived from any upstream file.

// Playground test battery — hub. Tap a test to load it (Metrics.loadScene).
// Every test scene has a "‹ TESTS" button that returns here.
import QtQuick
import Playground 1.0
Item {
    id: root
    anchors.fill: parent
    Rectangle { anchors.fill: parent; color: "white" }

    property var tests: [
        ["waveforms",   "Waveforms\nMono·Gray·Color"],
        ["dpi-lines",   "DPI:\nLine Pairs"],
        ["dpi-text",    "DPI:\nText Sizes"],
        ["grays",       "Grayscale\nDepth"],
        ["color-swatches","Color\nSwatches"],
        ["gradients",   "Gradients\n& Hue Wheel"],
        ["dither",      "Dithering"],
        ["photo",       "Photo\nFidelity"],
        ["newspaper",   "Newspaper\nTest"],
        ["checkers",    "Checker-\nboards"],
        ["text-matrix", "Text\nMatrix"],
        ["ghosting",    "Ghosting"],
        ["probe",       "Geometry\nProbe"],
        ["putimage",    "Canvas\nCaps"],
        ["gallery",     "Art\nGallery"],
        ["tone-ladder", "Saturation\nLadder"]
    ]

    Column {
        anchors.fill: parent
        anchors.margins: 24
        spacing: 18
        Text { text: "e-ink Playground — Test Battery"; font.pixelSize: 40; font.bold: true }
        Text { text: "Tap a test. Each has a ‹ TESTS button to return here."; font.pixelSize: 22; color: "#444" }

        Grid {
            id: grid
            width: parent.width
            columns: 3
            spacing: 16
            property real cellW: (width - (columns - 1) * spacing) / columns
            Repeater {
                model: root.tests
                Rectangle {
                    width: grid.cellW
                    height: 150
                    color: "#f0f0f0"
                    border.width: 3
                    border.color: "black"
                    Text {
                        anchors.centerIn: parent
                        horizontalAlignment: Text.AlignHCenter
                        text: modelData[1]
                        font.pixelSize: 30
                        font.bold: true
                    }
                    MouseArea { anchors.fill: parent; onClicked: Metrics.loadScene(modelData[0]) }
                }
            }
        }
    }
    Component.onCompleted: Metrics.logEvent("index", "loaded " + tests.length + " tests")
}
