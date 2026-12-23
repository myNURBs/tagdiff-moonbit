"""Cross-mode acceptance checks against an independent, row-wise reference."""
import json
import random
import subprocess
import tempfile
from pathlib import Path

from check import APP, ROOT, ratio, run, summary


def dump(rows):
    return "\r\n".join(json.dumps(row, ensure_ascii=False) for row in rows)


def for_label(rows, k, label):
    gold = {i for i, row in enumerate(rows) if label in row["gold"]}
    a = {i for i, row in enumerate(rows) if label in row["base"][:k]}
    b = {i for i, row in enumerate(rows) if label in row["trial"][:k]}

    def metrics(p):
        tp = len(p & gold)
        return dict(tp=tp, fp=len(p - gold), fn=len(gold - p),
                    precision=ratio(tp, len(p)), recall=ratio(tp, len(gold)),
                    f1=ratio(2 * tp, len(gold) + len(p)))

    return dict(label=label, support=len(gold), base=metrics(a), trial=metrics(b),
                lost=len((a - b) & gold), recovered=len((b - a) & gold),
                added_fp=len((b - a) - gold), removed_fp=len((a - b) - gold))


def check_reordered_inputs(rows, rng):
    k = 12
    data = dump(rows)
    trial = [dict(id=r["id"], trial=r["trial"]) for r in rows]
    rng.shuffle(trial)
    base = dump([{key: r[key] for key in ("id", "slice", "gold", "base")} for r in rows])
    opts = [k, "--sweep", "--by-label", "--explain-drops"]
    reference = run(data, *opts, status=0)
    with tempfile.TemporaryDirectory() as work:
        path = Path(work) / "新版 2.jsonl"
        path.write_bytes(b"\xef\xbb\xbf" + dump(trial).encode("utf-8"))
        assert run(base, *opts, "--join", path, status=0) == reference
        for bad in (b"\xff", dump(trial[:-1]).encode(), dump(trial + [trial[0]]).encode()):
            path.write_bytes(bad)
            run(base, k, "--join", path, status=2)
    assert reference["curve"] == [
        dict(k=i, overall=summary(rows, i)) for i in range(1, k + 1)
    ]
    assert reference["curve"][-1]["overall"] == reference["overall"]
    labels = dict.fromkeys(label for row in rows
                           for label in row["gold"] + row["base"][:k] + row["trial"][:k])
    assert reference["labels"] == [for_label(rows, k, label) for label in labels]
    assert sum(r["lost"] for r in reference["labels"]) == len(reference["drops"])
    assert run(data, k, "--aggregate", "--sweep", status=0) == {
        key: reference[key] for key in ("k", "curve", "overall")
    }


def check_modes():
    demo = (ROOT / "demo.jsonl").read_text(encoding="utf-8")
    a = run(demo, 2, "--protect", "退款", "--protect", "登录", status=0)
    assert a["protected_lost"] == 0 and a["overall"]["lost"] == 1
    b = run(demo, 2, "--aggregate", "--protect", "物流", status=3)
    assert b == dict(k=2, protected_lost=1, overall=a["overall"])
    for args in (["--protect", "不存在"], ["--protect", "物流", "--fail-on-drop"],
                 ["--aggregate", "--explain-drops"], ["--aggregate", "--by-label"],
                 ["--markdown", "--aggregate"], ["--markdown", "--sweep"], ["--join"]):
        run(demo, 2, *args, status=2)
    run(demo, 101, "--sweep", status=2)
    for k, code in [(2, 3), (3, 0)]:
        result = subprocess.run(["node", str(APP), str(k), "--markdown", "--fail-on-drop"],
                                input=demo, capture_output=True, encoding="utf-8", timeout=20)
        assert result.returncode == code and not result.stderr
        assert "购物" in result.stdout and "总体" in result.stdout
        assert "物流" not in result.stdout and "s01" not in result.stdout


if __name__ == "__main__":
    if not __debug__:
        raise SystemExit("Run without -O so assertions are active")
    generator = random.Random(73041)
    labels = ["标签" + str(i) for i in range(45)] + ["__proto__", "🏕️", "a,b", "x/y"]
    samples = [
        dict(id=f"s{i}", slice=generator.choice(["购物", "账号", "稀有分组"]),
             **{key: generator.sample(labels, generator.randrange(16))
                for key in ("gold", "base", "trial")}) for i in range(1000)
    ]
    check_modes()
    check_reordered_inputs(samples, generator)
    print("PASS: 1000 paired rows, shuffled files, K=1..12, per-label oracle and CLI modes")
