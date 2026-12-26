"""校验结算边界、截尾与缺失数据。"""
import unittest

from report import SEEDS, outcomes, stress


def game(turns, lost):
    return [dict(turn=i, lost=int(lost and i == turns), remaining=1, added=0, removed=0)
            for i in range(1, turns+1)]


class ReportTest(unittest.TestCase):
    def setUp(self):
        self.games = {seed: game(100, False) for seed in SEEDS}

    def test_settlement(self):
        for seed, turn in zip(SEEDS, (30, 40, 50, 60, 70, 80, 90, 100)):
            self.games[seed] = game(turn, True)
        self.assertEqual(outcomes(self.games), ({30: 7, 40: 6, 50: 5, 60: 4, 70: 3, 80: 2, 90: 1, 100: 0}, 65, 1))

    def test_survival_at_limit(self):
        self.assertEqual(outcomes(self.games)[0], dict.fromkeys(range(30, 101, 10), 8))

    def test_old_limit_is_incomplete(self):
        self.games[1000] = game(50, False)
        self.assertRaises(ValueError, outcomes, self.games)

    def test_over_limit(self):
        self.games[1000] = game(101, True)
        self.assertRaises(ValueError, outcomes, self.games)

    def test_missing_seed(self):
        del self.games[1000]
        self.assertRaises(ValueError, outcomes, self.games)

    def test_incomplete(self):
        self.games[1000].pop()
        self.assertRaises(ValueError, outcomes, self.games)

    def test_after_loss(self):
        self.games[1000][9]["lost"] = 1
        self.assertRaises(ValueError, outcomes, self.games)

    def test_stress(self):
        log = "".join(f"{i} 10 0 15000.0\n" for i in range(6))
        log += "peak 10 ticks 10 p95 us 3000 total ms 30\n"
        log += "".join(f"Fast run {i} wave 20 score 100\n" for i in range(1000, 1003))
        self.assertEqual(stress(log)["完全收球组数"], 6)
        self.assertRaises(ValueError, stress, log.replace("wave 20", "wave 41"))
        self.assertRaises(ValueError, stress, log.replace("10 0 15000", "10 1 15000"))


if __name__ == "__main__":
    unittest.main()
