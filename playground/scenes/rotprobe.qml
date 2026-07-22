// Part of the PADD e-ink playground.
// Copyright (C) 2026 Brayden Toulouse.
//
// This program is free software; you can redistribute it and/or modify it
// under the terms of the GNU General Public License version 2 as published
// by the Free Software Foundation. There is NO WARRANTY. See
// ../LICENSES/GPL-2.0.txt and playground/README.md.
//
// Original work for this project; not derived from any upstream file.

// Rotation geometry probe.
//
// Confirmed from metrics.log (2026-07-09, 8 rotations by the maintainer):
//   landscape  -> root = 1696x954   (correct)
//   portrait   -> root =  954x954   (WRONG: should be 954x1696)
//   Screen.orientation == 0 (Qt::PrimaryOrientation, i.e. unset) in EVERY state,
//   and Screen stays 954x1696 always.
// So the container hands back the width on un-rotate but keeps the landscape height.
// This is the known AppLoad gotcha: apps launch at a fixed portrait scaling and do not
// track the screen. Everything below the 954px line is dead panel in portrait.
//
// THE QUESTION THIS ANSWERS: if we ignore the parent and size ourselves to the true panel
// (954x1696), does Qt still paint below the parent's 954px bottom edge, or does the
// container clip us? Children may paint outside a parent's bounds unless clip==true.
//
// Read the panel:
//   * "BOTTOM BAND VISIBLE" in red at the very bottom  -> no clipping; the fix works.
//   * band absent (page ends at the grey CLIP LINE)    -> container clips; need another fix.
import QtQuick
import QtQuick.Window
import Playground 1.0
Item {
    id: root
    // Deliberately NOT anchors.fill: we size to the panel, not to the broken container.
    readonly property bool landscape: parent && parent.width >= 1300
    width: landscape ? 1696 : 954
    height: landscape ? 954 : 1696

    function report(tag) {
        Metrics.logEvent("rotprobe", tag
            + " parent=" + (parent ? parent.width + "x" + parent.height : "null")
            + " root=" + width + "x" + height
            + " Screen=" + Screen.width + "x" + Screen.height
            + " orient=" + Screen.orientation + "/" + Screen.primaryOrientation
            + " landscape=" + landscape)
    }
    Component.onCompleted: report("init")
    onLandscapeChanged: report("rotate")
    Connections {
        target: root.parent
        function onWidthChanged() { root.report("parentW") }
        function onHeightChanged() { root.report("parentH") }
    }

    Rectangle { anchors.fill: parent; color: "white" }

    Column {
        x: 20; y: 24; spacing: 8
        Text { text: "ROTATION PROBE"; font.pixelSize: 32; font.bold: true }
        Text { font.pixelSize: 18; font.family: "monospace"
               text: "parent : " + (root.parent ? root.parent.width + " x " + root.parent.height : "null") }
        Text { font.pixelSize: 18; font.family: "monospace"
               text: "root   : " + root.width + " x " + root.height }
        Text { font.pixelSize: 18; font.family: "monospace"
               text: "Screen : " + Screen.width + " x " + Screen.height }
        Text { font.pixelSize: 18; font.family: "monospace"
               text: "orient : " + Screen.orientation + " (primary " + Screen.primaryOrientation + ")" }
        Text { font.pixelSize: 18; font.family: "monospace"
               text: "mode   : " + (root.landscape ? "LANDSCAPE" : "PORTRAIT") }
        Text { width: 900; wrapMode: Text.Wrap; font.pixelSize: 16; color: "#555"
               text: "Rotate to landscape and back to portrait, then look at the very bottom "
                     + "of the panel. If the red band is there, children paint outside the "
                     + "container and the gallery can size itself to the real panel." }
    }

    // The container's bottom edge in the collapsed-portrait state.
    Rectangle {
        y: 954; width: root.width; height: 4; color: "#999"
        visible: !root.landscape
    }
    Text {
        y: 910; x: 20; visible: !root.landscape
        text: "▼ CLIP LINE (container claims height 954)"; font.pixelSize: 17; color: "#666"
    }

    // Below the clip line: only visible if the container does NOT clip its children.
    Rectangle {
        y: root.height - 90; width: root.width; height: 90; color: "#c4341f"
        visible: !root.landscape
        Text { anchors.centerIn: parent; text: "BOTTOM BAND VISIBLE — no clipping"
               color: "white"; font.pixelSize: 26; font.bold: true }
    }
    Rectangle {                                   // right edge marker for landscape
        x: root.width - 70; y: 0; width: 70; height: root.height; color: "#2e6e6b"
        Text { anchors.centerIn: parent; rotation: 90; text: "RIGHT EDGE"
               color: "white"; font.pixelSize: 20; font.bold: true }
    }

    Rectangle {
        z: 99; x: root.width - 150; y: 6; width: 144; height: 34
        color: "#e8e8e8"; border.width: 2
        Text { anchors.centerIn: parent; text: "‹ TESTS"; font.pixelSize: 19; font.bold: true }
        MouseArea { anchors.fill: parent; onClicked: Metrics.loadScene("index") }
    }
}
