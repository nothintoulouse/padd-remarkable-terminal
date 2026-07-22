// Part of the PADD e-ink playground.
// Copyright (C) 2026 Brayden Toulouse.
//
// This program is free software; you can redistribute it and/or modify it
// under the terms of the GNU General Public License version 2 as published
// by the Free Software Foundation. There is NO WARRANTY. See
// ../LICENSES/GPL-2.0.txt and playground/README.md.
//
// Original work for this project; not derived from any upstream file.

// Dithering: the SAME top-to-bottom gray gradient quantized to 4 levels three ways —
// flat (hard banding), ordered Bayer 4×4 (stable cross-hatch), Floyd–Steinberg error
// diffusion (smoothest). Compare at ~40cm.
//
// The pixels are generated OFFLINE by scripts/gen-dither-png.py and shipped as
// assets/dither.png. They are NOT computed here, for two reasons (LOG.md 2026-07-09):
//   1. QML Canvas putImageData is a silent no-op on this device — it returns success,
//      throws nothing, and never marks the item dirty, so the panel never updates.
//      This scene rendered BLANK from the day it was written and smoke called it PASS.
//   2. The per-pixel JS version took 3.5s on the render thread, freezing input.
// An Image of a pre-rendered PNG is exact, instant, and uses no broken API.
//
// Design rule still applies: static end-state only, no free-running animation.
import QtQuick
import xofm.libs.epaper
import Playground 1.0
Item {
    id: root
    anchors.fill: parent
    Rectangle { anchors.fill: parent; color: "white" }

    ScreenModeItem {
        anchors.fill: parent
        mode: ScreenModeItem.FastGrayscale

        Row {
            id: labels
            width: parent.width
            height: 40
            Repeater {
                model: ["FLAT (4 levels)", "BAYER 4×4", "FLOYD–STEINBERG"]
                Text {
                    width: labels.width / 3; height: 40; text: modelData
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    font.pixelSize: 22; font.bold: true
                }
            }
        }

        Image {
            id: img
            anchors.top: labels.bottom
            anchors.horizontalCenter: parent.horizontalCenter
            source: "file:///home/root/playground/assets/dither.png"
            // 1 image px == 1 panel px (devicePixelRatio is 1 — see probe.qml).
            // Never let Qt scale this: interpolation would destroy the dither pattern.
            smooth: false
            mipmap: false
            cache: false
            onStatusChanged: {
                if (status === Image.Ready)
                    Metrics.logEvent("dither", "image ready " + sourceSize.width + "x" + sourceSize.height)
                else if (status === Image.Error)
                    Metrics.logEvent("dither", "IMAGE ERROR — is assets/dither.png deployed?")
            }
        }

        // visible marker if the asset is missing, so a blank panel is never ambiguous again
        Text {
            anchors.centerIn: parent
            visible: img.status !== Image.Ready
            text: img.status === Image.Error
                  ? "dither.png MISSING\nrun scripts/pg-sync-scenes.sh"
                  : "loading dither.png…"
            horizontalAlignment: Text.AlignHCenter
            font.pixelSize: 28; font.bold: true; color: "#c00000"
        }
    }

    Rectangle {
        z: 99; x: root.width - 158; y: 8; width: 150; height: 48
        color: "#e8e8e8"; border.width: 2
        Text { anchors.centerIn: parent; text: "‹ TESTS"; font.pixelSize: 24; font.bold: true }
        MouseArea { anchors.fill: parent; onClicked: Metrics.loadScene("index") }
    }
    Component.onCompleted: Metrics.logEvent("dither", "loaded (png)")
}
