#!/usr/bin/env python3
"""「ポーン」というチャイム音を鳴らす (標準ライブラリと pw-play のみ)

例: chime.py                       鳴らす
    chime.py --freq 880 --decay 0.2   高さと余韻を変えて鳴らす
"""
import argparse
import array
import math
import subprocess
import sys

# (倍音, 強さ, 減衰の速さ)。高い倍音ほど早く消すと鐘や木琴のような丸い音になる
PARTIALS = [(1, 1.0, 1.0), (2, 0.35, 1.8), (3, 0.12, 3.0), (4.2, 0.06, 5.0)]


def generate(freq, length, decay, volume, rate):
    count = int(length * rate)
    total = sum(p[1] for p in PARTIALS)
    samples = array.array('h')
    for i in range(count):
        t = i / rate
        value = sum(amp * math.exp(-t * speed / decay) * math.sin(2 * math.pi * freq * ratio * t)
                    for ratio, amp, speed in PARTIALS) / total
        # 立ち上がり 4ms と終わり 30ms をなだらかにして「プチッ」を防ぐ
        fade = min(1, t / 0.004, (count - i) / rate / 0.03)
        samples.append(round(32767 * volume * fade * value))
    return samples


def main():
    p = argparse.ArgumentParser(description='「ポーン」というチャイム音を鳴らす')
    p.add_argument('--freq', type=float, default=660, help='高さ Hz (既定: 660)')
    p.add_argument('--length', type=float, default=0.5, help='長さ 秒 (既定: 0.5)')
    p.add_argument('--decay', type=float, default=0.12, help='余韻 秒。大きいほど長く響く (既定: 0.12)')
    p.add_argument('--volume', type=float, default=0.2, help='大きさ 0〜1 (既定: 0.2)')
    p.add_argument('--rate', type=int, default=24000, help='サンプリング周波数 (既定: 24000)')
    args = p.parse_args()
    if not 0 <= args.volume <= 1:
        p.error('--volume は 0〜1 で指定してください')
    if min(args.freq, args.length, args.decay, args.rate) <= 0:
        p.error('--freq --length --decay --rate は正の値で指定してください')

    samples = generate(args.freq, args.length, args.decay, args.volume, args.rate)
    try:
        return subprocess.run(['pw-play', '--raw', '--format=s16', '--channels=1', f'--rate={args.rate}', '-'],
                              input=samples.tobytes()).returncode
    except FileNotFoundError:
        sys.exit('chime.py: pw-play が見つかりません (pipewire-bin)')


if __name__ == '__main__':
    sys.exit(main())
