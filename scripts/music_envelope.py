"""在仓库根目录运行，将项目原配乐分析成三频段强度表。依赖 FFmpeg 和 NumPy。"""
from pathlib import Path
import subprocess
import numpy as np

RATE = 16000
STEP = 800
BANDS = [(35, 200), (200, 1700), (1700, 7800)]


def analyze():
    pcm = subprocess.check_output([
        "ffmpeg", "-loglevel", "error", "-i", "audio/moon.ogg", "-ac", "1",
        "-ar", str(RATE), "-f", "f32le", "-",
    ])
    samples = np.frombuffer(pcm, dtype="<f4")
    freq = np.fft.rfftfreq(2 * STEP, 1 / RATE)
    frames = np.lib.stride_tricks.sliding_window_view(np.pad(samples, STEP), 2 * STEP)
    power = np.abs(np.fft.rfft(frames[::STEP] * np.hanning(2 * STEP)))
    levels = np.array([
        np.linalg.norm(power[:, (freq >= low) & (freq < high)], axis=1)
        for low, high in BANDS
    ]).T
    return np.clip(levels / np.maximum(np.percentile(levels, 98, axis=0), 1e-6), 0, 1)


if __name__ == "__main__":
    data = analyze()
    rows = ["extends RefCounted", "# moon.ogg 每秒 20 次低、中、高频能量包络。",
            f"const RATE = {RATE // STEP}", "const DATA = ["]
    for i in range(0, len(data), 16):
        row = (int(a * 255) << 16 | int(b * 255) << 8 | int(c * 255)
               for a, b, c in data[i:i+16])
        rows.append("\t" + ",".join(map(str, row)) + ",")
    Path("art/envelope.gd").write_text("\n".join(rows + ["]", ""]), encoding="utf-8")
