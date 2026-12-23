///|
/// Decode only the aggregate fields. Sample IDs, label names, explanations
/// and other optional sections must never flow into the Markdown formatter.
#derive(FromJson)
priv struct MdMetrics {
  tp : Int32
  fp : Int32
  precision : Json
  recall : Json
}

///|
#derive(FromJson)
priv struct MdSummary {
  rows : Int32
  base : MdMetrics
  trial : MdMetrics
  lost : Int32
  recovered : Int32
  added_fp : Int32
  removed_fp : Int32
}

///|
#derive(FromJson)
priv struct MdSlice {
  slice : String
  result : MdSummary
}

///|
#derive(FromJson)
priv struct MdReport {
  k : Int32
  overall : MdSummary
  slices : Array[MdSlice]
}

///|
/// Iterate Unicode scalars, never UTF-16 offsets. Encode punctuation so
/// Markdown parsers see neither raw table separators nor inline markup.
fn md_slice_name(name : String) -> String {
  let out = StringBuilder()
  let mut count = 0
  for c in name {
    if count == 24 {
      out.write_string("…")
      break
    }
    count += 1
    let n = c.to_int()
    if !c.is_printable() ||
      (c.is_whitespace() && c != ' ') ||
      (n >= 0x202A && n <= 0x202E) ||
      (n >= 0x2066 && n <= 0x2069) {
      out.write_string("�")
    } else if c == '@' {
      out.write_string("＠")
    } else if c.is_ascii_punctuation() {
      out.write_string("&#\{n};")
    } else {
      out.write_char(c)
    }
  }
  out.to_string()
}

///|
fn md_percent(rate : Json) -> String {
  match rate {
    Number(n, ..) => {
      let tenths = (n * 1000.0 + 0.5).to_int()
      "\{tenths / 10}.\{tenths % 10}%"
    }
    _ => "—"
  }
}

///|
fn md_row(name : String, group : MdSummary) -> String {
  let old = group.base
  let new = group.trial
  let p = "\{md_percent(old.precision)} → \{md_percent(new.precision)}"
  let r = "\{md_percent(old.recall)} → \{md_percent(new.recall)}"
  let fp = "\{old.fp} → \{new.fp}"
  "| \{name} | \{group.rows} | \{p} | \{r} | \{fp} | \{group.lost} | \{group.recovered} |"
}

///|
fn md_advice(g : MdSummary, affected : Int32) -> String {
  let delta = g.trial.tp - g.base.tp
  if g.lost > 0 {
    let net = if delta > 0 {
      "整体命中净增 \{delta} 次，仍有"
    } else if delta == 0 {
      "整体命中数持平，但有"
    } else {
      "整体命中净减 \{-delta} 次，涉及"
    }
    "\{net} \{affected} 个分组出现新增漏召。优先核查表中新增漏召最多的分组。"
  } else if g.added_fp > 0 {
    "未发现新增漏召。请检查新增误召是否影响下游处理。"
  } else if g.recovered > 0 || g.removed_fp > 0 {
    "找回 \{g.recovered} 次命中，消除 \{g.removed_fp} 次误召。未发现新增漏召或误召。"
  } else {
    "两版在每个样本上的前 K 项集合相同。集合内部的顺序变化不影响本表。"
  }
}

///|
/// Group ties keep their original first-seen order. The numeric prefix is a
/// group ordinal, so names with the same truncated prefix remain distinct.
fn render_markdown(report : Json) -> String {
  let data : MdReport = @json.from_json(report) catch {
    _ => return "无法生成摘要，请检查报告格式。"
  }
  let g = data.overall
  let sections = data.slices
  let order : Array[Int32] = []
  let mut affected = 0
  for i, section in sections {
    order.push(i)
    if section.result.lost > 0 {
      affected += 1
    }
  }
  order.sort_by((i, j) => {
    let a = sections[i].result
    let b = sections[j].result
    if a.lost != b.lost {
      b.lost.compare(a.lost)
    } else if a.added_fp != b.added_fp {
      b.added_fp.compare(a.added_fp)
    } else {
      i.compare(j)
    }
  })
  let lines = [
    "## TagDiff · Top \{data.k} 对比",
    "",
    md_advice(g, affected),
    "",
    "共 \{g.rows} 条样本，\{sections.length()} 个分组。新增误召 \{g.added_fp} 次，消除误召 \{g.removed_fp} 次。",
    "",
    "| 分组 | 样本 | 精确率 | 召回率 | 误召 | 新增漏召 | 找回 |",
    "| --- | ---: | ---: | ---: | ---: | ---: | ---: |",
    md_row("**总体**", g),
  ]
  let mut visible_lost = 0
  let mut visible_fp = 0
  for idx in order.iter().take(12) {
    let part = sections[idx]
    lines.push(
      md_row("\{idx + 1} · \{md_slice_name(part.slice)}", part.result),
    )
    visible_lost += part.result.lost
    visible_fp += part.result.added_fp
  }
  lines.push("")
  if sections.length() > 12 {
    let hidden = sections.length() - 12
    lines.push(
      "另有 \{hidden} 个分组未展示，合计新增漏召 \{g.lost - visible_lost} 次、新增误召 \{g.added_fp - visible_fp} 次，均已计入总体。",
    )
    lines.push("")
  }
  lines.push(
    "箭头从旧版指向新版。精确率与召回率按微平均计算，分母为零时显示“—”。误召、漏召与找回按样本和标签的配对次数统计。",
  )
  lines.join("\n")
}
