// バーに置くポモドーロのアイコンと、その下に出るポップアップ
//   左クリック: 開始・停止・再開 / 右クリック: 終了
import QtQuick
import Quickshell

Item {
    id: icon
    required property Pomodoro timer
    required property var screen

    readonly property bool lit: timer.active && !timer.paused
    readonly property color color: lit ? timer.phase.color : "#928374"
    implicitWidth: content.implicitWidth
    implicitHeight: content.implicitHeight

    // 実は状態の色、ヘタは緑 (停止中は灰色)。ヘタの縁はバーの背景色で抜く
    function tomato(fruit, leaf) {
        const calyx = "M12 6.2C9.8 4.4 6.6 4.8 4.6 7.4C6.6 7.2 7.8 7.6 8.6 8.4C7.8 9.8 7.7 11.4 8.4 13.2"
            + "C10 12.4 11.2 11.2 12 9.6C12.8 11.2 14 12.4 15.6 13.2C16.3 11.4 16.2 9.8 15.4 8.4"
            + "C16.2 7.6 17.4 7.2 19.4 7.4C17.4 4.8 14.2 4.4 12 6.2Z"
        const stem = "M12 7C12 4.6 12.6 3 14 1.6"
        return "data:image/svg+xml," + encodeURIComponent(`<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">
            <path fill="${fruit}" d="M12 6.4C17.6 3.8 23 7.4 23 13.4C23 19.2 18.2 22.8 12 22.8C5.8 22.8 1 19.2 1 13.4C1 7.4 6.4 3.8 12 6.4Z"/>
            <path fill="#282828" stroke="#282828" stroke-width="2" d="${calyx}"/>
            <path fill="${leaf}" d="${calyx}"/>
            <path fill="none" stroke="${leaf}" stroke-width="2" stroke-linecap="round" d="${stem}"/>
        </svg>`)
    }

    Row {
        id: content
        spacing: 8
        Image {
            anchors.verticalCenter: parent.verticalCenter
            width: 20; height: 20
            sourceSize { width: 40; height: 40 }
            retainWhileLoading: true   // 色が変わるときにちらつかせない
            source: icon.tomato(icon.color, icon.lit ? "#98971a" : "#928374")
        }
        // 待機中も同じ桁数にして、バーの幅を変えない
        Text {
            text: icon.timer.active ? icon.timer.time : "--:--"
            color: icon.color
            font { family: "EAW CONSOLE"; pointSize: 14 }
        }
    }

    readonly property bool hovered: iconHover.hovered || (popup.visible && popupHover.hovered)
    onHoveredChanged: timer.popupHovered = hovered
    HoverHandler { id: iconHover }
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: event => event.button === Qt.RightButton ? icon.timer.stop() : icon.timer.toggle()
    }

    PopupWindow {
        id: popup
        visible: icon.timer.popupOpen && icon.timer.popupScreen === icon.screen
        anchor.item: icon
        anchor.edges: Edges.Bottom
        anchor.gravity: Edges.Bottom
        implicitWidth: row.implicitWidth + 32
        implicitHeight: row.implicitHeight + 20
        color: "transparent"

        Rectangle {
            anchors.fill: parent
            radius: 12
            color: "#282828"
            border { width: 2; color: icon.timer.phase.color }
            HoverHandler { id: popupHover }
            Row {
                id: row
                anchors.centerIn: parent
                spacing: 16
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: icon.timer.status
                    color: "#ebdbb2"
                    font { family: "Monospace"; pointSize: 14 }
                }
                Rectangle {
                    implicitWidth: label.implicitWidth + 20
                    implicitHeight: label.implicitHeight + 8
                    radius: 8
                    color: hover.hovered ? "#665c54" : "#504945"
                    HoverHandler { id: hover }
                    Text {
                        id: label
                        anchors.centerIn: parent
                        text: icon.timer.paused ? "再開" : "停止"
                        color: "#ebdbb2"
                        font { family: "Monospace"; pointSize: 14 }
                    }
                    MouseArea { anchors.fill: parent; onClicked: icon.timer.toggle() }
                }
            }
        }
    }
}
