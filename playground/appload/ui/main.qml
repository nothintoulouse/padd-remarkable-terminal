// Part of the PADD e-ink playground.
// Copyright (C) 2026 Brayden Toulouse.
//
// This program is free software; you can redistribute it and/or modify it
// under the terms of the GNU General Public License version 2 as published
// by the Free Software Foundation. There is NO WARRANTY. See
// ../LICENSES/GPL-2.0.txt and playground/README.md.
//
// Original work for this project; not derived from any upstream file.

import QtQuick 2.5
Rectangle {
    id: root
    anchors.fill: parent
    signal close
    function unloading() {}
    function gainedFocus() {}

    Loader { anchors.fill: parent; source: "qrc:///playground/qml/Main.qml" }

    // AppLoad gives no back gesture (literm issue #10) — provide an explicit exit.
    Rectangle {
        anchors { top: parent.top; right: parent.right }
        width: 72; height: 72
        color: "#33000000"; border.width: 1
        Text { anchors.centerIn: parent; text: "✕"; font.pixelSize: 40 }
        MouseArea { anchors.fill: parent; onClicked: root.close() }
    }
}
