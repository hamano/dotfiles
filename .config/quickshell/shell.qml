//@ pragma IconTheme Adwaita
//@ pragma UseQApplication
// quickshell の設定 (gruvbox、waybar 相当の最小バー)
// 保存すると自動で再読み込みされる
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Pipewire
import Quickshell.Services.SystemTray
import Quickshell.Services.UPower

ShellRoot {
    id: root

    readonly property color fg: "#ebdbb2"
    readonly property color bg: "#282828"
    readonly property color dim: "#928374"
    readonly property color accent: "#3584e4"
    readonly property color red: "#cc241d"

    // workspace.activate() は旧形式の dispatch を送り、Lua 設定の Hyprland では
    // エラーになるので、新形式の文字列を直接送る
    function focusWorkspace(target) {
        Hyprland.dispatch(`hl.dsp.focus({ workspace = ${target} })`)
    }

    // Dropbox などは "image://icon/名前?path=ディレクトリ" を返し、そのままでは読めない
    function trayIconSource(icon) {
        const m = icon.match(/^image:\/\/icon\/(.+)\?path=(.+)$/)
        return m ? `file://${m[2]}/hicolor/16x16/status/${m[1]}.png` : icon
    }

    // Nerd Font のアイコン (memory はメモリモジュール形の fa-memory。ethernet は EAW CONSOLE に
    // waybar の U+F796 がないので md-ethernet にしている)
    readonly property var icons: ({
        debian: "\u{f08da}",
        lock: "\u{f033e}",
        logout: "\u{f0343}",
        suspend: "\u{f04b2}",
        hibernate: "\u{f0717}",
        shutdown: "\u{f0425}",
        reboot: "\u{f0709}",
        temperature: "\u{f2c9}",
        cpu: "\u{f2db}",
        memory: "\u{efc5}",
        wifi: "\u{f1eb}",
        ethernet: "\u{f0200}",
        bluetooth: "\u{f00af}",
        bluetoothConnected: "\u{f00b1}",
        bluetoothOff: "\u{f00b2}",
        plug: "\u{f06a5}",
        charging: "\u{f0e7}",
        // 空から満充電まで 10% 刻み
        battery: ["\u{f008e}", "\u{f007a}", "\u{f007b}", "\u{f007c}", "\u{f007d}", "\u{f007e}",
            "\u{f007f}", "\u{f0080}", "\u{f0081}", "\u{f0082}", "\u{f0079}"],
        volumeLow: "\u{f057f}",
        volumeMedium: "\u{f0580}",
        volumeHigh: "\u{f057e}",
        volumeMuted: "\u{f0581}",
        mic: "\u{f036c}",
        micMuted: "\u{f036d}",
        bell: "\u{f009a}",
        bellOff: "\u{f009b}",
    })

    // 桁数で幅が変わらないよう 3 桁に右寄せする
    function percent(n) { return `${String(n).padStart(3)}%` }

    component Label: Text {
        color: root.fg
        linkColor: "#83a598"   // 既定の青は暗い背景で読みづらい
        font.family: "EAW CONSOLE"
        font.pointSize: 14
        verticalAlignment: Text.AlignVCenter
    }

    // 休止状態が使えないマシンではメニューに出さない
    property bool canHibernate: false
    Process {
        running: true
        command: ["busctl", "call", "org.freedesktop.login1", "/org/freedesktop/login1",
            "org.freedesktop.login1.Manager", "CanHibernate"]
        stdout: StdioCollector { onStreamFinished: root.canHibernate = text.includes('"yes"') }
    }

    // システムメニュー (waybar の power_menu.xml と同じ項目)。null は区切り線
    readonly property var systemMenu: [
        { icon: icons.lock, label: "Lock", command: ["loginctl", "lock-session"] },
        { icon: icons.logout, label: "Logout", command: ["loginctl", "terminate-session", "self"] },
        { icon: icons.suspend, label: "Suspend", command: ["systemctl", "suspend"] },
        ...(canHibernate ? [{ icon: icons.hibernate, label: "Hibernate", command: ["systemctl", "hibernate"] }] : []),
        null,
        { icon: icons.shutdown, label: "Shutdown", command: ["systemctl", "poweroff"] },
        null,
        { icon: icons.reboot, label: "Reboot", command: ["systemctl", "reboot"] },
    ]

    // ホバーで下にパネルを開くアイコン。子要素がパネルの中身になる
    component HoverIcon: Label {
        id: hoverIcon
        readonly property alias opened: panel.visible
        default property alias content: panelColumn.data
        // 子要素はパネル側に入るので、アイコン自体の操作はシグナルで受ける
        signal clicked()
        signal wheel(real delta)

        // パネルへマウスを移す間に閉じないよう、少し待ってから閉じる
        readonly property bool hovered: iconHover.hovered || panelHover.hovered
        onHoveredChanged: {
            if (hovered) { closeTimer.stop(); panel.visible = true }
            else closeTimer.restart()
        }
        Timer { id: closeTimer; interval: 300; onTriggered: panel.visible = false }
        HoverHandler { id: iconHover }
        MouseArea {
            anchors.fill: parent
            onClicked: hoverIcon.clicked()
            onWheel: event => hoverIcon.wheel(event.angleDelta.y)
        }

        PopupWindow {
            id: panel
            anchor.item: hoverIcon
            anchor.edges: Edges.Bottom
            anchor.gravity: Edges.Bottom
            implicitWidth: panelColumn.implicitWidth + 24
            implicitHeight: panelColumn.implicitHeight + 20
            color: "transparent"

            Rectangle {
                anchors.fill: parent
                radius: 12
                color: root.bg
                border { width: 2; color: "#d65d0e" }   // Hyprland の active_border と同じ
                HoverHandler { id: panelHover }

                Column {
                    id: panelColumn
                    anchors.centerIn: parent
                    spacing: 6
                }
            }
        }
    }

    // ON/OFF スイッチ。状態は checked に渡し、クリック時は toggled を出すだけ
    component Switch: Rectangle {
        id: sw
        property bool checked
        signal toggled()

        width: 44; height: 24; radius: 12
        color: checked ? root.accent : "#504945"
        Rectangle {
            x: sw.checked ? sw.width - width - 3 : 3
            anchors.verticalCenter: parent.verticalCenter
            width: 18; height: 18; radius: 9
            color: root.fg
            Behavior on x { NumberAnimation { duration: 120 } }
        }
        MouseArea { anchors.fill: parent; onClicked: sw.toggled() }
    }

    // 0〜1 のスライダー。ドラッグ / クリック / ホイールで moved を出すだけ
    component Slider: Item {
        id: slider
        property real value
        property color fill: root.accent
        signal moved(real value)

        width: 200; height: 24
        Rectangle {
            anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
            height: 6; radius: 3
            color: "#504945"
            Rectangle {
                width: parent.width * Math.min(1, slider.value)
                height: parent.height; radius: 3
                color: slider.fill
            }
        }
        Rectangle {
            x: (slider.width - width) * Math.min(1, slider.value)
            anchors.verticalCenter: parent.verticalCenter
            width: 16; height: 16; radius: 8
            color: root.fg
        }
        MouseArea {
            anchors.fill: parent
            function move(x) { slider.moved(Math.max(0, Math.min(1, (x - 8) / (width - 16)))) }
            onPressed: event => move(event.x)
            onPositionChanged: event => move(event.x)
            onWheel: event => slider.moved(Math.max(0, Math.min(1, slider.value + (event.angleDelta.y > 0 ? 0.05 : -0.05))))
        }
    }

    // quickshell 0.3.0 は Bluetooth 出力への audio.volume の書き込みが反映されない
    // (表示だけ変わる) ので、書き込みは wpctl で行う。読み取りは audio のまま
    property var volumePending: null   // { id, value }
    function setVolume(node, value) {
        volumePending = { id: node.id, value: Math.max(0, Math.min(1, value)) }
        if (!volumeProc.running) volumeProc.flush()
        if (node === Pipewire.defaultAudioSink) sampleTimer.restart()
    }
    function changeVolume(node, step) {
        // 連続操作では、まだ反映待ちの値を基準にする
        setVolume(node, (volumePending?.id === node.id ? volumePending.value : node.audio.volume) + step)
    }
    function toggleMute(node) {
        Quickshell.execDetached(["wpctl", "set-mute", String(node.id), "toggle"])
    }
    // スピーカーの音量や出力先を変えたら、操作が落ち着いたところで確認音を鳴らす
    Timer {
        id: sampleTimer
        interval: 250
        onTriggered: {
            if (Pipewire.defaultAudioSink?.audio?.muted) return
            sampleProc.running = false   // 前の音が残っていれば止める
            sampleProc.running = true
        }
    }
    Process {
        id: sampleProc
        // 高さや大きさは引数で変えられる (chime.py --help)
        command: [Quickshell.env("HOME") + "/etc/bin/chime.py"]
    }
    Process {
        id: volumeProc
        property var current: null
        function flush() {
            current = root.volumePending
            command = ["wpctl", "set-volume", String(current.id), current.value.toFixed(3)]
            running = true
        }
        // ドラッグ中は最後の値だけを続けて送る
        onExited: {
            if (root.volumePending !== current) Qt.callLater(flush)
            else root.volumePending = null
        }
    }

    // 音量 / マイク: クリックでミュート、ホイールで増減、ホバーでスライダーとデバイス一覧
    component AudioIcon: HoverIcon {
        id: audioIcon
        property var node
        property var devices
        property string icon
        signal selected(var device)

        readonly property var audio: node?.audio ?? null
        readonly property bool muted: audio?.muted ?? false
        readonly property int pct: Math.round((audio?.volume ?? 0) * 100)

        visible: audio !== null
        text: `${icon} ${root.percent(pct)}`
        color: muted ? root.dim : root.fg
        onClicked: root.toggleMute(node)
        onWheel: delta => root.changeVolume(node, delta > 0 ? 0.05 : -0.05)

        Row {
            spacing: 12
            Label {
                text: audioIcon.icon
                color: audioIcon.color
                MouseArea { anchors.fill: parent; onClicked: audioIcon.clicked() }
            }
            Slider {
                value: audioIcon.audio?.volume ?? 0
                fill: audioIcon.muted ? root.dim : root.accent
                onMoved: value => root.setVolume(audioIcon.node, value)
            }
            Label { text: root.percent(audioIcon.pct) }
        }
        // デバイス: 青が使用中、クリックで切り替え
        Repeater {
            model: audioIcon.devices
            Label {
                required property var modelData
                readonly property bool current: modelData === audioIcon.node
                width: Math.min(implicitWidth, 480)
                elide: Text.ElideRight
                textFormat: Text.PlainText
                text: `${current ? "●" : "○"} ${modelData.description || modelData.name}`
                color: current ? root.accent : root.fg
                MouseArea {
                    anchors.fill: parent
                    onClicked: audioIcon.selected(parent.modelData)
                }
            }
        }
    }

    // ネットワークのアイコン。IP がなければ灰色、デバイスがなければ非表示
    component NetIcon: HoverIcon {
        id: netIcon
        property string icon
        property string device
        property string ssid
        property string ip
        property string gateway
        required property var history   // NetHistory

        visible: device !== ""
        text: icon
        color: ip ? root.fg : root.dim

        // 接続情報 2 行 (左右に振り分け) の下に、過去 1 時間の通信速度のグラフ
        Item {
            width: netGraph.width; height: nameLabel.height
            Label { id: nameLabel; text: netIcon.ssid || netIcon.device; textFormat: Text.PlainText }
            Label {
                anchors.right: parent.right
                visible: netIcon.ssid !== ""
                text: netIcon.device; color: root.dim
            }
        }
        Item {
            width: netGraph.width; height: ipLabel.height
            Label { id: ipLabel; text: "IP " + (netIcon.ip || "なし") }
            Label {
                anchors.right: parent.right
                visible: netIcon.gateway !== ""
                text: "GW " + netIcon.gateway
            }
        }
        Rectangle { width: netGraph.width; height: 1; color: root.dim; opacity: 0.35 }
        NetGraph { id: netGraph; theme: root; history: netIcon.history; active: netIcon.opened }
    }

    SystemClock { id: clock; precision: SystemClock.Minutes }

    UsageHistory { id: usageHistory }

    // CPU / メモリ使用率 (5 秒ごと)
    property int cpuUsage: 0
    property int memUsage: 0
    property var cpuPrev: null

    FileView {
        id: statFile
        path: "/proc/stat"
        onLoaded: {
            // user nice system idle iowait irq softirq steal
            const v = text().split("\n")[0].trim().split(/\s+/).slice(1, 9).map(Number)
            const now = { total: v.reduce((a, b) => a + b, 0), idle: v[3] + v[4] }
            const prev = root.cpuPrev
            if (prev && now.total > prev.total) {
                root.cpuUsage = Math.round(100 * (1 - (now.idle - prev.idle) / (now.total - prev.total)))
                usageHistory.add(root.cpuUsage, root.memUsage, root.temperature >= 0 ? root.temperature : null)
            }
            root.cpuPrev = now
        }
    }
    FileView {
        id: memFile
        path: "/proc/meminfo"
        onLoaded: {
            const kb = key => Number(text().match(new RegExp(`^${key}:\\s+(\\d+)`, "m"))[1])
            root.memUsage = Math.round(100 * (1 - kb("MemAvailable") / kb("MemTotal")))
        }
    }
    // 温度 (waybar と同じ thermal_zone0)。読めないマシンでは -1 のままで非表示
    property int temperature: -1
    FileView {
        id: tempFile
        path: "/sys/class/thermal/thermal_zone0/temp"
        printErrors: false
        onLoaded: root.temperature = Math.round(Number(text()) / 1000)
    }
    Timer {
        running: true; repeat: true; interval: 5000
        onTriggered: { statFile.reload(); memFile.reload(); tempFile.reload() }
    }

    // ネットワーク (5 秒ごと): network.sh の key=value 出力をそのまま持つ
    property var net: ({})

    Process {
        id: netProc
        command: [Quickshell.shellDir + "/network.sh"]
        stdout: StdioCollector {
            onStreamFinished: {
                const net = {}
                for (const line of text.trim().split("\n")) {
                    const i = line.indexOf("=")
                    net[line.slice(0, i)] = line.slice(i + 1)
                }
                root.net = net
            }
        }
    }
    Timer {
        running: true; repeat: true; interval: 5000; triggeredOnStart: true
        onTriggered: netProc.running = true
    }
    // 通信速度の履歴 (有線 / 無線)
    NetHistory { id: ethHistory; name: "ethHistory"; device: root.net.eth ?? "" }
    NetHistory { id: wifiHistory; name: "wifiHistory"; device: root.net.wifi ?? "" }

    // 1〜5 は常に表示し、それ以外は存在するときだけ表示する
    readonly property var workspaceIds: {
        const ids = new Set([1, 2, 3, 4, 5])
        for (const w of Hyprland.workspaces.values) if (w.id > 0) ids.add(w.id)
        return [...ids].sort((a, b) => a - b)
    }

    // 音量を読むには bind が必要
    PwObjectTracker { objects: [Pipewire.defaultAudioSink, Pipewire.defaultAudioSource] }

    Launcher { theme: root }
    Notifications { id: notifications }
    Pomodoro { id: pomodoro }

    // モニタごとにバーを 1 本出す
    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: bar
            required property var modelData
            readonly property var monitor: Hyprland.monitorFor(modelData)
            screen: modelData

            // waybar と併用中は 2 段になる (先に起動した方が上)
            anchors { top: true; left: true; right: true }
            implicitHeight: 30
            color: root.bg

            RowLayout {
                anchors { fill: parent; leftMargin: 8; rightMargin: 8 }
                spacing: 14

                // システムメニュー: クリックで開閉、メニューの外をクリックしても閉じる
                Label {
                    id: systemIcon
                    text: root.icons.debian
                    color: root.red
                    MouseArea {
                        anchors.fill: parent
                        onClicked: systemPopup.visible = !systemPopup.visible
                    }

                    PopupWindow {
                        id: systemPopup
                        grabFocus: true
                        anchor.item: systemIcon
                        anchor.edges: Edges.Bottom | Edges.Left
                        anchor.gravity: Edges.Bottom | Edges.Right
                        implicitWidth: 190
                        implicitHeight: menuColumn.implicitHeight + 12
                        color: root.bg

                        Rectangle {
                            anchors.fill: parent
                            color: root.bg
                            border { width: 1; color: root.dim }

                            Column {
                                id: menuColumn
                                anchors { left: parent.left; right: parent.right; margins: 6; verticalCenter: parent.verticalCenter }
                                Repeater {
                                    model: root.systemMenu
                                    Rectangle {
                                        id: menuItem
                                        required property var modelData
                                        width: menuColumn.width
                                        height: modelData ? 30 : 9
                                        color: itemMouse.containsMouse && modelData ? "#504945" : "transparent"

                                        Rectangle {
                                            visible: !menuItem.modelData
                                            anchors.centerIn: parent
                                            width: parent.width; height: 1
                                            color: root.dim
                                        }
                                        Label {
                                            anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter }
                                            text: menuItem.modelData ? `${menuItem.modelData.icon}  ${menuItem.modelData.label}` : ""
                                        }
                                        MouseArea {
                                            id: itemMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            enabled: !!menuItem.modelData
                                            onClicked: {
                                                systemPopup.visible = false
                                                Quickshell.execDetached(menuItem.modelData.command)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // ワークスペース: クリック / ホイールで切り替え
                // 青 = このモニタで表示中、白 = ウィンドウあり、灰 = 空
                Row {
                    Repeater {
                        model: root.workspaceIds
                        Label {
                            required property int modelData
                            readonly property var ws: Hyprland.workspaces.values.find(w => w.id === modelData) ?? null
                            height: bar.height
                            leftPadding: 8; rightPadding: 8
                            text: modelData
                            color: bar.monitor?.activeWorkspace?.id === modelData ? root.accent
                                : ws ? root.fg : root.dim
                            MouseArea {
                                anchors.fill: parent
                                onClicked: root.focusWorkspace(parent.modelData)
                                onWheel: event => root.focusWorkspace(event.angleDelta.y > 0 ? '"e-1"' : '"e+1"')
                            }
                        }
                    }
                    // scratchpad (special:magic): ウィンドウがあるときだけ表示
                    Label {
                        visible: Hyprland.workspaces.values.some(w => w.name === "special:magic")
                        height: bar.height
                        leftPadding: 8; rightPadding: 8
                        text: "magic"
                        MouseArea {
                            anchors.fill: parent
                            onClicked: Hyprland.dispatch('hl.dsp.workspace.toggle_special("magic")')
                        }
                    }
                }

                // ウィンドウタイトル (フォーカス中のモニタだけ)
                Label {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                    text: Hyprland.focusedMonitor === bar.monitor
                        ? (Hyprland.activeToplevel?.title ?? "") : ""
                }

                // Bluetooth: ホバーで機器名と ON/OFF、クリックで bluetui
                HoverIcon {
                    id: btIcon
                    readonly property var adapter: Bluetooth.defaultAdapter
                    readonly property bool on: adapter?.enabled ?? false
                    readonly property var connected: Bluetooth.devices.values.filter(d => d.connected)
                    visible: adapter !== null
                    text: !on ? root.icons.bluetoothOff
                        : connected.length > 0 ? root.icons.bluetoothConnected : root.icons.bluetooth
                    color: connected.length > 0 ? root.fg : root.dim
                    onClicked: Quickshell.execDetached(["wezterm", "start", "--class", "bluetui", "--",
                        Quickshell.env("HOME") + "/.cargo/bin/bluetui"])

                    Row {
                        spacing: 16
                        Label { text: "Bluetooth"; color: root.dim }
                        Switch {
                            checked: btIcon.on
                            onToggled: btIcon.adapter.enabled = !btIcon.on
                        }
                    }
                    Repeater {
                        model: btIcon.connected
                        Label {
                            required property var modelData
                            text: modelData.name + (modelData.batteryAvailable ? `  ${Math.round(modelData.battery * 100)}%` : "")
                            textFormat: Text.PlainText
                        }
                    }
                    Label {
                        visible: btIcon.connected.length === 0
                        text: btIcon.on ? "接続中の機器なし" : "OFF"
                    }
                }

                // 有線 / 無線: アイコンのみ。ホバーで IP などを表示
                NetIcon {
                    icon: root.icons.ethernet
                    history: ethHistory
                    device: root.net.eth ?? ""
                    ip: root.net.ethIp ?? ""
                    gateway: root.net.ethGateway ?? ""
                }
                NetIcon {
                    icon: root.icons.wifi
                    history: wifiHistory
                    device: root.net.wifi ?? ""
                    ssid: root.net.wifiSsid ?? ""
                    ip: root.net.wifiIp ?? ""
                    gateway: root.net.wifiGateway ?? ""
                }

                // CPU・メモリ。ホバーで過去 1 時間のグラフを表示
                HoverIcon {
                    id: usageIcon
                    text: `${root.icons.cpu} ${root.percent(root.cpuUsage)}  ${root.icons.memory} ${root.percent(root.memUsage)}`
                    UsageGraph {
                        theme: root; history: usageHistory; active: usageIcon.opened
                        unit: "%"
                        series: [{ name: "CPU", column: 1, color: "#fe8019" }, { name: "メモリ", column: 2, color: "#83a598" }]
                    }
                }

                // 温度。ホバーで過去 1 時間のグラフを表示
                HoverIcon {
                    id: temperatureIcon
                    visible: root.temperature >= 0
                    text: `${root.icons.temperature} ${root.temperature}°C`
                    color: root.temperature >= 80 ? root.red : root.fg
                    UsageGraph {
                        theme: root; history: usageHistory; active: temperatureIcon.opened
                        unit: "°C"; min: 20; warn: 80
                        series: [{ name: "温度", column: 3, color: "#fabd2f" }]
                    }
                }

                // 音量とマイク
                AudioIcon {
                    node: Pipewire.defaultAudioSink
                    devices: Pipewire.nodes.values.filter(n => n.isSink && !n.isStream && n.audio)
                    icon: muted ? root.icons.volumeMuted
                        : pct < 34 ? root.icons.volumeLow
                        : pct < 67 ? root.icons.volumeMedium : root.icons.volumeHigh
                    onSelected: device => {
                        Pipewire.preferredDefaultAudioSink = device
                        sampleTimer.restart()   // 切り替え先で確認音を鳴らす
                    }
                }
                AudioIcon {
                    node: Pipewire.defaultAudioSource
                    devices: Pipewire.nodes.values.filter(n => !n.isSink && !n.isStream && n.audio)
                    icon: muted ? root.icons.micMuted : root.icons.mic
                    onSelected: device => Pipewire.preferredDefaultAudioSource = device
                }

                PomodoroIcon { timer: pomodoro; screen: bar.modelData }

                // 通知: ホバーで履歴と一時停止のスイッチ (停止中は履歴にだけ残す)
                HoverIcon {
                    id: bellIcon
                    text: notifications.paused ? root.icons.bellOff : root.icons.bell
                    color: notifications.paused ? root.dim : root.fg

                    Item {
                        width: 420; height: 26
                        Row {
                            spacing: 10
                            Label { text: "通知" }
                            Switch {
                                anchors.verticalCenter: parent.verticalCenter
                                checked: !notifications.paused
                                onToggled: notifications.togglePause()
                            }
                        }
                        Label {
                            anchors.right: parent.right
                            visible: notifications.history.length > 0
                            text: "履歴を消す"
                            color: clearHover.hovered ? root.fg : root.dim
                            HoverHandler { id: clearHover }
                            MouseArea { anchors.fill: parent; onClicked: notifications.clearHistory() }
                        }
                    }
                    Label {
                        visible: notifications.history.length === 0
                        text: "履歴なし"
                        color: root.dim
                    }
                    ListView {
                        visible: count > 0
                        width: 420; height: Math.min(contentHeight, 480)
                        clip: true
                        spacing: 8
                        model: notifications.history
                        delegate: Row {
                            id: past
                            required property var modelData
                            spacing: 8
                            Rectangle {
                                width: 4; height: pastText.height; radius: 2
                                color: notifications.style(past.modelData.urgency).color
                            }
                            Column {
                                id: pastText
                                width: 408
                                Label {
                                    width: parent.width
                                    font.pointSize: 10
                                    color: root.dim
                                    elide: Text.ElideRight
                                    textFormat: Text.PlainText
                                    text: {
                                        const time = new Date(past.modelData.time)
                                        const today = time.toDateString() === clock.date.toDateString()
                                        return `${Qt.formatDateTime(time, today ? "HH:mm" : "MM-dd HH:mm")}  ${past.modelData.app}`
                                    }
                                }
                                Label {
                                    width: parent.width
                                    font.pointSize: 12
                                    elide: Text.ElideRight
                                    textFormat: Text.PlainText
                                    text: past.modelData.summary + (past.modelData.count > 1 ? ` (${past.modelData.count})` : "")
                                }
                                Label {
                                    visible: text !== ""
                                    width: parent.width
                                    font.pointSize: 11
                                    wrapMode: Text.Wrap
                                    maximumLineCount: 3
                                    elide: Text.ElideRight
                                    textFormat: Text.StyledText
                                    text: notifications.bodyText(past.modelData.body)
                                }
                            }
                        }
                    }
                }

                // バッテリー: 稲妻 = 充電中、プラグ = AC 接続中 (充電はしていない)
                Label {
                    readonly property var dev: UPower.displayDevice
                    readonly property int pct: Math.round((dev?.percentage ?? 0) * 100)
                    visible: dev?.isLaptopBattery ?? false
                    readonly property string power: UPower.onBattery ? ""
                        : dev?.state === UPowerDeviceState.Charging ? root.icons.charging : root.icons.plug
                    text: `${power}${root.icons.battery[Math.floor(pct / 10)]} ${root.percent(pct)}`
                    color: UPower.onBattery && pct <= 15 ? root.red : root.fg
                }

                // トレイ: 左クリックで起動、右クリックでメニュー
                Row {
                    spacing: 10
                    Repeater {
                        model: SystemTray.items
                        Image {
                            id: trayIcon
                            required property var modelData
                            width: 20; height: 20
                            sourceSize { width: 40; height: 40 }
                            source: root.trayIconSource(modelData.icon)
                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                onClicked: event => {
                                    const item = trayIcon.modelData
                                    if (event.button === Qt.LeftButton && !item.onlyMenu) {
                                        item.activate()
                                    } else if (item.hasMenu) {
                                        const p = trayIcon.mapToItem(null, 0, 0)
                                        item.display(bar, p.x, p.y)
                                    }
                                }
                            }
                        }
                    }
                }

                // 日時: ダブルクリックで日付 (yyyy-MM-dd) をコピー。成功したら 1 秒間青くなる
                // クリップボード (Ctrl+V) とプライマリ選択 (ミドルクリック) の両方に入れる
                Label {
                    text: Qt.formatDateTime(clock.date, "yyyy-MM-dd(ddd) HH:mm")
                    color: copiedTimer.running ? root.accent : root.fg
                    Timer { id: copiedTimer; interval: 1000 }
                    Process {
                        id: copyProc
                        onExited: code => { if (code === 0) copiedTimer.restart() }
                    }
                    MouseArea {
                        anchors.fill: parent
                        onDoubleClicked: {
                            copyProc.command = ["sh", "-c", 'wl-copy "$1" && wl-copy --primary "$1"', "sh",
                                Qt.formatDateTime(clock.date, "yyyy-MM-dd")]
                            copyProc.running = true
                        }
                    }
                }
            }
        }
    }
}
