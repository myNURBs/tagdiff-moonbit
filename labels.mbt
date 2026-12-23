///|
/// Count the baseline once, then apply paired changes to reconstruct the trial.
/// A label may be lost in one row and recovered in another.
priv struct LabelCounts {
  mut support : Int32
  mut base_tp : Int32
  mut base_fp : Int32
  mut lost : Int32
  mut recovered : Int32
  mut added_fp : Int32
  mut removed_fp : Int32
}

///|
fn LabelCounts::new() -> LabelCounts {
  {
    support: 0,
    base_tp: 0,
    base_fp: 0,
    lost: 0,
    recovered: 0,
    added_fp: 0,
    removed_fp: 0,
  }
}

///|
fn label_metrics(tp : Int32, fp : Int32, support : Int32) -> Json {
  {
    "tp": @json.to_json(tp),
    "fp": @json.to_json(fp),
    "fn": @json.to_json(support - tp),
    "precision": ratio(tp, tp + fp),
    "recall": ratio(tp, support),
    "f1": ratio(2 * tp, support + tp + fp),
  }
}

///|
fn LabelCounts::report(self : LabelCounts, name : String) -> Json {
  let trial_tp = self.base_tp - self.lost + self.recovered
  let trial_fp = self.base_fp - self.removed_fp + self.added_fp
  {
    "label": @json.to_json(name),
    "support": @json.to_json(self.support),
    "base": label_metrics(self.base_tp, self.base_fp, self.support),
    "trial": label_metrics(trial_tp, trial_fp, self.support),
    "lost": @json.to_json(self.lost),
    "recovered": @json.to_json(self.recovered),
    "added_fp": @json.to_json(self.added_fp),
    "removed_fp": @json.to_json(self.removed_fp),
  }
}

///|
/// Input has already passed parse_case and K validation. Visit only labels
/// present in this row. The ordered map keeps the first visible occurrence.
fn label_report(rows : Array[Case], k : Int32) -> Json {
  let counts : Map[String, LabelCounts] = Map([])
  for row in rows {
    let gold = @set.from_array(row.gold)
    let base = @set.from_array(row.base.iter().take(k).collect())
    let trial = @set.from_array(row.trial.iter().take(k).collect())
    for name in row.gold {
      let entry = counts.get_or_init(name, LabelCounts::new)
      entry.support += 1
      if base.contains(name) {
        entry.base_tp += 1
        if !trial.contains(name) {
          entry.lost += 1
        }
      } else if trial.contains(name) {
        entry.recovered += 1
      }
    }
    for name in row.base.iter().take(k) {
      if !gold.contains(name) {
        let entry = counts.get_or_init(name, LabelCounts::new)
        entry.base_fp += 1
        if !trial.contains(name) {
          entry.removed_fp += 1
        }
      }
    }
    for name in row.trial.iter().take(k) {
      if !gold.contains(name) && !base.contains(name) {
        let entry = counts.get_or_init(name, LabelCounts::new)
        entry.added_fp += 1
      }
    }
  }
  let labels : Array[Json] = []
  for name, entry in counts {
    labels.push(entry.report(name))
  }
  @json.to_json(labels)
}
