// 履歴の折れ線グラフ 1 枚。series の列を色分けして重ねる
import QtQuick
import QtQuick.Shapes

Column {
    id: graph

    required property var theme      // 色とフォント (shell.qml の root)
    required property var history    // UsageHistory
    required property bool active    // 表示中だけ計算する
    // { name, column (samples の列), color } の配列
    required property var series
    required property string unit
    property real min: 0
    property real max: 100
    property real warn: NaN          // 注意線を引く値

    readonly property int maxGap: 20 // これより長く (秒) 空いたら線を切る
    readonly property var samples: active ? history.samples : []

    spacing: 4

    // 線の切れ目ごとに分けた点の配列
    function lines(column) {
        const now = Date.now() / 1000
        const result = []
        let last = -Infinity
        for (const s of samples) {
            if (s[column] === null) continue
            if (s[0] - last > maxGap) result.push([])
            last = s[0]
            const ratio = Math.max(0, Math.min(1, (s[column] - min) / (max - min)))
            result[result.length - 1].push(
                Qt.point(plot.width * (1 - (now - s[0]) / history.span), plot.height * (1 - ratio)))
        }
        return result
    }
    function legend(item) {
        const values = samples.map(s => s[item.column]).filter(v => v !== null)
        if (values.length === 0) return item.name
        return `${item.name} ${values[values.length - 1]}${unit} (最大 ${Math.max(...values)}${unit})`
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
        // 目盛り: 上端・中央・下端
        Item {
            width: 48; height: plot.height
            Repeater {
                model: [graph.max, (graph.max + graph.min) / 2, graph.min]
                Small {
                    required property real modelData
                    required property int index
                    anchors.right: parent.right
                    y: Math.max(0, Math.min(plot.height - height, plot.height * index / 2 - height / 2))
                    text: modelData + graph.unit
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
            Rectangle {
                visible: !isNaN(graph.warn)
                y: visible ? Math.round(plot.height * (1 - (graph.warn - graph.min) / (graph.max - graph.min))) : 0
                width: plot.width; height: 1
                color: graph.theme.red
            }
            // 非表示の間に作った Shape は、開いた直後の更新を取りこぼして次のサンプルまで
            // 線が出ないので、開くたびに作り直す
            Repeater {
                model: graph.active ? graph.series : []
                Shape {
                    id: line
                    required property var modelData
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        strokeColor: line.modelData.color
                        strokeWidth: 1.5
                        fillColor: "transparent"
                        PathMultiline { paths: graph.lines(line.modelData.column) }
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
