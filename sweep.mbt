///|
/// A single ranking prefix for one row. Input validation rules out duplicates.
priv struct SweepPrefix {
  seen : @set.Set[String]
  mut hits : Int32
}

///|
fn SweepPrefix::new() -> SweepPrefix {
  { seen: @set.from_array([]), hits: 0, }
}

///|
/// Record only the change caused by this rank. An exact set can become
/// inexact again after a later false positive.
fn SweepPrefix::advance(
  self : SweepPrefix,
  name : String,
  gold : @set.Set[String],
  delta : Counts,
) -> Bool {
  if self.hits == gold.length() && self.hits == self.seen.length() {
    delta.exact -= 1
  }
  self.seen.insert(name)
  let hit = gold.contains(name)
  if hit {
    self.hits += 1
    delta.tp += 1
    delta.fn_count -= 1
  } else {
    delta.fp += 1
  }
  if self.hits == gold.length() && self.hits == self.seen.length() {
    delta.exact += 1
  }
  hit
}

///|
fn accumulate_sweep_counts(total : Counts, delta : Counts) -> Unit {
  total.tp += delta.tp
  total.fp += delta.fp
  total.fn_count += delta.fn_count
  total.exact += delta.exact
}

///|
/// Each candidate enters one prefix once. Adding a label already present on
/// the other side cancels that side's earlier event, even at the same rank.
fn sweep_report(rows : Array[Case], k : Int32) -> Json {
  let deltas = Array::makei(k, _ => Group::new())
  let total = Group::new()
  total.rows = rows.length()
  for row in rows {
    let gold = @set.from_array(row.gold)
    let base = SweepPrefix::new()
    let trial = SweepPrefix::new()
    // Rank zero predicts nothing, which exactly matches an empty gold set.
    total.base.add(0, gold.length(), 0)
    total.trial.add(0, gold.length(), 0)
    for i in 0..<k {
      if i >= row.base.length() && i >= row.trial.length() {
        break
      }
      let diff = deltas[i]
      if i < row.base.length() {
        let name = row.base[i]
        let hit = base.advance(name, gold, diff.base)
        match (hit, trial.seen.contains(name)) {
          (true, false) => diff.lost += 1
          (true, true) => diff.recovered -= 1
          (false, false) => diff.removed_fp += 1
          (false, true) => diff.added_fp -= 1
        }
      }
      if i < row.trial.length() {
        let name = row.trial[i]
        let hit = trial.advance(name, gold, diff.trial)
        match (hit, base.seen.contains(name)) {
          (true, false) => diff.recovered += 1
          (true, true) => diff.lost -= 1
          (false, false) => diff.added_fp += 1
          (false, true) => diff.removed_fp -= 1
        }
      }
    }
  }
  let curve : Array[Json] = []
  for i, diff in deltas {
    accumulate_sweep_counts(total.base, diff.base)
    accumulate_sweep_counts(total.trial, diff.trial)
    total.lost += diff.lost
    total.recovered += diff.recovered
    total.added_fp += diff.added_fp
    total.removed_fp += diff.removed_fp
    curve.push({ "k": @json.to_json(i + 1), "overall": total.report() })
  }
  @json.to_json(curve)
}
