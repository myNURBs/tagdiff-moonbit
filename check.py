"""Independent, standard-library oracle. Invoke after the MoonBit release build."""
import json
import random
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parent
APP = ROOT / "_build/js/release/build/tagdiff-moonbit.js"


def run(data, *args, status):
    proc = subprocess.run(
        ["node", str(APP), *map(str, args)], input=data, capture_output=True,
        encoding="utf-8", timeout=20,
    )
    assert proc.returncode == status, (args, proc.returncode, proc.stderr)
    if status == 2:
        assert not proc.stdout and proc.stderr
        return
    return json.loads(proc.stdout)


def ratio(num, den):
    return num / den if den else None


def counts(rows, key, k):
    tp = fp = fn = exact = 0
    for row in rows:
        gold, pred = set(row["gold"]), set(row[key][:k])
        tp += len(gold & pred)
        fp += len(pred - gold)
        fn += len(gold - pred)
        exact += gold == pred
    return dict(tp=tp, fp=fp, fn=fn, precision=ratio(tp, tp + fp),
                recall=ratio(tp, tp + fn), f1=ratio(2*tp, 2*tp + fp + fn),
                exact_match=ratio(exact, len(rows)))


def movement(row, k):
    g, a, b = set(row["gold"]), set(row["base"][:k]), set(row["trial"][:k])
    return dict(lost=(a-b)&g, recovered=(b-a)&g, added_fp=b-a-g, removed_fp=a-b-g)


def summary(rows, k):
    totals = dict.fromkeys(("lost", "recovered", "added_fp", "removed_fp"), 0)
    for row in rows:
        for name, labels in movement(row, k).items():
            totals[name] += len(labels)
    return dict(rows=len(rows), base=counts(rows,"base",k), trial=counts(rows,"trial",k), **totals)


def verify(rows, k):
    expected = summary(rows, k)
    data = "\r\n".join(json.dumps(row, ensure_ascii=False) for row in rows)
    out = run(data, k, "--fail-on-drop", status=3 if expected["lost"] else 0)
    assert out["overall"] == expected and out["k"] == k
    assert out["slices"] == [
        dict(slice=s, result=summary([r for r in rows if r["slice"] == s], k))
        for s in dict.fromkeys(r["slice"] for r in rows)
    ]
    changes = []
    for row in rows:
        diff = movement(row, k)
        if any(diff.values()):
            order = dict(lost="gold", recovered="gold", added_fp="trial", removed_fp="base")
            details = {name:[x for x in row[order[name]] if x in xs] for name,xs in diff.items()}
            changes.append(dict(id=row["id"], slice=row["slice"], **details))
    assert changes == out["changes"]
    ranked = run(data, k, "--fail-on-drop", "--explain-drops", status=3 if expected["lost"] else 0)
    drops = []
    for row in rows:
        lost = movement(row, k)["lost"]
        for label in row["gold"]:
            if label not in lost:
                continue
            trial = row["trial"]
            rank = trial.index(label) + 1 if label in trial else None
            drops.append(dict(id=row["id"], label=label, base_rank=row["base"].index(label) + 1,
                              trial_rank=rank, reason="below_k" if rank else "not_listed"))
    assert ranked.pop("drops") == drops and ranked == out
    assert len(drops) == expected["lost"]
    return out


if __name__ == "__main__":
    if not __debug__:
        raise SystemExit("Run without -O so assertions are active")
    demo = (ROOT / "demo.jsonl").read_text(encoding="utf-8")
    rows = [json.loads(s) for s in demo.splitlines()]
    golden = json.loads((ROOT / "expected.json").read_text(encoding="utf-8"))
    assert run(demo, 2, status=0) == verify(rows, 2) == golden
    verify(rows, 3)
    explained = run(demo, 2, "--explain-drops", status=0)
    assert explained == run(demo, 2, "--explain-drops", "--fail-on-drop", status=3)
    assert explained["drops"] == [dict(id="s01", label="物流", base_rank=2, trial_rank=3,
                                       reason="below_k")]
    assert "drops" not in golden
    for flag in ("--explain-drops", "--fail-on-drop"):
        run(demo, 2, flag, flag, status=2)
    randomizer = random.Random(13579)
    alphabet = ["a","中文","A","问号?","🧊","__proto__","a,b","x/y"]
    random_rows = [
        dict(id=str(i), slice=randomizer.choice(["甲", "乙", "long tail", "🧊"]),
             **{name: randomizer.sample(alphabet,randomizer.randrange(9))
                for name in ("gold","base","trial")}) for i in range(250)
    ]
    for k in (1, 2, 3, 5, 8, 20):
        verify(random_rows, k)
    for bad in ((), ("0",), ("-1",), ("1.5",), ("a",), ("1","--unknown")):
        run(demo, *bad, status=2)
    for invalid in ("", "{}", demo + demo, demo + "{"):
        run(invalid, 2, status=2)
    print("PASS: demo k=2,3; 250 synthetic rows x 6 k values; rank evidence; 12 invalid cases")
