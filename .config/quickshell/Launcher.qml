// アプリランチャー (rofi 相当の試作)
// 開閉: qs ipc call launcher toggle
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland

PanelWindow {
    id: launcher

    required property var theme
    readonly property var modes: ["apps", "run", "window", "system"]
    property string mode: "apps"
    readonly property string query: input.text.trim()

    // rofi の script.py と同じ項目
    readonly property string shot: "~/Pictures/$(date +%Y-%m-%d-%H%M%S).png"
    readonly property var systemItems: [
        { name: "System Lock", shell: "loginctl lock-session" },
        { name: "System Logout", shell: "loginctl terminate-session self" },
        { name: "System Suspend", shell: "systemctl suspend" },
        { name: "System Reboot", shell: "systemctl reboot" },
        { name: "System Poweroff", shell: "systemctl poweroff" },
        { name: "Screenshot focused", shell: `sleep 1; grim -g "$(hyprctl activewindow -j | jq -r '"\\(.at[0]),\\(.at[1]) \\(.size[0])x\\(.size[1])"')" ${shot}` },
        { name: "Screenshot select", shell: `sleep 0.2; grim -g "$(slurp)" ${shot}` },
        { name: "Screenshot full", shell: `sleep 1; grim ${shot}` },
    ]
    property var commands: []
    property var usage: ({})   // 起動回数。{ "apps:firefox.desktop": 3, ... }

    function toggle() {
        if (visible) { visible = false; return }
        screen = Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
        mode = "apps"
        input.text = ""
        Hyprland.refreshToplevels()
        pathProc.running = true
        visible = true
        input.forceActiveFocus()
    }

    // 一覧の各要素: { key, name, detail, icon, search }
    readonly property var items: {
        if (mode === "apps") return DesktopEntries.applications.values.filter(e => !e.noDisplay).map(e => ({
            key: "apps:" + e.id, name: e.name, detail: e.genericName || e.comment, icon: e.icon, entry: e,
            search: [e.name, e.genericName, e.id, ...e.keywords].join(" ").toLowerCase()
        }))
        if (mode === "run") return commands.map(c => ({ key: "run:" + c, name: c, search: c.toLowerCase() }))
        if (mode === "window") return Hyprland.toplevels.values.map(t => {
            const cls = t.lastIpcObject?.class ?? ""
            return {
                key: "window:" + t.address, name: t.title, detail: `${t.workspace?.name ?? ""}  ${cls}`,
                address: t.address, icon: DesktopEntries.heuristicLookup(cls)?.icon ?? "",
                search: `${t.title} ${cls}`.toLowerCase()
            }
        })
        return systemItems.map(i => ({ key: "system:" + i.name, name: i.name, shell: i.shell, search: i.name.toLowerCase() }))
    }

    // 空白区切りの語をすべて含むものを、前方一致 > 単語の先頭 > 部分一致、起動回数の順に並べる
    readonly property var results: {
        const q = query.toLowerCase()
        const words = q.split(/\s+/).filter(w => w)
        const score = item => {
            const name = item.name.toLowerCase()
            return !q ? 0 : name === q ? 4 : name.startsWith(q) ? 3
                : ` ${name}`.includes(` ${q}`) ? 2 : name.includes(q) ? 1 : 0
        }
        const found = items.filter(i => words.every(w => i.search.includes(w)))
            .map(i => ({ item: i, score: score(i), used: usage[i.key] ?? 0 }))
        // window と system は元の並びを保つ
        const keep = mode === "window" || mode === "system"
        found.sort((a, b) => b.score - a.score
            || (keep ? 0 : b.used - a.used || a.item.name.localeCompare(b.item.name)))
        const list = found.map(f => f.item)
        // run は引数付きの入力や一覧にないコマンドもそのまま実行できる
        if (mode === "run" && q && (words.length > 1 || list.length === 0)) {
            list.unshift({ key: "", name: query, detail: "そのまま実行", raw: true })
        }
        return list
    }
    onResultsChanged: list.currentIndex = 0

    function activate(item) {
        if (!item) return
        visible = false
        if (mode === "apps" || (mode === "run" && !item.raw)) {
            usage = Object.assign({}, usage, { [item.key]: (usage[item.key] ?? 0) + 1 })
            usageFile.setText(JSON.stringify(usage))
        }
        if (item.entry) {
            const command = [...item.entry.command]
            Quickshell.execDetached({
                command: item.entry.runInTerminal ? ["wezterm", "start", "--", ...command] : command,
                workingDirectory: item.entry.workingDirectory || Quickshell.env("HOME")
            })
        } else if (item.address) {
            Hyprland.dispatch(`hl.dsp.focus({ window = "address:0x${item.address}" })`)
        } else {
            Quickshell.execDetached({
                command: ["sh", "-c", item.shell ?? item.name],
                workingDirectory: Quickshell.env("HOME")
            })
        }
    }

    function iconSource(icon) {
        if (!icon) return ""
        return icon.startsWith("/") ? "file://" + icon : Quickshell.iconPath(icon, true)
    }

    function switchMode(step) {
        mode = modes[(modes.indexOf(mode) + step + modes.length) % modes.length]
    }

    IpcHandler {
        target: "launcher"
        function toggle(): void { launcher.toggle() }
    }

    FileView {
        id: usageFile
        path: Quickshell.statePath("launcher.json")
        printErrors: false   // 初回はファイルがない
        onLoaded: {
            try { launcher.usage = JSON.parse(text()) } catch (e) { console.warn("launcher.json:", e) }
        }
    }

    // PATH 内の実行ファイル
    Process {
        id: pathProc
        command: ["sh", "-c", `IFS=:; find -L $PATH -maxdepth 1 -type f -executable -printf '%f\\n' 2>/dev/null | sort -u`]
        stdout: StdioCollector { onStreamFinished: launcher.commands = text.trim().split("\n") }
    }

    visible: false
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    // 画面全体を覆い、外側のクリックで閉じる
    anchors { top: true; bottom: true; left: true; right: true }
    MouseArea { anchors.fill: parent; onClicked: launcher.visible = false }

    component Label: Text {
        color: launcher.theme.fg
        font.family: "EAW CONSOLE"
        font.pointSize: 18
        textFormat: Text.PlainText
        verticalAlignment: Text.AlignVCenter
    }

    Rectangle {
        anchors.centerIn: parent
        width: 900; height: 560
        radius: 12
        color: launcher.theme.bg
        border { width: 2; color: "#d65d0e" }
        MouseArea { anchors.fill: parent }   // 枠内のクリックでは閉じない

        // モードのタブ
        Row {
            id: tabs
            anchors { top: parent.top; left: parent.left; margins: 12 }
            spacing: 4
            Repeater {
                model: launcher.modes
                Rectangle {
                    required property string modelData
                    width: tabLabel.implicitWidth + 24; height: 34
                    radius: 8
                    color: launcher.mode === modelData ? "#458588" : "#3c3836"
                    Label { id: tabLabel; anchors.centerIn: parent; font.pointSize: 14; text: parent.modelData }
                    MouseArea { anchors.fill: parent; onClicked: launcher.mode = parent.modelData }
                }
            }
        }
        Label {
            anchors { right: parent.right; rightMargin: 14; verticalCenter: tabs.verticalCenter }
            font.pointSize: 14
            color: launcher.theme.dim
            text: launcher.results.length
        }

        Rectangle {
            id: inputBox
            anchors { top: tabs.bottom; left: parent.left; right: parent.right; margins: 12 }
            height: 44
            radius: 8
            color: "#3c3836"
            TextInput {
                id: input
                anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
                verticalAlignment: TextInput.AlignVCenter
                color: launcher.theme.fg
                selectionColor: "#458588"
                font.family: "EAW CONSOLE"
                font.pointSize: 18
                clip: true
                focus: true
                Keys.onPressed: event => {
                    const ctrl = event.modifiers & Qt.ControlModifier
                    const page = 10
                    if (event.key === Qt.Key_Escape || (ctrl && event.key === Qt.Key_G)) launcher.visible = false
                    else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) launcher.activate(launcher.results[list.currentIndex])
                    else if (event.key === Qt.Key_Down || (ctrl && event.key === Qt.Key_N)) list.incrementCurrentIndex()
                    else if (event.key === Qt.Key_Up || (ctrl && event.key === Qt.Key_P)) list.decrementCurrentIndex()
                    else if (event.key === Qt.Key_PageDown) list.currentIndex = Math.min(list.count - 1, list.currentIndex + page)
                    else if (event.key === Qt.Key_PageUp) list.currentIndex = Math.max(0, list.currentIndex - page)
                    else if (event.key === Qt.Key_Backtab) launcher.switchMode(-1)
                    else if (event.key === Qt.Key_Tab) launcher.switchMode(1)
                    else if (ctrl && event.key === Qt.Key_U) input.text = ""
                    else return
                    event.accepted = true
                }
            }
        }

        ListView {
            id: list
            anchors { top: inputBox.bottom; bottom: parent.bottom; left: parent.left; right: parent.right; margins: 12 }
            clip: true
            model: launcher.results
            highlightMoveDuration: 0
            boundsBehavior: Flickable.StopAtBounds
            delegate: Rectangle {
                id: row
                required property var modelData
                required property int index
                width: list.width; height: 42
                radius: 8
                color: ListView.isCurrentItem ? "#504945" : "transparent"

                Image {
                    id: rowIcon
                    anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter }
                    width: 28; height: 28
                    sourceSize { width: 56; height: 56 }
                    source: launcher.iconSource(row.modelData.icon)
                    asynchronous: true
                }
                Label {
                    id: rowName
                    anchors { left: rowIcon.right; leftMargin: 12; verticalCenter: parent.verticalCenter }
                    width: Math.min(implicitWidth, parent.width * (rowDetail.text ? 0.6 : 0.9))
                    elide: Text.ElideRight
                    text: row.modelData.name
                }
                Label {
                    id: rowDetail
                    anchors { left: rowName.right; leftMargin: 16; right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                    font.pointSize: 13
                    color: launcher.theme.dim
                    elide: Text.ElideRight
                    text: row.modelData.detail ?? ""
                }
                MouseArea { anchors.fill: parent; onClicked: launcher.activate(row.modelData) }
            }
        }
    }
}
