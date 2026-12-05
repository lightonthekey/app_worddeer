#!/usr/bin/env python3
"""生成游戏音效（纯合成，无版权素材）。

    python tools/gen_sfx.py

产出 assets/sounds/{success,finish}.wav（44.1kHz / 16bit / 单声道）。

音色直接对齐网页版工具 engmatch.html 的 WebAudio 写法，听感保持一致：

    playSuccess()   = beep(660, .12) + beep(880, .12, delay .12)
    playMilestone() = [523, 659, 784, 1046] 各 0.15s，间隔 0.11s

网页里 `beep` 就是一个裸正弦振荡器 + 固定增益。这里照搬频率、时长、间隔，
只补了 4ms 的起落沿 —— 浏览器里振荡器硬切会有"啪"的一声爆音，
手机小喇叭上尤其明显；4ms 的渐变听不出来，但能消掉那个爆音。

为什么内置 wav 而不是调系统提示音：离线可播、延迟低，
连打十几次不会排队，也不会跟单词发音抢播放通道。
"""
import math
import os
import struct
import wave

SR = 44100


def tone(freq: float, dur: float, amp: float = 1.0, edge: float = 0.004) -> list[float]:
    """一段正弦音，起落各 4ms 线性渐变（等效于网页里那声 beep）。"""
    n = int(SR * dur)
    edge_n = max(1, int(SR * edge))
    out = [0.0] * n
    for i in range(n):
        g = 1.0
        if i < edge_n:
            g = i / edge_n
        elif i > n - edge_n:
            g = max(0.0, (n - i) / edge_n)
        out[i] = amp * g * math.sin(2 * math.pi * freq * i / SR)
    return out


def place(dst: list[float], src: list[float], at: float, gain: float = 1.0) -> None:
    start = int(at * SR)
    need = start + len(src)
    if need > len(dst):
        dst.extend([0.0] * (need - len(dst)))
    for i, v in enumerate(src):
        dst[start + i] += v * gain


def normalize(buf: list[float], peak: float = 0.5) -> list[float]:
    m = max((abs(v) for v in buf), default=0.0)
    if m <= 0:
        return buf
    k = peak / m
    return [v * k for v in buf]


def write_wav(path: str, buf: list[float]) -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    frames = bytearray()
    for v in buf:
        s = int(max(-1.0, min(1.0, v)) * 32767)
        frames += struct.pack("<h", s)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(bytes(frames))
    print(f"{path}  {len(buf) / SR:.2f}s  {os.path.getsize(path) / 1024:.0f}KB")


def success() -> list[float]:
    """配对成功：660Hz → 880Hz，各 0.12s，紧接不重叠，总 0.24s。"""
    buf: list[float] = []
    place(buf, tone(660, 0.12), 0.0)
    place(buf, tone(880, 0.12), 0.12)
    return normalize(buf, 0.50)


def finish() -> list[float]:
    """一关结算：C5-E5-G5-C6 四音上行，各 0.15s，间隔 0.11s，总 0.48s。"""
    buf: list[float] = []
    for i, f in enumerate([523, 659, 784, 1046]):
        place(buf, tone(f, 0.15, amp=1.2), i * 0.11)
    return normalize(buf, 0.52)


if __name__ == "__main__":
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    write_wav(os.path.join(root, "assets", "sounds", "success.wav"), success())
    write_wav(os.path.join(root, "assets", "sounds", "finish.wav"), finish())
