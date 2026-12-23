///|
test "rank evidence separates cutoff losses from absent candidates in gold order" {
  let input =
    #|{"id":"a","slice":"x","gold":["b","a"],"base":["a","b"],"trial":["x","y","b"]}
  guard compare(input, 2, explain_drops=true) is Ok((Object(report), true)) else {
    fail("expected two losses")
  }
  let want : Json = [
    {
      "id": "a",
      "label": "b",
      "base_rank": 2,
      "trial_rank": 3,
      "reason": "below_k",
    },
    {
      "id": "a",
      "label": "a",
      "base_rank": 1,
      "trial_rank": null,
      "reason": "not_listed",
    },
  ]
  assert_true(report.get("drops") == Some(want))
}

///|
test "new recoveries and false positives do not appear in drops" {
  let input =
    #|{"id":"b","slice":"s","gold":["猫"],"base":[],"trial":["猫","dog"]}
  guard compare(input, 2, explain_drops=true) is Ok((Object(report), false)) else {
    fail("no drop expected")
  }
  assert_true(report.get("drops") is Some(Array([])))
}

///|
test "wider cutoff can resolve a drop, default format stays compatible" {
  let input =
    #|{"id":"c","slice":"s","gold":["a"],"base":["a"],"trial":["b","a"]}
  guard compare(input, 1) is Ok((Object(report), true)) else {
    fail("loss at k=1")
  }
  assert_true(report.get("drops") == None)
  assert_true(compare(input, 2, explain_drops=true) is Ok((_, false)))
}
