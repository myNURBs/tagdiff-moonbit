///|
/// Count lost hits on an explicit protected subset. A typo or an untested
/// label must never turn a release check into an automatic pass.
priv struct Watch {
  expected : @set.Set[String]
  seen : @set.Set[String]
  mut lost : Int32
}

///|
fn Watch::new(labels : Array[String]) -> Result[Watch, String] {
  check_labels(labels, "protect") catch {
    BadData(msg) => return Err(msg)
  }
  Ok({ expected: @set.from_array(labels), seen: @set.from_array([]), lost: 0, })
}

///|
fn Watch::observe(self : Watch, row : Case, ch : Change) -> Unit {
  if self.expected.is_empty() {
    return
  }
  for label in row.gold {
    if self.expected.contains(label) {
      self.seen.insert(label)
    }
  }
  for label in ch.lost {
    if self.expected.contains(label) {
      self.lost += 1
    }
  }
}
