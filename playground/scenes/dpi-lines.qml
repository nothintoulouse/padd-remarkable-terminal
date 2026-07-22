// Part of the PADD e-ink playground.
// Copyright (C) 2026 Brayden Toulouse.
//
// This program is free software; you can redistribute it and/or modify it
// under the terms of the GNU General Public License version 2 as published
// by the Free Software Foundation. There is NO WARRANTY. See
// ../LICENSES/GPL-2.0.txt and playground/README.md.
//
// Original work for this project; not derived from any upstream file.

// DPI / spatial-resolution: line-pair ramps. Vertical bars (top) probe horizontal
// resolution; horizontal bars (bottom) probe vertical resolution. Bar widths
// 1,2,3,4,6,8 px. 1px = Nyquist (expect merge to gray/moiré). Mono waveform for
// the crispest black/white. Static.
import QtQuick
import xofm.libs.epaper
import Playground 1.0
Item {
    id: root
    anchors.fill: parent
    Rectangle { anchors.fill: parent; color: "white" }
    ScreenModeItem {
        anchors.fill: parent
        mode: ScreenModeItem.Mono
        Canvas {
            anchors.fill: parent
            onPaint: {
                var ctx = getContext("2d")
                ctx.fillStyle = "#ffffff"; ctx.fillRect(0, 0, width, height)
                ctx.fillStyle = "#000000"; ctx.font = "16px sans-serif"
                var ws = [1, 2, 3, 4, 6, 8]
                var rows = ws.length
                var half = height / 2
                var sh = half / rows
                // vertical bars -> horizontal resolution (top half)
                for (var r = 0; r < rows; r++) {
                    var w = ws[r], y0 = r * sh
                    for (var x = 110; x < width; x += 2 * w) ctx.fillRect(x, y0 + 2, w, sh - 6)
                    ctx.fillText(w + "px", 8, y0 + sh / 2)
                }
                // horizontal bars -> vertical resolution (bottom half)
                for (var k = 0; k < rows; k++) {
                    var w2 = ws[k], yb = half + k * sh
                    for (var y = yb + 2; y < yb + sh - 4; y += 2 * w2) ctx.fillRect(110, y, width - 120, w2)
                    ctx.fillText(w2 + "px", 8, yb + sh / 2)
                }
                ctx.font = "17px sans-serif"
                ctx.fillText("TOP: vertical bars = horizontal res   BOTTOM: horizontal bars = vertical res   (1px=Nyquist)", 110, height - 8)
            }
        }
    }
    Rectangle { z: 99; x: root.width - 158; y: 8; width: 150; height: 48; color: "#e8e8e8"; border.width: 2
        Text { anchors.centerIn: parent; text: "‹ TESTS"; font.pixelSize: 24; font.bold: true }
        MouseArea { anchors.fill: parent; onClicked: Metrics.loadScene("index") } }
    Component.onCompleted: Metrics.logEvent("dpi-lines", "loaded")
}
