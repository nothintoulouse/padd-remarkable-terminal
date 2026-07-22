// Part of the PADD e-ink playground.
// Copyright (C) 2026 Brayden Toulouse.
//
// This program is free software; you can redistribute it and/or modify it
// under the terms of the GNU General Public License version 2 as published
// by the Free Software Foundation. There is NO WARRANTY. See
// ../LICENSES/GPL-2.0.txt and playground/README.md.
//
// Original work for this project; not derived from any upstream file.

// REGRESSION CHECK — is QML Canvas putImageData still a silent no-op?
//
// Confirmed on-device 2026-07-09 (firmware 3.24.2.0, Qt 6.8.2): putImageData writes
// pixels into the canvas image but never marks the item dirty, so the e-ink panel is
// never told to update. It throws nothing and returns success. Its output appears ONLY
// if something else forces a refresh over the region (e.g. a ScreenModeItem applying
// its mode in the same scene) — which is exactly what made this bug take four probes
// to corner. markDirty() does NOT help. renderTarget/renderStrategy make no difference.
// fillRect and Rectangle are unaffected.
//
// This scene has NO ScreenModeItem, deliberately: nothing can mask the result.
//
//   EXPECTED TODAY:  circle only  (putImageData broken)
//   IF BOTH APPEAR:  putImageData was fixed by a firmware/Qt/literm change ->
//                    update LOG.md + docs/PLAYGROUND-API.md, and scenes may compute
//                    pixels on-device again instead of shipping a pre-rendered PNG.
import QtQuick
import Playground 1.0
Item {
    id: root
    anchors.fill: parent
    Rectangle { anchors.fill: parent; color: "white" }

    Column {
        anchors.centerIn: parent
        spacing: 22

        Text { text: "Canvas capability check"; font.pixelSize: 26; font.bold: true }
        Text { text: "expected: CIRCLE only. A triangle means putImageData got fixed."
               font.pixelSize: 16; color: "#555" }

        Row {
            spacing: 40

            Column {
                spacing: 6
                Text { text: "fillRect → circle"; font.pixelSize: 17; font.bold: true }
                Canvas {
                    width: 300; height: 300
                    onPaint: {
                        var ctx = getContext("2d")
                        ctx.fillStyle = "#ffffff"; ctx.fillRect(0, 0, 300, 300)
                        ctx.fillStyle = "#000000"
                        ctx.beginPath(); ctx.arc(150, 150, 130, 0, 2 * Math.PI); ctx.fill()
                        Metrics.logEvent("putimage", "fillRect circle drawn")
                    }
                }
            }

            Column {
                spacing: 6
                Text { text: "putImageData → triangle"; font.pixelSize: 17; font.bold: true }
                Canvas {
                    width: 300; height: 300
                    onPaint: {
                        try {
                            var ctx = getContext("2d")
                            var img = ctx.createImageData(300, 300)
                            var d = img.data
                            for (var y = 0; y < 300; y++)
                                for (var x = 0; x < 300; x++) {
                                    var i = (y * 300 + x) * 4
                                    var g = (x < y) ? 0 : 255
                                    d[i] = g; d[i+1] = g; d[i+2] = g; d[i+3] = 255
                                }
                            ctx.putImageData(img, 0, 0)
                            Metrics.logEvent("putimage", "putImageData returned ok (proves nothing — look at the panel)")
                        } catch (e) {
                            Metrics.logEvent("putimage", "EXC: " + e)
                        }
                    }
                }
            }
        }

        Text { text: "metrics.log says 'ok' either way — this test is EYES-ONLY."
               font.pixelSize: 15; color: "#c00000" }
    }

    Rectangle {
        z: 99; x: root.width - 150; y: 6; width: 144; height: 34
        color: "#e8e8e8"; border.width: 2
        Text { anchors.centerIn: parent; text: "‹ TESTS"; font.pixelSize: 19; font.bold: true }
        MouseArea { anchors.fill: parent; onClicked: Metrics.loadScene("index") }
    }
    Component.onCompleted: Metrics.logEvent("putimage", "loaded")
}
