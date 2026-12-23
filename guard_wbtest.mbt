///|
test "an unprotected drop remains visible but does not block the protected gate" {
  let input =
    #|{"id":"a","slice":"x","gold":["A","B"],"base":["A","B"],"trial":["B"]}
  guard compare(input, 2, protect=["B"]) is Ok((Object(report), false)) else {
    fail("expected protected pass")
  }
  assert_true(report.get("protected_lost") == Some(@json.to_json(0)))
  assert_true(compare(input, 2, protect=["A", "B"]) is Ok((_, true)))
  assert_true(compare(input, 2) is Ok((_, true)))
}

///|
test "reject an unknown protected label, a duplicate or a bad name" {
  let input =
    #|{"id":"a","slice":"x","gold":["x"],"base":["x"],"trial":["typo"]}
  assert_true(compare(input, 1, protect=["typo"]) is Err(_))
  assert_true(compare(input, 1, protect=["x", "x"]) is Err(_))
  assert_true(compare(input, 1, protect=[" x"]) is Err(_))
}
