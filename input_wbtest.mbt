///|
test "reject invisible or misleading label values with a safe diagnostic" {
  for
    label in [
      "\\u0000", "a\\r\\nb", "a\\u202eb", "\\u200b", "\\u00a0a", "a\\u3000",
    ] {
    let line = "{\"id\":\"1\",\"slice\":\"s\",\"gold\":[],\"base\":[],\"trial\":[\"" +
      label +
      "\"]}"
    assert_true(
      compare(line, 1) is Err("line 1: trial: unsafe or invisible characters"),
    )
  }
}

///|
test "accept joined emoji, combining marks, scripts and internal spaces" {
  let input =
    #|{"id":"甲","slice":"x","gold":["👩‍💻","你好 世界","الحساب","café"],"base":["👩‍💻"],"trial":[]}
  assert_true(compare(input, 1) is Ok((_, true)))
}

///|
test "report the field and source line without echoing its contents" {
  let input =
    #|{"id":"private\u001b[0m","slice":"x","gold":[],"base":[],"trial":[]}
  assert_true(
    compare("\n" + input, 1)
    is Err("line 2: id: unsafe or invisible characters"),
  )
}
