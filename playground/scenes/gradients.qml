// Part of the PADD e-ink playground.
// Copyright (C) 2026 Brayden Toulouse.
//
// This program is free software; you can redistribute it and/or modify it
// under the terms of the GNU General Public License version 2 as published
// by the Free Software Foundation. There is NO WARRANTY. See
// ../LICENSES/GPL-2.0.txt and playground/README.md.
//
// Original work for this project; not derived from any upstream file.

// Gamut mapping: an HSV hue wheel (sectors + radial desaturation) and per-hue
// saturation ramps + a spectrum bar. Note where the rim stops gaining saturation
// (gamut ceiling) and which hues plateau early (green/blue expected). Color, static.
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
        Row {
            anchors.fill: parent
            anchors.margins: 16
            spacing: 20
            // hue wheel
            Canvas {
                width: Math.min(parent.height, parent.width * 0.42)
                height: width
                onPaint: {
                    var ctx = getContext("2d")
                    var cx = width / 2, cy = height / 2, R = Math.min(cx, cy) - 4
                    function hsv(h) {
                        var c = 1, x = c * (1 - Math.abs(((h / 60) % 2) - 1)), r, g, b
                        if (h < 60) { r = c; g = x; b = 0 } else if (h < 120) { r = x; g = c; b = 0 }
                        else if (h < 180) { r = 0; g = c; b = x } else if (h < 240) { r = 0; g = x; b = c }
                        else if (h < 300) { r = x; g = 0; b = c } else { r = c; g = 0; b = x }
                        return "rgb(" + Math.round(r*255) + "," + Math.round(g*255) + "," + Math.round(b*255) + ")"
                    }
                    ctx.fillStyle = "#fff"; ctx.fillRect(0, 0, width, height)
                    for (var h = 0; h < 360; h++) {
                        ctx.beginPath(); ctx.moveTo(cx, cy)
                        ctx.arc(cx, cy, R, (h - 0.5) * Math.PI / 180, (h + 1) * Math.PI / 180)
                        ctx.closePath(); ctx.fillStyle = hsv(h); ctx.fill()
                    }
                    var grd = ctx.createRadialGradient(cx, cy, 0, cx, cy, R)
                    grd.addColorStop(0, "rgba(255,255,255,1)")
                    grd.addColorStop(1, "rgba(255,255,255,0)")
                    ctx.beginPath(); ctx.arc(cx, cy, R, 0, 2 * Math.PI); ctx.fillStyle = grd; ctx.fill()
                }
            }
            // saturation ramps + spectrum
            Column {
                width: parent.width * 0.5
                spacing: 6
                Text { text: "Per-hue saturation ramps (0 → full)"; font.pixelSize: 20; font.bold: true }
                Repeater {
                    model: [0, 30, 60, 120, 180, 210, 240, 300]
                    Row {
                        width: parent.width; height: (root.height * 0.6) / 8
                        property int hue: modelData
                        Repeater {
                            model: 48
                            Rectangle { width: parent.width / 48; height: parent.height
                                color: Qt.hsva(parent.hue / 360, index / 47, 1, 1) }
                        }
                    }
                }
                Text { text: "Full spectrum:"; font.pixelSize: 18 }
                Rectangle {
                    width: parent.width; height: 60
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.00; color: "#FF0000" }
                        GradientStop { position: 0.17; color: "#FFFF00" }
                        GradientStop { position: 0.33; color: "#00FF00" }
                        GradientStop { position: 0.50; color: "#00FFFF" }
                        GradientStop { position: 0.67; color: "#0000FF" }
                        GradientStop { position: 0.83; color: "#FF00FF" }
                        GradientStop { position: 1.00; color: "#FF0000" }
                    }
                }
            }
        }
    }
    Rectangle { z: 99; x: root.width - 158; y: 8; width: 150; height: 48; color: "#e8e8e8"; border.width: 2
        Text { anchors.centerIn: parent; text: "‹ TESTS"; font.pixelSize: 24; font.bold: true }
        MouseArea { anchors.fill: parent; onClicked: Metrics.loadScene("index") } }
    Component.onCompleted: Metrics.logEvent("gradients", "loaded")
}
