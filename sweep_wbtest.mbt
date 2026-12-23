///|
/// Compare every JSON field, including undefined ratios and exact match,
/// against the ordinary one-cutoff evaluator.
fn check_sweep(input : String, k : Int32) -> Unit raise {
  let rows : Array[Case] = []
  for line in input.split("\n") {
    if !line.trim().is_empty() {
      rows.push(parse_case(line))
    }
  }
  guard sweep_report(rows, k) is Array(points) else { fail("expected a curve") }
  assert_true(points.length() == k)
  for i, point in points {
    guard compare(input, i + 1) is Ok((Object(report), _)) else {
      fail("unexpected comparison error")
    }
    let expected : Json = {
      "k": @json.to_json(i + 1),
      "overall": report["overall"],
    }
    assert_true(point == expected)
  }
}

///|
test "a later hit repairs a loss while a new false positive breaks exact match" {
  let input =
    #|{"id":"a","slice":"x","gold":["A"],"base":["A","B"],"trial":["B","A"]}
  check_sweep(input, 3)
}

///|
test "same-rank matches and simultaneous crossed ranks cancel events" {
  let input =
    #|{"id":"a","slice":"x","gold":["A","B"],"base":["A","X","B","Y"],"trial":["B","Y","A","X"]}
    #|{"id":"b","slice":"x","gold":["C"],"base":["C","Z"],"trial":["C","Z"]}
    #|{"id":"c","slice":"y","gold":["D","E","F"],"base":["D","E"],"trial":["D","F","E"]}
  check_sweep(input, 5)
}

///|
test "empty gold, empty predictions and unequal lengths keep their plateau" {
  let input =
    #|{"id":"a","slice":"s","gold":[],"base":[],"trial":[]}
    #|{"id":"b","slice":"s","gold":[],"base":["a","b"],"trial":[]}
    #|{"id":"c","slice":"s","gold":[],"base":[],"trial":["a"]}
    #|{"id":"d","slice":"s","gold":["🚀","z"],"base":[],"trial":["🚀"]}
    #|{"id":"e","slice":"s","gold":["z"],"base":["z","🚀"],"trial":[]}
  check_sweep(input, 100)
}

///|
test "zero-denominator ratios stay null when there are no positives" {
  let input =
    #|{"id":"a","slice":"s","gold":[],"base":[],"trial":[]}
  check_sweep(input, 4)
}

///|
test "sweep ignores all candidates beyond the requested maximum" {
  let input =
    #|{"id":"q","slice":"s","gold":["x","y"],"base":["x","y","z"],"trial":["w","x","y","z"]}
  check_sweep(input, 1)
  check_sweep(input, 2)
  check_sweep(input, 4)
}
