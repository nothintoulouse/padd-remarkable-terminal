// Part of the PADD e-ink playground.
// Copyright (C) 2026 Brayden Toulouse.
//
// This program is free software; you can redistribute it and/or modify it
// under the terms of the GNU General Public License version 2 as published
// by the Free Software Foundation. There is NO WARRANTY. See
// ../LICENSES/GPL-2.0.txt and playground/README.md.
//
// Original work for this project; not derived from any upstream file.

// Art gallery, v3.
//
// Built by scripts/build-gallery.py + gen-eink-art.py. Each work ships four variants
// (portrait fit, landscape fit, 320px thumb, high-res detail) and gallery.json is read at
// runtime, so adding works never touches this file.
//
// ORIENTATION (device-verified 2026-07-09, metrics kind:"rotprobe"):
//   * Screen.orientation is ALWAYS 0 (Qt::PrimaryOrientation, i.e. unset) and Screen stays
//     954x1696 in every state. There is no accelerometer and no orientation signal.
//   * The container DOES resize, but in TWO STEPS — width first, then height. Mid-resize
//     it is momentarily square (954x954 / 1696x1696), so a `width > height` binding flips
//     wrong for one frame and re-sources the Image.
//   * Therefore orientation is derived from WIDTH ALONE, which settles first and is
//     unambiguous. Children are not clipped by the container (verified: a band drawn below
//     the parent's transient bottom edge still renders).
//
// ZOOM: dPR is 1, so a work shown at 954px wide cannot reveal more than 954px of detail.
// The detail variant (<=4000px) is shown in a Flickable at stepped scales: FIT -> 1:1 -> 2x.
// 1:1 is the honest maximum; 2x is nearest-neighbour magnification, not new detail.
//
// COLOR mode full-flashes the panel on every change (the Gallery 3 develop sequence).
//
//   view:  tap L/R third = prev/next · tap centre = caption · ☰ ROOMS · ▦ GRID · ⤢ ZOOM
//   grid:  tap a thumb to open it
//   zoom:  drag to pan · the button cycles FIT / 1:1 / 2x
import QtQuick
import QtQuick.Window
import xofm.libs.epaper
import Playground 1.0
Item {
    id: root
    anchors.fill: parent

    readonly property string dir: "file:///home/root/playground/assets/art/"

    // Width alone: the container's height lags a frame behind on rotation.
    readonly property bool landscape: width >= 1300

    property var manifest: null
    property var collections: []
    property var allWorks: []
    property var works: []
    property string room: ""
    property int idx: 0
    property bool showCaption: true
    property string mode: "view"          // view | rooms | grid | zoom

    // FIT | ONE | TWO — stepped, because anything past 1:1 is magnification, not detail.
    property string zoomStep: "FIT"

    readonly property var cur: works.length > 0 && idx < works.length ? works[idx] : null

    Rectangle { anchors.fill: parent; color: "white" }

    Component.onCompleted: {
        Metrics.logEvent("gallery", "start; screen=" + Screen.width + "x" + Screen.height
                         + " orientation=" + Screen.orientation
                         + " root=" + root.width + "x" + root.height)
        var txt = Metrics.readScene("/home/root/playground/assets/gallery.json")
        if (!txt || txt.length === 0) { Metrics.logEvent("gallery", "MISSING gallery.json"); return }
        try {
            manifest = JSON.parse(txt)
            collections = manifest.collections
            allWorks = manifest.works
            works = allWorks
            Metrics.logEvent("gallery", "loaded " + allWorks.length + " works in "
                             + collections.length + " collections")
        } catch (e) {
            Metrics.logEvent("gallery", "manifest parse error: " + e)
        }
    }

    onLandscapeChanged: Metrics.logEvent("gallery.rotate",
        "landscape=" + landscape + " root=" + width + "x" + height)

    function pick(w) {
        if (!w) return ""
        return root.dir + (root.landscape ? w.variants.landscape : w.variants.portrait).file
    }
    function thumb(w) { return w && w.variants.thumb ? root.dir + w.variants.thumb.file : "" }

    function go(delta) {
        if (works.length === 0) return
        idx = (idx + delta + works.length) % works.length
        Metrics.logEvent("gallery", "show " + cur.id + " (" + (idx + 1) + "/" + works.length + ")")
    }
    function enterRoom(id) {
        room = id
        works = id === "" ? allWorks : allWorks.filter(function (w) { return w.collection === id })
        idx = 0
        mode = "grid"                       // land in the contact sheet, not on one work
        Metrics.logEvent("gallery", "room " + (id || "all") + " -> " + works.length + " works")
    }
    function openAt(i) { idx = i; mode = "view"; Metrics.logEvent("gallery", "open " + cur.id) }

    // ------------------------------------------------------------------ the work
    ScreenModeItem {
        anchors.fill: parent
        mode: ScreenModeItem.Color
        visible: root.mode === "view" || root.mode === "zoom"

        Image {
            anchors.centerIn: parent
            visible: root.mode === "view" && root.cur !== null
            source: root.pick(root.cur)
            fillMode: Image.Pad
            smooth: false; mipmap: false; asynchronous: true; cache: false
            onStatusChanged: if (status === Image.Error)
                                 Metrics.logEvent("gallery", "IMAGE ERROR " + source)
        }

        Flickable {
            id: zoom
            anchors.fill: parent
            visible: root.mode === "zoom"
            clip: true
            contentWidth: Math.max(width, detail.width)
            contentHeight: Math.max(height, detail.height)
            boundsBehavior: Flickable.StopAtBounds

            Image {
                id: detail
                source: root.mode === "zoom" && root.cur && root.cur.variants.detail
                        ? root.dir + root.cur.variants.detail.file : ""
                asynchronous: true; cache: false
                // Never filter: at 1:1 there is nothing to gain, and at 2x we want honest
                // nearest-neighbour magnification rather than invented smoothness.
                smooth: false
                mipmap: false

                readonly property real fitScale: sourceSize.width > 0
                    ? Math.min(zoom.width / sourceSize.width, zoom.height / sourceSize.height) : 1
                readonly property real step: root.zoomStep === "FIT" ? fitScale
                                           : root.zoomStep === "ONE" ? 1.0 : 2.0
                width: sourceSize.width * step
                height: sourceSize.height * step

                onStatusChanged: if (status === Image.Ready)
                    Metrics.logEvent("gallery.zoom", root.cur.id + " " + sourceSize.width
                                     + "x" + sourceSize.height + " fit=" + fitScale.toFixed(3))
            }
        }
    }

    Text {
        anchors.centerIn: parent
        visible: root.mode === "zoom" && detail.status === Image.Loading
        text: "loading detail…"; font.pixelSize: 24; color: "#666"
    }

    Text {
        anchors.centerIn: parent
        visible: root.allWorks.length === 0
        horizontalAlignment: Text.AlignHCenter
        font.pixelSize: 24; font.bold: true; color: "#c00000"
        text: "no gallery.json on device\n\nrun:\n  python3 scripts/build-gallery.py\n  sh scripts/pg-sync-scenes.sh"
    }

    // ------------------------------------------------------------------ navigation
    Row {
        anchors.fill: parent
        visible: root.mode === "view"
        MouseArea { width: root.width / 3; height: root.height; onClicked: root.go(-1) }
        MouseArea { width: root.width / 3; height: root.height
                    onClicked: root.showCaption = !root.showCaption }
        MouseArea { width: root.width / 3; height: root.height; onClicked: root.go(1) }
    }

    // ------------------------------------------------------------------ caption
    Rectangle {
        visible: root.showCaption && root.cur !== null && root.mode === "view"
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: cap.height + 18
        color: "white"; border.width: 2; opacity: 0.96

        Column {
            id: cap
            anchors.centerIn: parent
            width: parent.width - 26
            spacing: 2
            Text { width: parent.width; elide: Text.ElideRight
                   text: root.cur ? root.cur.title : ""
                   font.pixelSize: 23; font.bold: true }
            Text { width: parent.width; elide: Text.ElideRight
                   text: root.cur ? (root.cur.artist + (root.cur.date ? " · " + root.cur.date : "")) : ""
                   font.pixelSize: 16; color: "#333" }
            Text { width: parent.width; elide: Text.ElideRight
                   text: root.cur ? "e-ink " + root.cur.score.score.toFixed(2) + " — " + root.cur.verdict : ""
                   font.pixelSize: 14; color: "#666" }
            Text { width: parent.width
                   text: root.cur ? (root.idx + 1) + " / " + root.works.length
                                    + (root.room ? "   ·   " + root.room : "   ·   all rooms") : ""
                   font.pixelSize: 13; color: "#888" }
        }
    }

    // ------------------------------------------------------------------ rooms
    Rectangle {
        anchors.fill: parent
        visible: root.mode === "rooms"
        color: "white"

        Flickable {
            anchors.fill: parent; anchors.margins: 16
            contentHeight: roomCol.height; clip: true

            Column {
                id: roomCol
                width: parent.width
                spacing: 10

                Text { text: "Rooms"; font.pixelSize: 34; font.bold: true }
                Text { width: roomCol.width; wrapMode: Text.Wrap; color: "#555"; font.pixelSize: 15
                       text: root.manifest ? root.allWorks.length + " works · "
                             + (root.manifest.stats.bytes / 1e9).toFixed(2) + " GB" : "" }

                Rectangle {
                    width: roomCol.width; height: 58; color: "#efefef"; border.width: 2
                    Text { anchors.centerIn: parent; text: "◆  All rooms (" + root.allWorks.length + ")"
                           font.pixelSize: 21; font.bold: true }
                    MouseArea { anchors.fill: parent; onClicked: root.enterRoom("") }
                }
                Repeater {
                    model: root.collections
                    Rectangle {
                        width: roomCol.width; height: rc.height + 16
                        color: "white"; border.width: 2
                        Column {
                            id: rc
                            anchors.centerIn: parent
                            width: parent.width - 20
                            spacing: 2
                            Text { text: modelData.name + "  (" + modelData.count + ")"
                                   font.pixelSize: 21; font.bold: true }
                            Text { width: rc.width; wrapMode: Text.Wrap
                                   text: modelData.why; font.pixelSize: 13; color: "#666" }
                        }
                        MouseArea { anchors.fill: parent; onClicked: root.enterRoom(modelData.id) }
                    }
                }
            }
        }
    }

    // ------------------------------------------------------------------ grid (contact sheet)
    Rectangle {
        anchors.fill: parent
        visible: root.mode === "grid"
        color: "white"

        GridView {
            id: grid
            anchors.fill: parent
            anchors.topMargin: 48
            anchors.margins: 8
            clip: true
            model: root.works
            cellWidth: Math.floor((width - 4) / (root.landscape ? 6 : 4))
            cellHeight: cellWidth + 26
            cacheBuffer: 800            // decode a screen ahead; thumbs are ~15KB each

            delegate: Item {
                width: grid.cellWidth
                height: grid.cellHeight
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 3
                    border.width: index === root.idx ? 3 : 1
                    border.color: index === root.idx ? "#c4341f" : "#bbb"
                    color: "white"

                    Image {
                        anchors.top: parent.top; anchors.topMargin: 3
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: parent.width - 10
                        height: parent.height - 28
                        source: root.thumb(modelData)
                        fillMode: Image.PreserveAspectFit
                        asynchronous: true
                        smooth: true       // thumbs are already resampled; keep them legible
                        cache: true
                    }
                    Text {
                        anchors.bottom: parent.bottom; anchors.bottomMargin: 3
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: parent.width - 8
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        text: modelData.title
                        font.pixelSize: 11; color: "#444"
                    }
                    MouseArea { anchors.fill: parent; onClicked: root.openAt(index) }
                }
            }
        }

        Text {
            x: 12; y: 14
            text: (root.room ? root.room : "all rooms") + " — " + root.works.length + " works · tap to open"
            font.pixelSize: 18; font.bold: true
        }
    }

    // ------------------------------------------------------------------ buttons
    Row {
        z: 99; x: 8; y: 6; spacing: 6
        visible: root.mode !== "zoom"

        Rectangle {
            width: 112; height: 34; color: "#e8e8e8"; border.width: 2
            Text { anchors.centerIn: parent; font.pixelSize: 16; font.bold: true
                   text: root.mode === "rooms" ? "✕ CLOSE" : "☰ ROOMS" }
            MouseArea { anchors.fill: parent
                        onClicked: root.mode = (root.mode === "rooms" ? "view" : "rooms") }
        }
        Rectangle {
            width: 104; height: 34; color: "#e8e8e8"; border.width: 2
            visible: root.works.length > 0
            Text { anchors.centerIn: parent; font.pixelSize: 16; font.bold: true
                   text: root.mode === "grid" ? "✕ CLOSE" : "▦ GRID" }
            MouseArea { anchors.fill: parent
                        onClicked: root.mode = (root.mode === "grid" ? "view" : "grid") }
        }
        Rectangle {
            width: 104; height: 34; color: "#e8e8e8"; border.width: 2
            visible: root.mode === "view" && root.cur && root.cur.variants.detail
            Text { anchors.centerIn: parent; text: "⤢ ZOOM"; font.pixelSize: 16; font.bold: true }
            MouseArea { anchors.fill: parent
                        onClicked: { root.zoomStep = "FIT"; root.mode = "zoom"
                                     Metrics.logEvent("gallery", "zoom " + root.cur.id) } }
        }
    }

    Row {
        z: 99; x: 8; y: 6; spacing: 6
        visible: root.mode === "zoom"
        Rectangle {
            width: 104; height: 34; color: "#e8e8e8"; border.width: 2
            Text { anchors.centerIn: parent; text: "✕ ZOOM"; font.pixelSize: 16; font.bold: true }
            MouseArea { anchors.fill: parent; onClicked: root.mode = "view" }
        }
        Rectangle {
            width: 150; height: 34; color: "#e8e8e8"; border.width: 2
            Text { anchors.centerIn: parent; font.pixelSize: 15; font.bold: true
                   text: root.zoomStep === "FIT" ? "FIT → 1:1"
                       : root.zoomStep === "ONE" ? "1:1 → 2×" : "2× → FIT" }
            MouseArea {
                anchors.fill: parent
                onClicked: {
                    root.zoomStep = root.zoomStep === "FIT" ? "ONE"
                                  : root.zoomStep === "ONE" ? "TWO" : "FIT"
                    // centre the view on the same point rather than snapping to a corner
                    zoom.returnToBounds()
                    Metrics.logEvent("gallery.zoom", "step " + root.zoomStep)
                }
            }
        }
        Rectangle {
            width: 128; height: 34; color: "white"; border.width: 2
            Text { anchors.centerIn: parent; font.pixelSize: 14; color: "#555"
                   text: root.zoomStep === "ONE" ? "1:1 · true detail"
                       : root.zoomStep === "TWO" ? "2× · magnified" : "fit to panel" }
        }
    }

    Rectangle {
        z: 99; x: root.width - 150; y: 6; width: 144; height: 34
        color: "#e8e8e8"; border.width: 2
        Text { anchors.centerIn: parent; text: "‹ TESTS"; font.pixelSize: 19; font.bold: true }
        MouseArea { anchors.fill: parent; onClicked: Metrics.loadScene("index") }
    }
}
