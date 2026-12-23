///|
let join_base =
  #|{"id":"s2","slice":"购物","gold":["退款","物流"],"base":["退款","物流"]}
  #|{"id":"s1","slice":"售后","gold":["换货"],"base":[]}

///|
let join_trial =
  #|{"id":"s1","trial":["换货"]}
  #|{"id":"s2","trial":["退款","查件","物流"]}

///|
test "join aligns on id, keeps baseline and ranking order and feeds compare" {
  let merged =
    #|{"id":"s2","slice":"购物","gold":["退款","物流"],"base":["退款","物流"],"trial":["退款","查件","物流"]}
    #|{"id":"s1","slice":"售后","gold":["换货"],"base":[],"trial":["换货"]}
  guard align_inputs(join_base, join_trial) is Ok(result) else {
    fail("expected two aligned rows")
  }
  assert_eq(result, merged + "\n")
  assert_true(
    compare(result, 2, explain_drops=true) ==
    compare(merged, 2, explain_drops=true),
  )
  assert_true(compare(result, 2) is Ok((_, true)))
  assert_true(compare(result, 3) is Ok((_, false)))
}

///|
let private_base =
  #|{"id":"private-A","slice":"private-group","gold":[],"base":[]}

///|
let private_trial =
  #|{"id":"private-A","trial":[]}

///|
test "join accepts blank lines, CRLF and empty lists and ignores field order" {
  let unordered =
    #|{"base":[],"slice":"private-group","gold":[],"id":"private-A"}
  let result = align_inputs(
    "\n\r\n" + unordered + "\r\n",
    "  \t\n" + private_trial + "\r\n",
  )
  let expected =
    #|{"id":"private-A","slice":"private-group","gold":[],"base":[],"trial":[]}
  assert_true(result == Ok(expected + "\n"))
}

///|
test "join matches decoded IDs, serializes escaped Unicode, quote and slash" {
  let left =
    #|{"id":"a\\b","slice":"A\u03c0B","gold":["😊"],"base":["a\"b"]}
  let right =
    #|{"trial":["a\"b","😊"],"id":"\u0061\\b"}
  guard align_inputs(left, right) is Ok(row) else {
    fail("expected escaped values to round trip")
  }
  guard compare(row, 2) is Ok((report, false)) else {
    fail("expected valid JSONL")
  }
  assert_true(row.split("\n").count() == 2)
  assert_true(report.stringify().contains("\"recovered\":1"))
}

///|
test "join reports the later and first physical lines of duplicate IDs" {
  let base_dup =
    #|{"id":"private-\u0041","slice":"other","gold":["private-tag"],"base":[]}
  assert_true(
    align_inputs(private_base + "\r\n \r\n" + base_dup, private_trial)
    is Err("base line 3: duplicate id (first seen on line 1)"),
  )
  assert_true(
    align_inputs(private_base, "\n" + private_trial + "\n\n" + private_trial)
    is Err("trial line 4: duplicate id (first seen on line 2)"),
  )
}

///|
test "join rejects missing IDs on either side and fails even when counts agree" {
  let other =
    #|{"id":"private-B","trial":["private-label"]}
  assert_true(
    align_inputs("\n" + private_base, other)
    is Err("base line 2: id missing from trial"),
  )
  assert_true(
    align_inputs(private_base, private_trial + "\n\n" + other)
    is Err("trial line 3: id missing from base"),
  )
  assert_true(
    align_inputs(private_base, "\n\t")
    is Err("base line 1: id missing from trial"),
  )
  assert_true(
    align_inputs(" \n", "\n" + private_trial)
    is Err("trial line 2: id missing from base"),
  )
  assert_true(align_inputs("\r\n", "") is Err("base and trial: no input rows"))
}

///|
test "join validates the full baseline schema and never echoes private fields" {
  let cases = [
    "{}",
    "null",
    "[" + private_base + "]",
    "{\"id\":12,\"slice\":\"s\",\"gold\":[],\"base\":[]}",
    "{\"id\":\"private-A\",\"slice\":\" \",\"gold\":[],\"base\":[]}",
    "{\"id\":\"private-A\",\"slice\":\"s\",\"gold\":[],\"base\":[],\"trial\":[]}",
    "{\"id\":\"private-A\",\"slice\":\"s\",\"gold\":[],\"private-col\":[]}",
    "{\"id\":\"private-A\",\"slice\":\"s\",\"gold\":[],\"base\":[],\"base\":[]}",
    "{\"id\":\"private-A\",\"slice\":\"s\",\"gold\":[\"private-tag\",\"private-tag\"],\"base\":[]}",
    "{\"id\":\"private-A\",\"slice\":\"s\",\"gold\":[null],\"base\":[]}",
    "{\"id\":\"private-A\",\"slice\":\"s\",\"gold\":[],\"base\":[\"ok\",\" private-tag\"]}",
    "{\"id\":\"private-A\",\"slice\":\"s\",\"gold\":[],\"base\":[\"private-tag\",\"private-tag\"]}",
  ]
  for bad in cases {
    guard align_inputs(join_base + "\n \n" + bad, join_trial) is Err(msg) else {
      fail("bad baseline accepted")
    }
    assert_true(msg.has_prefix("base line 4: ") && !msg.contains("private"))
  }
}

///|
test "join validates the full trial schema before emitting any result" {
  let cases = [
    "private-bad-json", "{\"id\":\"private-A\",\"trial\":null}", "{\"id\":\"private-A\",\"trial\":\"private-tag\"}",
    "{\"id\":\"private-A\",\"trial\":[0]}", "{\"id\":\"private-A\",\"trial\":[],\"private-extra\":0}",
    "{\"id\":\"private-A\",\"trial\":[],\"tr\\u0069al\":[]}", "{\"id\":\"private-A\",\"trial\":[],\"id\":\"private-A\"}",
    "{\"id\":\"private-A\",\"base\":[]}", "{\"id\":\"private-A\"}", "{\"id\":\"\",\"trial\":[]}",
    "{\"id\":\"private-A \",\"trial\":[]}", "{\"id\":\"private-A\",\"trial\":[\"\"]}",
    "{\"id\":\"private-A\",\"trial\":[\"private-tag\\t\"]}", "{\"id\":\"private-A\",\"trial\":[\"ok\",\"x\",\"private-tag\",\"private-tag\"]}",
  ]
  for bad in cases {
    guard align_inputs(join_base, join_trial + "\r\n" + bad) is Err(msg) else {
      fail("bad trial accepted")
    }
    assert_true(msg.has_prefix("trial line 3: ") && !msg.contains("private"))
  }
}

///|
test "join applies unsafe-character checks to labels before alignment" {
  let bad =
    #|{"id":"private-A","trial":["a\nb"]}
  assert_true(
    align_inputs(private_base, bad)
    is Err("trial line 1: trial: unsafe or invisible characters"),
  )
}
