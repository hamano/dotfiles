// 1 デバイスの通信速度の履歴。/proc/net/dev の累積バイト数の差から Mbps を求める
import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: net

    required property string name     // 再読み込みで引き継ぐための ID
    required property string device   // 空の間は記録しない
    property int interval: 5000       // 測る間隔 (ミリ秒)
    readonly property int maxGap: 20  // これより長く (秒) 空いたら差を取らない (サスペンド明けなど)
    readonly property alias span: store.span
    // [時刻 (秒), 下り Mbps, 上り Mbps] の古い順
    readonly property alias samples: store.samples

    property var prev: null           // 前回の { device, time, rx, tx }

    UsageHistory { id: store; name: net.name }

    FileView {
        id: file
        path: "/proc/net/dev"
        onLoaded: {
            const line = text().split("\n").find(l => l.trim().startsWith(net.device + ":"))
            const p = net.prev
            net.prev = null
            if (net.device === "" || !line) return
            // コロンの後ろ: 受信 8 項目 (先頭がバイト数)、送信 8 項目 (先頭がバイト数)
            const v = line.slice(line.indexOf(":") + 1).trim().split(/\s+/).map(Number)
            const now = { device: net.device, time: Date.now() / 1000, rx: v[0], tx: v[8] }
            net.prev = now
            if (!p || p.device !== now.device) return
            const dt = now.time - p.time
            // カウンタが戻るのはデバイスが作り直されたとき
            if (dt < 1 || dt > net.maxGap || now.rx < p.rx || now.tx < p.tx) return
            const mbps = bytes => Math.round(bytes * 8 / dt / 1000) / 1000
            store.add(mbps(now.rx - p.rx), mbps(now.tx - p.tx))
        }
    }
    Timer {
        running: true; repeat: true; interval: net.interval
        onTriggered: file.reload()
    }
}
