#!/bin/sh
# shell.qml 用にネットワークの状態を key=value で出力する

ipv4() { ip -4 -o addr show dev "$1" scope global 2>/dev/null | awk '{print $4; exit}'; }
gateway() { ip -4 -o route show default dev "$1" | awk '{print $3; exit}'; }

# 引数のうち実デバイスを 1 つ選ぶ: IP があるもの > 最初に見つかったもの
pick() {
    first=
    for path in "$@"; do
        [ -e "$path/device" ] || continue
        dev=${path##*/}
        if [ -n "$(ipv4 "$dev")" ]; then echo "$dev"; return; fi
        : "${first:=$dev}"
    done
    echo "$first"
}

eth=$(pick /sys/class/net/en*)
if [ -n "$eth" ]; then
    echo "eth=$eth"
    echo "ethIp=$(ipv4 "$eth")"
    echo "ethGateway=$(gateway "$eth")"
fi

wifi=$(pick /sys/class/net/wl*)
if [ -n "$wifi" ]; then
    echo "wifi=$wifi"
    echo "wifiIp=$(ipv4 "$wifi")"
    echo "wifiGateway=$(gateway "$wifi")"
    echo "wifiSsid=$(iwctl station "$wifi" show | sed -n 's/^.*Connected network *//p' | sed 's/ *$//')"
fi
