///|
fn md_test_run(input : String) -> String {
  match compare(input, 2, explain_drops=true) {
    Ok((report, _)) => render_markdown(report)
    Err(_) => abort("invalid Markdown fixture")
  }
}

///|
test "markdown detects lost positives behind higher overall recall" {
  let rows =
    #|{"id":"internal-id-1001","slice":"购物","gold":["secret-a"],"base":["secret-a"],"trial":["secret-b"]}
    #|{"id":"internal-id-1002","slice":"账号","gold":["secret-c","secret-d"],"base":[],"trial":["secret-c","secret-d"]}
  let out = md_test_run(rows)
  assert_true(
    out.contains(
      "整体命中净增 1 次，仍有 1 个分组出现新增漏召",
    ),
  )
  assert_true(
    out.contains(
      "| **总体** | 2 | 100.0% → 66.7% | 33.3% → 66.7% | 0 → 1 | 1 | 2 |",
    ),
  )
  assert_true(
    out.contains(
      "| 1 · 购物 | 1 | 100.0% → 0.0% | 100.0% → 0.0% | 0 → 1 | 1 | 0 |",
    ),
  )
  assert_true(!out.contains("internal-id") && !out.contains("secret-"))
  assert_true(!out.contains("drops") && !out.contains("changes"))
}

///|
test "markdown distinguishes missing rates from zero and warns on added false positives" {
  let row =
    #|{"id":"s","slice":"空真值","gold":[],"base":[],"trial":["x"]}
  let out = md_test_run(row)
  assert_true(
    out.contains(
      "| **总体** | 1 | — → 0.0% | — → — | 0 → 1 | 0 | 0 |",
    ),
  )
  assert_true(out.contains("请检查新增误召"))
}

///|
test "markdown has no active links, mentions, raw HTML or injected table rows" {
  let row =
    #|{"id":"s","slice":"a|<b>@team[link](i)","gold":[],"base":[],"trial":[]}
  let out = md_test_run(row)
  assert_true(
    out.contains("a&#124;&#60;b&#62;＠team&#91;link&#93;&#40;i&#41;"),
  )
  assert_true(
    !out.contains("<b>") && !out.contains("@team") && !out.contains("[link]"),
  )
  assert_true(!out.contains("\r") && !out.contains("\u{202e}"))
  assert_true(md_slice_name("\n\r\u{202e}") == "���")
  assert_true(out.contains("集合相同"))
}

///|
test "markdown truncates Unicode on scalar boundaries" {
  assert_true(
    md_slice_name("12345678901234567890123🧊X") ==
    "12345678901234567890123🧊…",
  )
  assert_true(
    md_slice_name("123456789012345678901234") == "123456789012345678901234",
  )
  assert_true(
    md_slice_name("![]()\\`*~&") ==
    "&#33;&#91;&#93;&#40;&#41;&#92;&#96;&#42;&#126;&#38;",
  )
}

///|
test "markdown prioritizes losses over additions; hidden groups are counted" {
  let lines : Array[String] = []
  for i in 1..<14 {
    lines.push(
      "{\"id\":\"i\{i}\",\"slice\":\"G\{i}\",\"gold\":[],\"base\":[],\"trial\":[\"x\"]}",
    )
  }
  lines.push(
    "{\"id\":\"last\",\"slice\":\"G14\",\"gold\":[\"x\"],\"base\":[\"x\"],\"trial\":[]}",
  )
  let out = md_test_run(lines.join("\n"))
  assert_true(out.contains("| 14 · G14 |"))
  assert_true(out.contains("| 11 · G11 |"))
  assert_true(!out.contains("| 12 · G12 |") && !out.contains("| 13 · G13 |"))
  assert_true(
    out.contains(
      "另有 2 个分组未展示，合计新增漏召 0 次、新增误召 2 次",
    ),
  )
  assert_true(out.contains("| **总体** | 14 |"))
}

///|
test "markdown refuses malformed reports without echoing any source data" {
  assert_true(
    render_markdown({ "k": "redacted" }) ==
    "无法生成摘要，请检查报告格式。",
  )
}
