// 通知の受信とポップアップ (dunst 相当の試作。緊急度の色と操作は dunstrc から引き継いだ)
//   左クリック: 閉じる / 中クリック: 通知の操作を実行して閉じる / 右クリック: すべて閉じる
// 端末から: qs ipc call notifications togglePause / closeAll
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Notifications
import Quickshell.Wayland

Scope {
    id: root

    readonly property int maxPopups: 5
    readonly property int maxHistory: 20

    // color は枠と履歴の印の色。timeout は秒で、0 は自動で閉じない
    function style(urgency) {
        if (urgency === NotificationUrgency.Critical) return { color: "#fabd2f", timeout: 0 }
        if (urgency === NotificationUrgency.Low) return { color: "#8ec07c", timeout: 10 }
        return { color: "#83a598", timeout: 15 }
    }

    // 一時停止中はポップアップを出さず、履歴にだけ残す
    property alias paused: store.paused
    // 新しい順。{ id, app, summary, body, urgency, time (ミリ秒), count }
    readonly property var history: JSON.parse(store.json)
    // 新しい順に並べた表示中の通知
    readonly property var popups: [...server.trackedNotifications.values].reverse()

    // メモリ上だけに持つ。設定の再読み込みでは引き継ぐ
    PersistentProperties {
        id: store
        reloadableId: "notifications"
        property bool paused: false
        property string json: "[]"
    }

    // 本文の <img> は外部の画像を読みに行けるので取り除く
    function bodyText(body) {
        return body.replace(/<img\b[^>]*>?/gi, "").trim().replace(/\n/g, "<br>")
    }
    function same(a, b) {
        return a.app === b.app && a.summary === b.summary && a.body === b.body && a.urgency === b.urgency
    }
    function entry(n) {
        return { id: n.id, app: n.appName, summary: n.summary, body: n.body, urgency: n.urgency, time: Date.now(), count: 1 }
    }
    // 同じ内容の通知は 1 件にまとめて回数を数える
    function record(n) {
        const e = entry(n)
        const old = history.find(h => same(h, e))
        if (old) e.count = old.count + 1
        store.json = JSON.stringify([e, ...history.filter(h => h !== old)].slice(0, maxHistory))
    }
    // 送り手が表示中の通知を書き換えたとき
    function update(n) {
        store.json = JSON.stringify(history.map(h => h.id === n.id ? Object.assign(entry(n), { count: h.count }) : h))
    }
    function count(n) { return history.find(h => h.id === n.id)?.count ?? 1 }
    function clearHistory() { store.json = "[]" }
    function closeAll() { for (const n of popups) n.dismiss() }
    function togglePause() {
        paused = !paused
        if (paused) closeAll()
    }
    function activate(n) {
        const action = n.actions.find(a => a.identifier === "default") ?? n.actions[0]
        if (action) invoke(n, action)
        else n.dismiss()
    }
    // resident でない通知は invoke() だけで閉じる
    function invoke(n, action) {
        const resident = n.resident
        action.invoke()
        if (resident) n.dismiss()
    }

    IpcHandler {
        target: "notifications"
        function togglePause(): string { root.togglePause(); return root.paused ? "paused" : "running" }
        function closeAll(): void { root.closeAll() }
    }

    NotificationServer {
        id: server
        bodyMarkupSupported: true
        actionsSupported: true
        imageSupported: true
        onNotification: n => {
            // 設定の再読み込みで引き継いだ通知は、履歴にはもう入っている
            if (n.lastGeneration) { n.tracked = true; return }
            const repeated = root.popups.filter(p => root.same(root.entry(p), root.entry(n)))
            root.record(n)
            if (root.paused) return
            for (const p of repeated) p.dismiss()
            if (!window.visible) {
                window.screen = Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
            }
            n.tracked = true
        }
    }

    // 離席中 (2 分間操作なし) は時間切れにしない
    IdleMonitor { id: idle; timeout: 120 }

    PanelWindow {
        id: window
        visible: root.popups.length > 0
        anchors { top: true; right: true }
        margins { top: 10; right: 5 }
        implicitWidth: 320
        implicitHeight: Math.max(1, column.implicitHeight)
        exclusiveZone: 0
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "notifications"

        Column {
            id: column
            width: parent.width
            spacing: 8
            move: Transition { NumberAnimation { property: "y"; duration: 250; easing.type: Easing.OutQuint } }

            Repeater {
                model: ScriptModel { values: root.popups }
                Rectangle {
                    id: popup
                    required property Notification modelData
                    required property int index
                    readonly property var style: root.style(modelData.urgency)
                    readonly property string content: modelData.summary + "\n" + modelData.body
                    // 送り手の指定 (ミリ秒。負なら指定なし) を優先する
                    readonly property real timeout: modelData.expireTimeout >= 0
                        ? modelData.expireTimeout : style.timeout * 1000

                    visible: index < root.maxPopups
                    width: column.width
                    implicitHeight: row.implicitHeight + 24
                    radius: 12
                    color: "#282828"
                    border { width: 2; color: style.color }

                    // Hyprland のウィンドウの popin のように現れる
                    NumberAnimation on opacity { from: 0; to: 1; duration: 200 }
                    NumberAnimation on scale { from: 0.85; to: 1; duration: 250; easing.type: Easing.OutQuint }

                    onContentChanged: { root.update(modelData); if (timer.running) timer.restart() }
                    Timer {
                        id: timer
                        running: popup.visible && popup.timeout > 0 && !idle.isIdle
                        interval: Math.max(1, popup.timeout)
                        onTriggered: popup.modelData.expire()
                    }
                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                        onClicked: event => {
                            if (event.button === Qt.RightButton) root.closeAll()
                            else if (event.button === Qt.MiddleButton) root.activate(popup.modelData)
                            else popup.modelData.dismiss()
                        }
                    }

                    Row {
                        id: row
                        x: 14; y: 12
                        spacing: 8
                        Image {
                            id: picture
                            readonly property string icon: popup.modelData.appIcon
                            visible: status === Image.Ready
                            width: 32; height: 32
                            sourceSize { width: 64; height: 64 }
                            fillMode: Image.PreserveAspectFit
                            source: popup.modelData.image || (icon === "" ? ""
                                : icon.startsWith("/") ? "file://" + icon
                                : icon.includes("://") ? icon : Quickshell.iconPath(icon, true))
                        }
                        Column {
                            width: popup.width - 28 - (picture.visible ? picture.width + row.spacing : 0)
                            spacing: 2
                            Content {
                                readonly property int count: root.count(popup.modelData)
                                font.bold: true
                                textFormat: Text.PlainText
                                text: popup.modelData.summary + (count > 1 ? ` (${count})` : "")
                            }
                            Content {
                                visible: text !== ""
                                textFormat: Text.StyledText
                                maximumLineCount: 10
                                text: root.bodyText(popup.modelData.body)
                            }
                            // default は通知本体の操作 (中クリック) なのでボタンにしない
                            Flow {
                                width: parent.width
                                spacing: 6
                                visible: buttons.count > 0
                                Repeater {
                                    id: buttons
                                    model: popup.modelData.actions.filter(a => a.identifier !== "default")
                                    Rectangle {
                                        id: button
                                        required property var modelData
                                        implicitWidth: buttonText.implicitWidth + 16
                                        implicitHeight: buttonText.implicitHeight + 6
                                        radius: 8
                                        color: buttonHover.hovered ? "#665c54" : "#504945"
                                        HoverHandler { id: buttonHover }
                                        Text {
                                            id: buttonText
                                            anchors.centerIn: parent
                                            text: button.modelData.text
                                            textFormat: Text.PlainText
                                            color: "#ebdbb2"
                                            font { family: "Monospace"; pointSize: 12 }
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            onClicked: root.invoke(popup.modelData, button.modelData)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            Rectangle {
                visible: root.popups.length > root.maxPopups
                width: column.width; height: more.implicitHeight + 8
                radius: 12
                color: "#282828"
                border { width: 2; color: "#504945" }
                Text {
                    id: more
                    anchors.centerIn: parent
                    text: `他 ${root.popups.length - root.maxPopups} 件`
                    color: "#ebdbb2"
                    font { family: "Monospace"; pointSize: 12 }
                }
            }
        }
    }

    component Content: Text {
        width: parent.width
        color: "#ebdbb2"
        linkColor: "#83a598"   // 既定の青は暗い背景で読みづらい
        font { family: "Monospace"; pointSize: 14 }
        wrapMode: Text.Wrap
        elide: Text.ElideRight
    }
}
