import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

PanelWindow {
    id: overview
    screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "workspace-overview"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    color: "#ed@base@"

    readonly property var spaces: Hyprland.workspaces.values
        .filter(s => !s.name.startsWith("special"))
        .sort((a, b) => {
            const x = Number(a.name), y = Number(b.name)
            if (isNaN(x) && isNaN(y)) return a.name.localeCompare(b.name)
            return isNaN(x) ? 1 : isNaN(y) ? -1 : x - y
        })
    readonly property int maxRows: Math.max(1, Math.floor((height - 104) / 132))
    readonly property int columns: Math.max(1, Math.min(5, spaces.length,
        Math.max(Math.ceil(spaces.length / maxRows), Math.floor(width / 220))))
    readonly property int rows: Math.max(1, Math.ceil(spaces.length / columns))
    readonly property int gap: @gap@ * 2
    readonly property int tileWidth: Math.floor(Math.min(340, (width * 0.92 - gap * (columns - 1)) / columns))
    readonly property int tileHeight: Math.floor(Math.min(tileWidth * 0.72, (height * 0.92 - 104 - gap * (rows - 1)) / rows))
    property int selected: Math.max(0, spaces.indexOf(Hyprland.focusedWorkspace))

    Component.onCompleted: Hyprland.refreshToplevels()

    function choose(space, client) {
        if (!space) return
        if (client?.lastIpcObject.address)
            Hyprland.dispatch("focuswindow address:" + client.lastIpcObject.address)
        else
            space.activate()
        Qt.quit()
    }

    component Caption: Text {
        font.family: "@font@"
        font.pixelSize: 14
        color: "#@text@"
        textFormat: Text.PlainText
        elide: Text.ElideRight
    }

    MouseArea {
        anchors.fill: parent
        onClicked: Qt.quit()
        focus: true
        Keys.onPressed: event => {
            const n = overview.spaces.length
            if (event.key === Qt.Key_Escape || (event.key === Qt.Key_A && event.modifiers & Qt.MetaModifier))
                Qt.quit()
            else if (event.key === Qt.Key_Enter || event.key === Qt.Key_Return)
                overview.choose(overview.spaces[overview.selected])
            else if (event.key >= Qt.Key_1 && event.key <= Qt.Key_9)
                overview.choose(overview.spaces.find(s => s.name === String(event.key - Qt.Key_0)))
            else if (n > 0) {
                const steps = { [Qt.Key_Left]: -1, [Qt.Key_Right]: 1, [Qt.Key_Tab]: 1,
                    [Qt.Key_Backtab]: -1, [Qt.Key_Up]: -overview.columns, [Qt.Key_Down]: overview.columns }
                if (steps[event.key] === undefined) return
                overview.selected = (overview.selected + steps[event.key] + n) % n
            }
            event.accepted = true
        }
    }

    Column {
        anchors.centerIn: parent
        spacing: 20
        Item {
            width: tiles.width
            height: 36
            Caption {
                text: "Workspaces"
                font.pixelSize: 26
                font.weight: Font.DemiBold
                anchors.verticalCenter: parent.verticalCenter
            }
            Caption {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                color: "#@muted@"
                text: "Select a window or workspace"
            }
        }
        Grid {
            id: tiles
            columns: overview.columns
            spacing: overview.gap
            Repeater {
                model: overview.spaces
                delegate: Rectangle {
                    id: tile
                    required property var modelData
                    required property int index
                    readonly property var clients: modelData.toplevels.values.filter(t =>
                        t.lastIpcObject.mapped && !t.lastIpcObject.hidden)
                    readonly property bool current: modelData === Hyprland.focusedWorkspace
                    readonly property bool selected: index === overview.selected
                    width: overview.tileWidth
                    height: overview.tileHeight
                    radius: @radius@
                    color: hover.hovered ? "#@hover@" : clients.length ? "#@raised@" : "#@surface@"
                    border.width: selected || hover.hovered ? 2 : 1
                    border.color: hover.hovered ? "#@blue@" : selected ? "#@mint@" : "#@line@"
                    Behavior on color { ColorAnimation { duration: @motion@ } }
                    HoverHandler { id: hover }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: overview.choose(tile.modelData)
                    }
                    Caption {
                        id: badge
                        x: 15; y: 10
                        text: tile.modelData.name
                        font.pixelSize: 16
                        font.weight: Font.Bold
                        color: tile.current ? "#@mint@" : "#@text@"
                    }
                    Caption {
                        anchors.left: badge.right
                        anchors.leftMargin: 10
                        anchors.right: parent.right
                        anchors.rightMargin: 26
                        anchors.verticalCenter: badge.verticalCenter
                        font.pixelSize: 12
                        color: "#@muted@"
                        text: tile.clients.length === 1 ? tile.appName(tile.clients[0]) :
                              tile.clients.length ? tile.clients.length + " windows" : ""
                    }
                    Rectangle {
                        visible: tile.current
                        anchors.right: parent.right
                        anchors.rightMargin: 15
                        anchors.verticalCenter: badge.verticalCenter
                        width: 7; height: 7; radius: 4
                        color: "#@mint@"
                    }
                    Caption {
                        anchors.centerIn: parent
                        visible: !tile.clients.length
                        color: "#@muted@"
                        opacity: 0.65
                        text: "Empty"
                    }
                    function appName(client) {
                        const name = (client.lastIpcObject["class"] || client.wayland?.appId || "Window").split(".").pop()
                        return name.charAt(0).toUpperCase() + name.slice(1)
                    }

                    // Give overlapping and floating windows separate targets.
                    Item {
                        id: previews
                        anchors.fill: parent
                        anchors.margins: 10
                        anchors.topMargin: 38
                        readonly property int cols: Math.max(1, Math.ceil(Math.sqrt(tile.clients.length)))
                        readonly property int rows: Math.max(1, Math.ceil(tile.clients.length / cols))
                        Repeater {
                            model: tile.clients
                            delegate: Rectangle {
                                id: cell
                                required property var modelData
                                required property int index
                                readonly property var info: modelData.lastIpcObject
                                readonly property bool privateWindow: /1password|polkit|pinentry|keepass/i.test(
                                    [info["class"], info.initialClass, modelData.wayland?.appId].join(" "))
                                width: (previews.width + 6) / previews.cols - 6
                                height: (previews.height + 6) / previews.rows - 6
                                x: (index % previews.cols) * (width + 6)
                                y: Math.floor(index / previews.cols) * (height + 6)
                                color: "#@base@"
                                radius: @smallRadius@
                                ScreencopyView {
                                    id: liveView
                                    anchors.centerIn: parent
                                    captureSource: cell.privateWindow ? null : cell.modelData.wayland
                                    visible: !cell.privateWindow
                                    live: true
                                    paintCursor: false
                                    constraintSize: Qt.size(Math.max(1, cell.width - 8), Math.max(1, cell.height - 8))
                                }
                                Caption {
                                    anchors.centerIn: parent
                                    width: parent.width - 12
                                    horizontalAlignment: Text.AlignHCenter
                                    visible: !liveView.hasContent
                                    color: "#@muted@"
                                    text: cell.privateWindow ? "Private window" : tile.appName(cell.modelData)
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    hoverEnabled: true
                                    onClicked: overview.choose(tile.modelData, cell.modelData)
                                    Rectangle {
                                        anchors.fill: parent
                                        color: "transparent"
                                        radius: @smallRadius@
                                        border.width: 2
                                        border.color: "#@blue@"
                                        visible: parent.containsMouse && tile.clients.length > 1
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        Caption {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "Arrow keys to navigate     ·     Enter to open     ·     1–9 to switch     ·     Esc to close"
            color: "#@muted@"
            font.pixelSize: 13
        }
    }
}
