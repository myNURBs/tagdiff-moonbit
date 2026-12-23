///|
test "an empty example has no label rows" {
  let row : Case = { id: "n", slice: "s", gold: [], base: [], trial: [], }
  assert_true(label_report([row], 1) == [])
}

///|
test "equal totals can hide both a lost hit and a recovered hit" {
  let rows : Array[Case] = [
    { id: "a", slice: "x", gold: ["退款"], base: ["退款"], trial: [], },
    { id: "b", slice: "y", gold: ["退款"], base: [], trial: ["退款"], },
    { id: "c", slice: "y", gold: [], base: ["退款"], trial: ["退款"], },
    { id: "d", slice: "z", gold: [], base: ["退款"], trial: [], },
    { id: "e", slice: "z", gold: [], base: [], trial: ["退款"], },
  ]
  let same : Json = {
    "tp": 1,
    "fp": 2,
    "fn": 1,
    "precision": ratio(1, 3),
    "recall": 0.5,
    "f1": 0.4,
  }
  let expected : Json = [
    {
      "label": "退款",
      "support": 2,
      "base": same,
      "trial": same,
      "lost": 1,
      "recovered": 1,
      "added_fp": 1,
      "removed_fp": 1,
    },
  ]
  assert_true(label_report(rows, 1) == expected)
}

///|
test "first visible occurrence wins across fields and rows" {
  let rows : Array[Case] = [
    {
      id: "a",
      slice: "x",
      gold: ["z", "a"],
      base: ["x", "z", "hidden"],
      trial: ["x", "y", "tail"],
    },
    { id: "b", slice: "x", gold: ["y", "b"], base: ["a"], trial: ["b"], },
  ]
  guard label_report(rows, 2) is Array(labels) else { fail("expected labels") }
  let names : Array[Json] = []
  for label in labels {
    guard label is Object(fields) else { fail("expected fields") }
    names.push(fields["label"])
  }
  assert_true(names == ["z", "a", "x", "y", "b"])
  guard labels[3] is Object(y) else { fail("expected y") }
  assert_true(y["support"] == 1 && y["added_fp"] == 1)
  assert_true(
    y["trial"] ==
    { "tp": 0, "fp": 1, "fn": 1, "precision": 0, "recall": 0, "f1": 0 },
  )
}

///|
test "prediction-only and gold-only labels distinguish null from zero" {
  let row : Case = { id: "a", slice: "x", gold: ["A"], base: [], trial: ["B"], }
  guard label_report([row], 1) is Array([Object(a), Object(b)]) else {
    fail("expected both labels")
  }
  assert_true(
    a["trial"] ==
    { "tp": 0, "fp": 0, "fn": 1, "precision": null, "recall": 0, "f1": 0 },
  )
  assert_true(b["support"] == 0 && b["added_fp"] == 1)
  assert_true(
    b["base"] ==
    { "tp": 0, "fp": 0, "fn": 0, "precision": null, "recall": null, "f1": null },
  )
  assert_true(
    b["trial"] ==
    { "tp": 0, "fp": 1, "fn": 0, "precision": 0, "recall": null, "f1": 0 },
  )
}

///|
test "wider cutoff can resolve a label loss without changing support" {
  let row : Case = {
    id: "s01",
    slice: "购物",
    gold: ["退款", "物流"],
    base: ["退款", "物流"],
    trial: ["退款", "查件", "物流"],
  }
  guard label_report([row], 2) is Array([Object(ok), Object(lost), Object(fp)]) else {
    fail("missing labels at K=2")
  }
  assert_true(ok["lost"] == 0 && lost["support"] == 1 && lost["lost"] == 1)
  assert_true(fp["added_fp"] == 1)
  guard label_report([row], 3) is Array([_, Object(hit), _]) else {
    fail("missing labels at K=3")
  }
  assert_true(hit["support"] == 1 && hit["lost"] == 0)
  assert_true(
    hit["trial"] ==
    { "tp": 1, "fp": 0, "fn": 0, "precision": 1, "recall": 1, "f1": 1 },
  )
}
