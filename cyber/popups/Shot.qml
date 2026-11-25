// The capture just saved, top right, like macOS's floating screenshot thumbnail: a bigger picture
// of the screenshot (or a still of the recording) that you can
//   drag   into a folder (GNOME Files), a web page (to upload it), a chat, ... : it is offered as
//          the file itself (text/uri-list), so the target copies or uploads it;
//   click  to open it in Quick Look (popups/QuickLook.qml, through scripts/previewer.py);
//   right-click or x  to put it away.
// It leaves by itself after a few seconds; not while the pointer is on it. services/Grab.qml holds
// what it shows (Grab.saved); services/Notifs.qml fills that from the "saved" notification of
// scripts/capture.sh and scripts/record.sh. Yellow = screenshot, red = recording, as in the
// capture menu. Glitches in and out only.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import qs
import qs.components
import qs.services

PanelWindow {
    id: win
    property var item: null                    // what shows (kept while it glitches out)
    readonly property bool up: Grab.saved !== null
    readonly property bool video: item?.video ?? false
    readonly property color accent: video ? Theme.red : Theme.yellow
    readonly property string path: item?.path ?? ""
    readonly property string url: path ? "file://" + path.split("/").map(encodeURIComponent).join("/") : ""
    readonly property string name: path.slice(path.lastIndexOf("/") + 1)
    property bool dragging: false
    readonly property int stayMs: 7000

    Connections {
        target: Grab
        function onSavedChanged() {
            if (!Grab.saved) return
            win.item = Grab.saved
            win.dragImage = ""
            life.restart()
        }
    }
    // leaves by itself; the time starts again when the pointer leaves it
    Timer {
        id: life
        interval: win.stayMs
        running: win.up && !area.containsMouse && !win.dragging && !closeArea.containsMouse
        onTriggered: Grab.dismissSaved()
    }

    visible: up || fx.busy
    screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
    anchors { top: true; right: true }
    margins { top: 8; right: 10 }
    exclusiveZone: 0
    implicitWidth: card.width
    implicitHeight: card.height
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "cyber:shot"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    // ---- size: the picture fits in maxW x maxH, keeping its shape
    readonly property int pad: 14
    readonly property real maxW: 420
    readonly property real maxH: 260
    readonly property real ratio: pic.status === Image.Ready && pic.implicitHeight > 0 ? pic.implicitWidth / pic.implicitHeight : 16 / 9
    readonly property real picW: ratio >= maxW / maxH ? maxW : Math.round(maxH * ratio)
    readonly property real picH: Math.round(picW / ratio)

    function open() {
        if (!url) return
        showFile.command = ["gdbus", "call", "--session", "--dest", "org.gnome.NautilusPreviewer",
                            "--object-path", "/org/gnome/NautilusPreviewer",
                            "--method", "org.gnome.NautilusPreviewer2.ShowFile", url, "", "false", ""]
        showFile.running = true
        Grab.dismissSaved()
    }
    Process { id: showFile }

    // the picture under the pointer while dragging: a small copy of the thumbnail
    property string dragImage: ""
    function prepareDragImage() {
        if (dragImage || pic.status !== Image.Ready) return
        const seq = item?.seq
        picBox.grabToImage(r => { if (item?.seq === seq) dragImage = r.url }, Qt.size(Math.round(picW * 0.5), Math.round(picH * 0.5)))
    }

    Glitch {
        id: fx
        width: card.width
        height: card.height
        active: win.up
        speed: 1.3

        Frame {
            id: card
            width: Math.max(win.picW, 300) + 2 * win.pad
            height: head.height + win.picH + foot.height + 2 * win.pad + 16
            fill: Theme.glassHi
            stroke: Theme.alpha(win.accent, 0.75)
            cutTopLeft: true; cutTopRight: false; cutBottomRight: true; cutBottomLeft: false

            Rectangle { width: 3; height: parent.height - 24; y: 12; color: win.accent }

            // ---- head: what it is, and x
            Item {
                id: head
                x: win.pad; y: win.pad - 2
                width: parent.width - 2 * win.pad
                height: 18
                HudText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: win.video ? "RECORDING // SAVED" : "SCREENSHOT // SAVED"
                    font.pixelSize: 11
                    font.letterSpacing: 1.6
                    color: win.accent
                }
                Icon {
                    id: closeIcon
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    name: "close"
                    size: 16
                    color: closeArea.containsMouse ? win.accent : Theme.dim
                    MouseArea {
                        id: closeArea
                        anchors.fill: parent
                        anchors.margins: -6
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Grab.dismissSaved()
                    }
                }
            }

            // ---- the picture
            Item {
                id: picBox
                x: win.pad + Math.round((card.width - 2 * win.pad - win.picW) / 2)
                y: head.y + head.height + 8
                width: win.picW
                height: win.picH
                Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.35) }
                Image {
                    id: pic
                    anchors.fill: parent
                    source: win.item?.thumb ? "file://" + win.item.thumb.split("/").map(encodeURIComponent).join("/") : ""
                    sourceSize.width: 960
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                    cache: false
                    smooth: true
                    mipmap: true
                }
                Icon {     // a recording without a still
                    anchors.centerIn: parent
                    visible: pic.status !== Image.Ready
                    name: win.video ? "movie" : "image"
                    size: 40
                    color: Theme.alpha(win.accent, 0.6)
                }
                // a recording: a play mark and its length
                Rectangle {
                    visible: win.video && pic.status === Image.Ready
                    anchors.centerIn: parent
                    width: 54; height: 54; radius: 27
                    color: Qt.rgba(0, 0, 0, 0.55)
                    border.color: Theme.alpha(win.accent, 0.9)
                    border.width: 1.5
                    Icon { anchors.centerIn: parent; anchors.horizontalCenterOffset: 2; name: "play_arrow"; size: 32; color: win.accent }
                }
                Rectangle { anchors.fill: parent; color: "transparent"; border.color: Theme.alpha(win.accent, area.containsMouse ? 0.9 : 0.35); border.width: 1 }
            }

            // ---- foot: name, size, what you can do
            Column {
                id: foot
                x: win.pad + 6
                y: picBox.y + picBox.height + 8
                width: parent.width - 2 * win.pad - 6
                spacing: 3
                Text {
                    width: parent.width
                    text: win.name
                    font.family: Theme.mono
                    font.pixelSize: 12
                    color: Theme.fg
                    elide: Text.ElideMiddle
                }
                HudText {
                    width: parent.width
                    text: [win.item?.info ?? "", win.item?.bytes ? Preview.sizeText(win.item.bytes) : ""].filter(t => t).join(" · ")
                    font.pixelSize: 10
                    color: Theme.dim
                    elide: Text.ElideRight
                }
                HudText {
                    width: parent.width
                    topPadding: 2
                    text: "DRAG TO DROP · CLICK TO OPEN"
                    font.pixelSize: 10
                    color: Theme.alpha(win.accent, 0.8)
                    elide: Text.ElideRight
                }
            }

            // ---- drag it out / click it / right-click it (all of the card but x)
            Item {
                id: dragSource
                Drag.dragType: Drag.Automatic
                Drag.supportedActions: Qt.CopyAction
                Drag.mimeData: ({ "text/uri-list": win.url + "\r\n" })
                Drag.imageSource: win.dragImage
                Drag.hotSpot.x: Math.round(win.picW * 0.25)
                Drag.hotSpot.y: Math.round(win.picH * 0.25)
                Drag.onDragFinished: dropAction => {
                    win.dragging = false
                    if (dropAction !== Qt.IgnoreAction) Grab.dismissSaved()      // dropped somewhere: done, as on a Mac
                }
            }
            MouseArea {
                id: area
                anchors.fill: parent
                anchors.topMargin: head.y + head.height
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: win.dragging ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                property point at
                property bool moved: false
                onContainsMouseChanged: if (containsMouse) win.prepareDragImage()
                onPressed: m => { at = Qt.point(m.x, m.y); moved = false; win.prepareDragImage() }
                onPositionChanged: m => {
                    if (!pressed || moved || !(pressedButtons & Qt.LeftButton)) return
                    if (Math.hypot(m.x - at.x, m.y - at.y) < 6) return
                    moved = true
                    win.dragging = true
                    dragSource.Drag.active = true
                }
                onReleased: m => {
                    if (moved) { dragSource.Drag.active = false; return }
                    if (m.button === Qt.RightButton) Grab.dismissSaved()
                    else win.open()
                }
                onCanceled: if (moved) dragSource.Drag.active = false
            }
        }
    }
}
