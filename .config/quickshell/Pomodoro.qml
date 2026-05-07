// ポモドーロタイマー。作業と休憩を自動で繰り返し、切り替わりと一時停止をポップアップで知らせる
// 表示は PomodoroIcon.qml
// 端末から: qs ipc call pomodoro start / pause / resume / skip / stop / status
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

Scope {
    id: root

    readonly property var phases: ({
        idle: { label: "待機", minutes: 25, color: "#928374" },
        work: { label: "作業", minutes: 25, color: "#fb4934" },
        rest: { label: "休憩", minutes: 5, color: "#b8bb26" },
    })
    readonly property var phase: phases[store.phase]
    readonly property bool active: store.phase !== "idle"
    readonly property bool paused: active && !store.running
    readonly property string time: {
        const secs = Math.ceil(remaining / 1000)
        const pad = n => String(n).padStart(2, "0")
        return `${pad(Math.floor(secs / 60))}:${pad(secs % 60)}`
    }
    readonly property string status: `${paused ? "一時停止" : phase.label} ${time}`

    property real now: Date.now()
    readonly property real remaining: store.running ? Math.max(0, store.endsAt - now) : store.left

    // 設定の再読み込みでは引き継ぐ
    PersistentProperties {
        id: store
        reloadableId: "pomodoro"
        property string phase: "idle"
        property bool running: false
        property real endsAt: 0                  // 動作中の終了時刻 (ミリ秒)
        property real left: 25 * 60 * 1000       // 停止中の残り (ミリ秒)
    }

    function run(ms) {
        now = Date.now()
        store.endsAt = now + ms
        store.running = true
        showPopup()
    }
    function halt(ms) {
        store.left = ms
        store.running = false
    }
    function enter(name) {
        store.phase = name
        run(phases[name].minutes * 60 * 1000)
    }
    function start() { if (!active) enter("work") }
    function skip() { if (active) enter(store.phase === "work" ? "rest" : "work") }
    function pause() { if (store.running) { now = Date.now(); halt(remaining); showPopup() } }
    function resume() { if (paused) run(store.left) }
    function stop() { store.phase = "idle"; halt(phases.idle.minutes * 60 * 1000); popupOpen = false }
    function toggle() { if (!active) start(); else if (paused) resume(); else pause() }

    Timer {
        running: store.running
        interval: 250
        repeat: true
        onTriggered: {
            root.now = Date.now()
            if (root.remaining === 0) root.skip()
        }
    }

    IpcHandler {
        target: "pomodoro"
        function start(): void { root.start() }
        function pause(): void { root.pause() }
        function resume(): void { root.resume() }
        function skip(): void { root.skip() }
        function stop(): void { root.stop() }
        function status(): string { return root.status }
    }

    // 切り替わりや操作のたびに、操作中のモニタにだけ出す
    // マウスが離れたら閉じる。一度も載せなければ 10 秒で閉じる
    property bool popupOpen: false
    property bool popupHovered: false        // PomodoroIcon が設定する
    property var popupScreen: null
    function showPopup() {
        if (!popupOpen) {
            popupScreen = Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
        }
        popupOpen = true
        closePopupAfter(10000)
    }
    function closePopupAfter(ms) {
        popupTimer.interval = ms
        popupTimer.restart()
    }
    // アイコンからパネルへ移る間に閉じないよう、少し待つ
    onPopupHoveredChanged: if (!popupHovered) closePopupAfter(300)
    Timer { id: popupTimer; onTriggered: if (!root.popupHovered) root.popupOpen = false }
}
