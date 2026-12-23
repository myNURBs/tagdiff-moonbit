///|
/// Positions in the complete candidate lists supplied by the caller.
/// A missing candidate has no known rank, even if a model ranked it elsewhere.
fn record_drops(row : Case, lost : Array[String], out : Array[Json]) -> Unit {
  if lost.is_empty() {
    return
  }
  let before : Map[String, Int32] = Map([])
  let after : Map[String, Int32] = Map([])
  for i, label in row.base {
    before[label] = i + 1
  }
  for i, label in row.trial {
    after[label] = i + 1
  }
  for label in lost {
    let (trial_rank, reason) : (Json, String) = match after.get(label) {
      Some(n) => (@json.to_json(n), "below_k")
      None => (@json.null, "not_listed")
    }
    out.push({
      "id": @json.to_json(row.id),
      "label": @json.to_json(label),
      "base_rank": @json.to_json(before[label]),
      "trial_rank": trial_rank,
      "reason": @json.to_json(reason),
    })
  }
}
