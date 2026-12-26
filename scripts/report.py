"""ST-003 固定样本的完整性检查和 GitHub 摘要。"""
import re
import statistics
import sys
from pathlib import Path

import pressure

POLICIES = ("high", "priority", "search", "random")
SEEDS = range(1000, 1008)
CHECKPOINTS = tuple(range(30, 101, 10))
LIMIT = CHECKPOINTS[-1]


def outcomes(games):
    if set(games) != set(SEEDS):
        raise ValueError("种子集合不完整")
    ends = []
    for seed, rows in games.items():
        for turn, row in enumerate(rows, 1):
            if (row["turn"] != turn or turn > LIMIT or row["lost"] not in (0, 1)
                    or (row["lost"] and turn != len(rows))
                    or min(row["remaining"], row["added"], row["removed"]) < 0):
                raise ValueError(f"种子 {seed} 第 {turn} 轮记录异常")
        if not rows or (len(rows) < LIMIT and not rows[-1]["lost"]):
            raise ValueError(f"种子 {seed} 结果截断")
        ends.append(rows[-1])

    def survived(turn):
        return sum(r["turn"] - r["lost"] >= turn for r in ends)

    return ({t: survived(t) for t in CHECKPOINTS}, statistics.median(r["turn"] for r in ends),
            round(statistics.mean(r["remaining"] for r in ends), 1))


def stress(log):
    samples = re.findall(r"^(\d+) (\d+) (\d+) ([\d.]+)$", log, re.M)
    totals = re.findall(r"^peak (\d+) ticks (\d+) p95 us (\d+) total ms (\d+)$", log, re.M)
    runs = re.findall(r"^Fast run (\d+) wave (\d+) score \d+$", log, re.M)
    restored = re.findall(r"^Round 40 restored (\d+) balls \d+$", log, re.M)
    if ([int(s[0]) for s in samples] != list(range(6)) or len(totals) != 1
            or any(int(s[2]) or float(s[3]) <= 0 for s in samples)
            or [int(s) for s, _ in runs] != [1000, 1001, 1002]
            or any(seed not in restored for seed, wave in runs if int(wave) > 40)):
        raise ValueError("压测、收球或长局恢复结果异常")
    peak, ticks, p95, total = map(int, totals[0])
    if min(peak, ticks, p95, total) <= 0:
        raise ValueError("压测指标无效")
    return {"物理更新 P95 (ms)": p95/1000, "六组耗时 (ms)": total,
            "峰值球数": peak, "物理更新次数": ticks,
            "静态内存采样最大值 (MiB)": round(max(float(s[3]) for s in samples)/2**20, 3),
            "完全收球组数": len(samples), "第 40 轮成功恢复局数": len(restored)}


def load(folder):
    with (folder / "balance.log").open() as stream:
        data = pressure.parse(stream)
    if set(data) != set(POLICIES):
        raise ValueError("策略集合不完整")
    return ((folder / "commit").read_text().strip(), stress((folder / "stress.log").read_text()),
            {p: outcomes(data[p]) for p in POLICIES}, data)


def rate(n):
    return f"{n}/{len(SEEDS)} ({100*n/len(SEEDS):.1f}%)"


def report(current, previous=None):
    sha, stats, scores, raw = load(current)
    base, old, prior, _ = load(previous) if previous else ("无可比提交，建立基线", {}, {}, {})
    print(f"## 星潮自动测试通过\n\n本次 `{sha}`  \n基线 `{base}`\n")
    print(f"Godot 4.7.2 · 480×840 · 种子 1000–1007 · 上限 {LIMIT} 轮 · 搜索每轮 4 个候选（首轮直射）\n")
    print("|压测指标|本次|基线|变化|\n|---|---:|---:|---:|")
    for key, value in stats.items():
        delta = f"{(value/old[key]-1)*100:+.1f}%" if old.get(key) else "—"
        print(f"|{key}|{value}|{old.get(key,'—')}|{delta}|")
    print("\n单次耗时受机器波动影响，需复测确认退化。无界面物理耗时不能推算手机帧率。")
    for p, (counts, median, hp) in scores.items():
        if p in ("high", "random"):
            print("\n### " + ("随机参考" if p == "random" else "各轮结算后存活率"))
            columns = ["策略", *(f"{t} 轮" for t in CHECKPOINTS), "终止轮中位数", "平均剩余普通砖 HP"]
            print("\n|" + "|".join(columns) + "|")
            print("|---|" + "---:|" * (len(columns)-1))
        print("|" + "|".join([p, *map(rate, counts.values()), str(median), str(hp)]) + "|")
    print(f"\n分母为每种策略全部开局。结算失败不计当轮存活。第 {LIMIT} 轮仍存活为右截尾。存活率不代表真人胜率，也不决定测试通过。")
    if prior:
        print("\n### 存活率与基线对照\n\n|策略|轮次|本次|基线|变化（百分点）|")
        print("|---|---:|---:|---:|---:|")
        for p, (counts, _, _) in scores.items():
            for turn, count in counts.items():
                old_count = prior[p][0][turn]
                delta = 100*(count-old_count)/len(SEEDS)
                print(f"|{p}|{turn}|{rate(count)}|{rate(old_count)}|{delta:+.1f}|")
    print("\n### 本次分段压力\n\n```")
    pressure.summarize(raw)
    print("```")


if __name__ == "__main__":
    report(*map(Path, sys.argv[1:]))
