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
  if unsafe_name(s) {
    raise BadData("\{field}: unsafe or invisible characters")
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

///|
/// Reject unsafe single-line fields before rendering them for review.
/// Joiners are legitimate inside words or emoji, but cannot form a name alone.
fn unsafe_name(s : String) -> Bool {
  let mut visible = false
  let mut ending_space = false
  for c in s {
    let n = c.to_int()
    if n < 32 ||
      (n >= 127 && n <= 159) ||
      n == 0x061C ||
      n == 0x200E ||
      n == 0x200F ||
      (n >= 0x2028 && n <= 0x202E) ||
      (n >= 0x2066 && n <= 0x2069) ||
      n == 0xFEFF ||
      n == 0x200B {
      return true
    }
    ending_space = n == 32 ||
      n == 0xA0 ||
      n == 0x1680 ||
      (n >= 0x2000 && n <= 0x200A) ||
      n == 0x202F ||
      n == 0x205F ||
      n == 0x3000
    if !visible && ending_space {
      return true
    }
    if !ending_space &&
      n != 0x200C &&
      n != 0x200D &&
      n != 0x2060 &&
      (n < 0xFE00 || n > 0xFE0F) {
      visible = true
    }
  }
  !visible || ending_space
}
