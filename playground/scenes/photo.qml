// Part of the PADD e-ink playground.
// Copyright (C) 2026 Brayden Toulouse.
//
// This program is free software; you can redistribute it and/or modify it
// under the terms of the GNU General Public License version 2 as published
// by the Free Software Foundation. There is NO WARRANTY. See
// ../LICENSES/GPL-2.0.txt and playground/README.md.
//
// Original work for this project; not derived from any upstream file.

// Photographic fidelity (procedural, no asset). Radial hue spectrum, a skin-tone
// strip (where washed-out CMYW is most obvious), and a landscape composite
// (weak-hue blue sky + strong-hue warm ground + smooth ramps). Color, static.
// Expectation: like a good matte magazine print — darker white point, lower
// saturation than glossy photo paper, warmer.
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
            spacing: 0
            // radial hue spectrum
            Canvas {
                width: root.width; height: root.height * 0.42
                onPaint: {
                    var ctx = getContext("2d"), cx = width / 2, cy = height / 2, R = Math.min(cx, cy)
                    function hsv(h) {
                        var c = 1, x = c * (1 - Math.abs(((h / 60) % 2) - 1)), r, g, b
                        if (h < 60) { r=c; g=x; b=0 } else if (h < 120) { r=x; g=c; b=0 }
                        else if (h < 180) { r=0; g=c; b=x } else if (h < 240) { r=0; g=x; b=c }
                        else if (h < 300) { r=x; g=0; b=c } else { r=c; g=0; b=x }
                        return "rgb(" + Math.round(r*255) + "," + Math.round(g*255) + "," + Math.round(b*255) + ")"
                    }
                    ctx.fillStyle = "#fff"; ctx.fillRect(0, 0, width, height)
                    var g = ctx.createRadialGradient(cx, cy, 0, cx, cy, R)
                    for (var i = 0; i <= 12; i++) g.addColorStop(i / 12, hsv((i / 12) * 360))
                    ctx.fillStyle = g; ctx.fillRect(0, 0, width, height)
                    ctx.fillStyle = "#000"; ctx.font = "18px sans-serif"
                    ctx.fillText("radial hue spectrum", 10, 24)
                }
            }
            // skin strip
            Item {
                width: root.width; height: root.height * 0.22
                Rectangle {
                    anchors.fill: parent
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: "#FFE0BD" }
                        GradientStop { position: 0.25; color: "#F1C27D" }
                        GradientStop { position: 0.5; color: "#C68642" }
                        GradientStop { position: 0.75; color: "#8D5524" }
                        GradientStop { position: 1.0; color: "#5A3410" }
                    }
                }
                Text { anchors.top: parent.top; anchors.left: parent.left; anchors.margins: 8
                    text: "skin tones"; font.pixelSize: 18; color: "black"; style: Text.Outline; styleColor: "white" }
            }
            // landscape composite
            Item {
                width: root.width; height: root.height * 0.36
                Rectangle {
                    anchors.fill: parent
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: "#4A90D9" }
                        GradientStop { position: 0.55; color: "#B3D4F0" }
                        GradientStop { position: 0.56; color: "#E8C48A" }
                        GradientStop { position: 0.6; color: "#6B8E23" }
                        GradientStop { position: 1.0; color: "#3D5A16" }
                    }
                }
                Rectangle { width: 120; height: 120; radius: 60; color: "#FFF4C2"
                    x: parent.width * 0.72; y: parent.height * 0.1 }
                Text { anchors.bottom: parent.bottom; anchors.left: parent.left; anchors.margins: 8
                    text: "landscape (sky·sun·ground)"; font.pixelSize: 18; color: "white" }
            }
        }
    }
    Rectangle { z: 99; x: root.width - 158; y: 8; width: 150; height: 48; color: "#e8e8e8"; border.width: 2
        Text { anchors.centerIn: parent; text: "‹ TESTS"; font.pixelSize: 24; font.bold: true }
        MouseArea { anchors.fill: parent; onClicked: Metrics.loadScene("index") } }
    Component.onCompleted: Metrics.logEvent("photo", "loaded")
}
