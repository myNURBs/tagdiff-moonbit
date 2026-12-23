///|
test "aggregate returns only numerical statistics and keeps the release gate" {
  let input =
    #|{"id":"personal-id","slice":"small-slice","gold":["sensitive"],"base":["sensitive"],"trial":["other"]}
  guard compare(input, 1, aggregate=true, protect=["sensitive"])
    is Ok((Object(obj), true)) else {
    fail("expected blocked aggregate report")
  }
  assert_true(obj.length() == 3)
  assert_true(obj.contains("k") && obj.contains("overall"))
  assert_true(obj.get("protected_lost") == Some(@json.to_json(1)))
  let text = @json.to_json(obj).stringify()
  for word in ["personal-id", "small-slice", "sensitive", "other"] {
    assert_false(text.contains(word))
  }
}

///|
test "aggregate rejects paired detail explicitly" {
  assert_true(compare(empty, 1, aggregate=true, explain_drops=true) is Err(_))
}

///|
test "aggregate still checks the entire input" {
  assert_true(
    compare(empty + "\n" + empty, 1, aggregate=true)
    is Err("line 2: duplicate id"),
  )
}
