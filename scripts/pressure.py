"""汇总 Godot --balance 输出。每个窗口仅计入当时仍在场的轮次。"""
import csv
import statistics
import sys
from collections import defaultdict

def parse(lines):
    for line in lines:
        if line.startswith("policy,seed,"):
            break
    else:
        raise ValueError("找不到 --balance 表头")
    fields = line.strip().split(",")
    results = defaultdict(dict)
    for row in csv.DictReader(lines, fieldnames=fields):
        policy = row.pop("policy")
        values = {key: int(value) for key, value in row.items()}
        results[policy].setdefault(values["seed"], []).append(values)
    if not results:
        raise ValueError("没有模拟记录")
    return results

def summarize(results):
    for policy, games in results.items():
        ends = [game[-1] for game in games.values()]
        print(policy, "局数", len(ends), "失败", sum(r["lost"] for r in ends),
              "终止轮中位数", statistics.median(r["turn"] for r in ends),
              "终止时平均普通砖 HP", round(statistics.mean(r["remaining"] for r in ends), 1))
        for low, high in [(1, 10), (11, 25), (26, 50), (51, 80), (81, 120), (121, sys.maxsize)]:
            rows = [r for game in games.values() for r in game if low <= r["turn"] <= high]
            if not rows:
                continue
            added = sum(r["added"] for r in rows)
            removed = sum(r["removed"] for r in rows)
            ratio = round(added / removed, 3) if removed else "无有效伤害"
            print(f'  {low}–{max(r["turn"] for r in rows)} 轮  样本 {len(rows)}  新增 {added}  消除 {removed}  压力比 {ratio}')

def report(lines):
    summarize(parse(lines))

if __name__ == "__main__":
    report(sys.stdin)
