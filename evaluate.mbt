///|
/// Absolute counts avoid averaging per-slice ratios with different support.
priv struct Counts {
  mut tp : Int32
  mut fp : Int32
  mut fn_count : Int32
  mut exact : Int32
}

///|
fn Counts::new() -> Counts {
  { tp: 0, fp: 0, fn_count: 0, exact: 0, }
}

///|
fn Counts::add(
  self : Counts,
  tp : Int32,
  n_gold : Int32,
  n_pred : Int32,
) -> Unit {
  self.tp += tp
  self.fp += n_pred - tp
  self.fn_count += n_gold - tp
  if tp == n_pred && tp == n_gold {
    self.exact += 1
  }
}

///|
fn ratio(n : Int32, d : Int32) -> Json {
  if d == 0 {
    @json.null
  } else {
    @json.to_json(n.to_double() / d.to_double())
  }
}

///|
fn Counts::metrics(self : Counts, rows : Int32) -> Json {
  let tp = self.tp
  {
    "tp": @json.to_json(tp),
    "fp": @json.to_json(self.fp),
    "fn": @json.to_json(self.fn_count),
    "precision": ratio(tp, tp + self.fp),
    "recall": ratio(tp, tp + self.fn_count),
    "f1": ratio(2 * tp, 2 * tp + self.fp + self.fn_count),
    "exact_match": ratio(self.exact, rows),
  }
}

///|
priv struct Group {
  mut rows : Int32
  base : Counts
  trial : Counts
  mut lost : Int32
  mut recovered : Int32
  mut added_fp : Int32
  mut removed_fp : Int32
}

///|
fn Group::new() -> Group {
  {
    rows: 0,
    base: Counts::new(),
    trial: Counts::new(),
    lost: 0,
    recovered: 0,
    added_fp: 0,
    removed_fp: 0,
  }
}

///|
/// Event order follows gold or the prediction ranking so a report can be diffed.
#derive(ToJson)
priv struct Change {
  id : String
  slice : String
  lost : Array[String]
  recovered : Array[String]
  added_fp : Array[String]
  removed_fp : Array[String]
}

///|
fn Change::changed(self : Change) -> Bool {
  self.lost.length() +
  self.recovered.length() +
  self.added_fp.length() +
  self.removed_fp.length() >
  0
}

///|
fn Group::add(
  self : Group,
  gold : Int32,
  n_base : Int32,
  n_trial : Int32,
  hits : Int32,
  ch : Change,
) -> Unit {
  self.rows += 1
  self.base.add(hits, gold, n_base)
  self.trial.add(hits - ch.lost.length() + ch.recovered.length(), gold, n_trial)
  self.lost += ch.lost.length()
  self.recovered += ch.recovered.length()
  self.added_fp += ch.added_fp.length()
  self.removed_fp += ch.removed_fp.length()
}

///|
fn Group::report(self : Group) -> Json {
  {
    "rows": @json.to_json(self.rows),
    "base": self.base.metrics(self.rows),
    "trial": self.trial.metrics(self.rows),
    "lost": @json.to_json(self.lost),
    "recovered": @json.to_json(self.recovered),
    "added_fp": @json.to_json(self.added_fp),
    "removed_fp": @json.to_json(self.removed_fp),
  }
}

///|
/// Compare the same example under two prompts, keeping the complete gold set.
fn score(row : Case, k : Int32, all : Group, group : Group) -> Change {
  let base = row.base.iter().take(k).collect()
  let trial = row.trial.iter().take(k).collect()
  let g = @set.from_array(row.gold)
  let b = @set.from_array(base)
  let t = @set.from_array(trial)
  let ch : Change = {
    id: row.id,
    slice: row.slice,
    lost: row.gold.filter(x => b.contains(x) && !t.contains(x)),
    recovered: row.gold.filter(x => !b.contains(x) && t.contains(x)),
    added_fp: trial.filter(x => !g.contains(x) && !b.contains(x)),
    removed_fp: base.filter(x => !g.contains(x) && !t.contains(x)),
  }
  let hits = g.intersection(b).length()
  all.add(g.length(), b.length(), t.length(), hits, ch)
  group.add(g.length(), b.length(), t.length(), hits, ch)
  ch
}

///|
/// Returns the JSON report and a strict flag for losses, even when net recall rises.
pub fn compare(
  input : String,
  k : Int32,
  explain_drops~ : Bool = false,
  protect~ : Array[String] = [],
  aggregate~ : Bool = false,
  by_label~ : Bool = false,
  sweep~ : Bool = false,
) -> Result[(Json, Bool), String] {
  if k < 1 {
    return Err("k must be positive")
  }
  if sweep && k > 100 {
    return Err("--sweep accepts K up to 100")
  }
  if by_label && aggregate {
    return Err("--by-label cannot be combined with --aggregate")
  }
  let ranked : Array[Case] = []
  if aggregate && explain_drops {
    return Err("--aggregate cannot include --explain-drops")
  }
  let watch = match Watch::new(protect) {
    Ok(w) => w
    Err(msg) => return Err(msg)
  }
  let ids : @set.Set[String] = @set.from_array([])
  let groups : Map[String, Group] = Map([])
  let all = Group::new()
  let changes : Array[Change] = []
  let drops : Array[Json] = []
  let mut number = 0
  for line in input.split("\n") {
    number += 1
    if line.trim().is_empty() {
      continue
    }
    let row = parse_case(line) catch {
      BadData(msg) => return Err("line \{number}: \{msg}")
    }
    if ids.contains(row.id) {
      return Err("line \{number}: duplicate id")
    }
    ids.insert(row.id)
    if by_label || sweep {
      ranked.push(row)
    }
    let key = if aggregate { "" } else { row.slice }
    if !groups.contains(key) {
      groups[key] = Group::new()
    }
    let ch = score(row, k, all, groups[key])
    watch.observe(row, ch)
    if explain_drops {
      record_drops(row, ch.lost, drops)
    }
    if !aggregate && ch.changed() {
      changes.push(ch)
    }
  }
  if all.rows == 0 {
    return Err("no input rows")
  }
  let out : Json = { "k": @json.to_json(k), "overall": all.report() }
  if !aggregate && out is Object(fields) {
    let slices : Array[Json] = []
    for name, group in groups {
      slices.push({ "slice": @json.to_json(name), "result": group.report() })
    }
    fields["slices"] = @json.to_json(slices)
    fields["changes"] = @json.to_json(changes)
    if by_label {
      fields["labels"] = label_report(ranked, k)
    }
    if explain_drops {
      fields["drops"] = @json.to_json(drops)
    }
  }
  if sweep && out is Object(fields) {
    fields["curve"] = sweep_report(ranked, k)
  }
  if watch.seen.length() != watch.expected.length() {
    return Err("protect: label missing from gold data")
  }
  if !protect.is_empty() && out is Object(fields) {
    fields["protected_lost"] = @json.to_json(watch.lost)
  }
  Ok((out, if protect.is_empty() { all.lost > 0 } else { watch.lost > 0 }))
}
