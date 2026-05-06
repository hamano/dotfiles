// 過去 1 時間の値の履歴 (CPU / メモリ / 温度、通信速度)。メモリ上だけに持つので qs を終了すると消える
import QtQuick
import Quickshell

Scope {
    id: history

    property string name: "usageHistory"   // 再読み込みで引き継ぐための ID。履歴ごとに変える
    readonly property int span: 3600   // 残す長さ (秒)
    // [時刻 (秒), 値...] の古い順。値がないときは null
    readonly property var samples: JSON.parse(store.json)

    function add(...values) {
        const now = Math.floor(Date.now() / 1000)
        store.json = JSON.stringify([...samples, [now, ...values]]
            .filter(s => s[0] > now - span && s[0] <= now))
    }

    // 設定の再読み込みでは引き継ぐ。配列のままでは渡せない恐れがあるので文字列で持つ
    PersistentProperties {
        id: store
        reloadableId: history.name
        property string json: "[]"
    }
}
