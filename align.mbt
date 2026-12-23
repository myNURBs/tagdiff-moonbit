///|
/// Retain physical line numbers even when the input contains blank lines.
priv struct SourceRow {
  line : Int32
  fields : Map[String, Json]
}

///|
/// Use only field names and fixed messages in errors. JSON decoder errors may
/// contain raw keys or values supplied by the caller.
fn parse_source_row(
  line : StringView,
  baseline~ : Bool,
) -> (String, Map[String, Json]) raise BadData {
  let obj = @json.parse(line, reject_duplicate_keys=true) catch {
    _ => raise BadData("invalid JSON, duplicate key or excessive nesting")
  }
  guard obj is Object(fields) else { raise BadData("expected an object") }
  guard fields.get("id") is Some(String(id)) else {
    raise BadData("id: expected a string")
  }
  check_name(id, "id")
  if baseline {
    guard fields.get("slice") is Some(String(slice)) else {
      raise BadData("slice: expected a string")
    }
    check_name(slice, "slice")
  }
  let array_keys = if baseline { ["gold", "base"] } else { ["trial"] }
  for key in array_keys {
    guard fields.get(key) is Some(value) else {
      raise BadData("\{key}: missing field")
    }
    let labels : Array[String] = @json.from_json(value) catch {
      _ => raise BadData("\{key}: expected a string array")
    }
    check_labels(labels, key)
  }
  let expected = if baseline { 4 } else { 2 }
  if fields.length() != expected {
    raise BadData("unexpected field")
  }
  (id, fields)
}

///|
fn read_source_rows(
  input : String,
  baseline~ : Bool,
) -> Map[String, SourceRow] raise BadData {
  let source = if baseline { "base" } else { "trial" }
  let rows : Map[String, SourceRow] = Map([])
  let mut number = 0
  for line in input.split("\n") {
    number += 1
    if line.trim().is_empty() {
      continue
    }
    let (id, fields) = parse_source_row(line, baseline~) catch {
      BadData(msg) => raise BadData("\{source} line \{number}: \{msg}")
    }
    if rows.get(id) is Some(first) {
      raise BadData(
        "\{source} line \{number}: duplicate id (first seen on line \{first.line})",
      )
    }
    rows[id] = { line: number, fields, }
  }
  rows
}

///|
/// Strict one-to-one join. Map iteration is in insertion order. Do not lose
/// examples by performing a partial inner join or filling absent predictions.
fn align_inputs(
  base_text : String,
  trial_text : String,
) -> Result[String, String] {
  let base_rows = read_source_rows(base_text, baseline=true) catch {
    BadData(msg) => return Err(msg)
  }
  let trial_rows = read_source_rows(trial_text, baseline=false) catch {
    BadData(msg) => return Err(msg)
  }
  if base_rows.is_empty() && trial_rows.is_empty() {
    return Err("base and trial: no input rows")
  }
  let out = StringBuilder()
  for id, row in base_rows {
    guard trial_rows.remove_and_get(id) is Some(other) else {
      return Err("base line \{row.line}: id missing from trial")
    }
    let joined : Json = {
      "id": row.fields["id"],
      "slice": row.fields["slice"],
      "gold": row.fields["gold"],
      "base": row.fields["base"],
      "trial": other.fields["trial"],
    }
    out.write_string(joined.stringify())
    out.write_char('\n')
  }
  for _, extra in trial_rows {
    return Err("trial line \{extra.line}: id missing from base")
  }
  Ok(out.to_string())
}
