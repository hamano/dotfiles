// CPU / メモリ / 温度の過去 1 時間の履歴。メモリ上だけに持つので qs を終了すると消える
import QtQuick
import Quickshell

Scope {
    id: history

    readonly property int span: 3600   // 残す長さ (秒)
    // [時刻 (秒), CPU %, メモリ %, 温度 °C (なければ null)] の古い順
    readonly property var samples: JSON.parse(store.json)

    function add(cpu, mem, temp) {
        const now = Math.floor(Date.now() / 1000)
        store.json = JSON.stringify([...samples, [now, cpu, mem, temp]]
            .filter(s => s[0] > now - span && s[0] <= now))
    }

    // 設定の再読み込みでは引き継ぐ。配列のままでは渡せない恐れがあるので文字列で持つ
    PersistentProperties {
        id: store
        reloadableId: "usageHistory"
        property string json: "[]"
    }
}
