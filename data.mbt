///|
/// A single joined example. Gold is unordered, predictions are ranked.
#derive(FromJson)
priv struct Case {
  id : String
  slice : String
  gold : Array[String]
  base : Array[String]
  trial : Array[String]
}

///|
priv suberror BadData {
  BadData(String)
}

///|
fn check_name(s : String, field : String) -> Unit raise BadData {
  if s.is_empty() || s.trim().to_owned() != s {
    raise BadData("\{field}: empty or padded value")
  }
}

///|
fn check_labels(items : Array[String], field : String) -> Unit raise BadData {
  let seen : @set.Set[String] = @set.from_array([])
  for item in items {
    check_name(item, field)
    if seen.contains(item) {
      raise BadData("\{field}: duplicate label")
    }
    seen.insert(item)
  }
}

///|
fn parse_case(line : StringView) -> Case raise BadData {
  let json = @json.parse(line, reject_duplicate_keys=true) catch {
    _ => raise BadData("invalid JSON, duplicate key or excessive nesting")
  }
  let row : Case = @json.from_json(json) catch {
    _ =>
      raise BadData(
        "expected id, slice strings and gold, base, trial string arrays",
      )
  }
  match json {
    Object(fields) if fields.length() == 5 => ()
    _ => raise BadData("unexpected field")
  }
  check_name(row.id, "id")
  check_name(row.slice, "slice")
  check_labels(row.gold, "gold")
  check_labels(row.base, "base")
  check_labels(row.trial, "trial")
  row
}
