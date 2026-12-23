///|
let empty =
  #|{"id":"a","slice":"x","gold":[],"base":[],"trial":[]}

///|
test "negative examples: undefined ratios are null, exact match still counts" {
  let count = Counts::new()
  count.add(0, 0, 0)
  assert_true(
    count.metrics(1) ==
    {
      "tp": 0,
      "fp": 0,
      "fn": 0,
      "precision": null,
      "recall": null,
      "f1": null,
      "exact_match": 1,
    },
  )
}

///|
test "k cuts predictions only and losses cannot cancel recoveries" {
  let c : Case = {
    id: "a",
    slice: "x",
    gold: ["A", "B", "C"],
    base: ["A", "X", "B"],
    trial: ["Y", "B", "A"],
  }
  let all = Group::new()
  let group = Group::new()
  let ch = score(c, 2, all, group)
  assert_true(ch.lost == ["A"] && ch.recovered == ["B"])
  assert_true(ch.added_fp == ["Y"] && ch.removed_fp == ["X"])
  assert_true(all.base.fn_count == 2 && all.trial.fn_count == 2)
  assert_true(all.report() == group.report())
}

///|
test "trailing rank changes do not count as membership changes" {
  let input =
    #|{"id":"b","slice":"x","gold":["A"],"base":["A","X"],"trial":["A","Y"]}
  guard compare(input, 1) is Ok((report, drop)) else {
    fail("unexpected error")
  }
  assert_true(!drop && report.stringify().contains("\"changes\":[]"))
}

///|
test "detect a disappearing positive, even without false positives" {
  let input =
    #|{"id":"b","slice":"x","gold":["😄"],"base":["😄"],"trial":[]}
  assert_true(compare(input, 8) is Ok((_, true)))
}

///|
test "line numbers include blank lines and CRLF" {
  assert_true(
    compare(empty + "\r\n\r\n" + empty, 1) is Err("line 3: duplicate id"),
  )
  assert_true(compare(empty + "\r\n", 1) is Ok((_, false)))
}

///|
test "invalid rows are rejected instead of partially scored" {
  let bad = [
    "{}", "{bad", "{\"id\":\"a\",\"slice\":\"s\",\"gold\":[],\"base\":[]}", "{\"id\":\"a\",\"slice\":\"s\",\"gold\":[\"x\",\"x\"],\"base\":[],\"trial\":[]}",
    "{\"id\":\"a\",\"slice\":\"s\",\"gold\":[],\"base\":[\" \"],\"trial\":[]}", "{\"id\":\"a\",\"slice\":\"s\",\"gold\":[],\"base\":[],\"trial\":[],\"other\":1}",
    "{\"id\":\"a\",\"id\":\"b\",\"slice\":\"s\",\"gold\":[],\"base\":[],\"trial\":[]}",
  ]
  for input in bad {
    assert_true(compare(input, 1) is Err(_))
  }
}

///|
test "empty file and nonpositive k" {
  assert_true(compare(" \n\t", 1) is Err(_))
  assert_true(compare(empty, 0) is Err(_))
  assert_true(compare(empty, -1) is Err(_))
}
