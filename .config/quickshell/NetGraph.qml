// 通信速度のグラフ 1 枚。中央を 0 として下りを上向き、上りを下向きに描く
import QtQuick
import QtQuick.Shapes

Column {
    id: graph

    required property var theme      // 色とフォント (shell.qml の root)
    required property var history    // NetHistory
    required property bool active    // 表示中だけ計算する

    // { name, column (samples の列), color, sign (上向きなら 1) }
    readonly property var series: [
        { name: "↓", column: 1, color: "#83a598", sign: 1 },
        { name: "↑", column: 2, color: "#fe8019", sign: -1 },
    ]
    readonly property int maxGap: 20 // これより長く (秒) 空いたら線を切る
    readonly property var samples: active ? history.samples : []

    spacing: 4

    // 目盛りの上限 (Mbps): 最大値を 1・2・5 の刻みに切り上げる。上りと下りで別々に決める。
    // 待機中のわずかな通信が大きな山に見えないよう、1 Mbps より小さくはしない
    function scale(column) {
        const peak = Math.max(1, ...samples.map(s => s[column]))
        const base = Math.pow(10, Math.floor(Math.log10(peak)))
        return base * [1, 2, 5, 10].find(m => base * m >= peak)
    }
    // 線の切れ目ごとに分けた点の配列。塗りつぶせるよう両端を 0 の線まで下ろす
    function areas(item) {
        const now = Date.now() / 1000
        const max = scale(item.column)
        const zero = plot.height / 2
        const x = time => plot.width * (1 - (now - time) / history.span)
        const result = []
        let last = -Infinity
        for (const s of samples) {
            if (s[0] - last > maxGap) {
                if (result.length) result[result.length - 1].push(Qt.point(x(last), zero))
                result.push([Qt.point(x(s[0]), zero)])
            }
            last = s[0]
            result[result.length - 1].push(
                Qt.point(x(s[0]), zero * (1 - item.sign * Math.min(1, s[item.column] / max))))
        }
        if (result.length) result[result.length - 1].push(Qt.point(x(last), zero))
        return result
    }
    function format(mbps) { return mbps < 10 ? mbps.toFixed(1) : String(Math.round(mbps)) }
    function legend(item) {
        const values = samples.map(s => s[item.column])
        if (values.length === 0) return item.name
        return `${item.name} ${format(values[values.length - 1])} Mbps (最大 ${format(Math.max(...values))})`
    }

    component Small: Text {
        color: graph.theme.dim
        font.family: "EAW CONSOLE"
        font.pointSize: 12
    }

    Row {
        spacing: 16
        Repeater {
            model: graph.series
            Small {
                required property var modelData
                text: graph.legend(modelData)
                color: modelData.color
            }
        }
    }

    Row {
        spacing: 6
        // 目盛り: 下りの上限・0・上りの上限
        Item {
            width: 48; height: plot.height
            Repeater {
                model: [graph.scale(1), 0, graph.scale(2)]
                Small {
                    required property real modelData
                    required property int index
                    anchors.right: parent.right
                    y: Math.max(0, Math.min(plot.height - height, plot.height * index / 2 - height / 2))
                    text: modelData
                }
            }
        }
        Item {
            id: plot
            width: 600; height: 200
            Repeater {
                model: 3
                Rectangle {
                    required property int index
                    y: Math.round((plot.height - 1) * index / 2)
                    width: plot.width; height: 1
                    color: graph.theme.dim; opacity: 0.35
                }
            }
            // 15 分ごとの縦線
            Repeater {
                model: 5
                Rectangle {
                    required property int index
                    x: Math.round((plot.width - 1) * index / 4)
                    width: 1; height: plot.height
                    color: graph.theme.dim; opacity: 0.35
                }
            }
            // 非表示の間に作った Shape は、開いた直後の更新を取りこぼして次のサンプルまで
            // 線が出ないので、開くたびに作り直す
            Repeater {
                model: graph.active ? graph.series : []
                Shape {
                    id: area
                    required property var modelData
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        strokeColor: area.modelData.color
                        strokeWidth: 1.5
                        fillColor: Qt.alpha(area.modelData.color, 0.25)
                        PathMultiline { paths: graph.areas(area.modelData) }
                    }
                }
            }
        }
    }

    Item {
        x: 54; width: plot.width; height: agoLabel.height
        Small { id: agoLabel; text: "60分前" }
        Small { anchors.horizontalCenter: parent.horizontalCenter; text: "30分前" }
        Small { anchors.right: parent.right; text: "現在" }
    }
}
