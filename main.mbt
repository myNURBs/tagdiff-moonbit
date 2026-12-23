///|
extern "js" fn args() -> FixedArray[String] =
  #| () => process.argv.slice(2)

///|
extern "js" fn stdin() -> String =
  #| () => {
  #|   try {
  #|     const raw = process.getBuiltinModule("node:fs").readFileSync(0);
  #|     return new TextDecoder("utf-8", {fatal:true}).decode(raw)
  #|   } catch {
  #|     console.error("cannot read UTF-8 data from stdin");
  #|     process.exit(2)
  #|   }
  #| }

///|
extern "js" fn set_exit(code : Int32) -> Unit =
  #| code => { process.exitCode = code }

///|
extern "js" fn warn(message : String) -> Unit =
  #| message => console.error(message)

///|
fn fail(message : String) -> Unit {
  warn(message)
  set_exit(2)
}

///|
fn main {
  let argv = args()
  let usage = "usage: tagdiff K [--fail-on-drop] [--explain-drops] [--protect LABEL]... [--aggregate] [--by-label] < cases.jsonl"
  if argv == ["--help"] {
    println(usage)
    return
  }
  if argv.length() < 1 {
    fail(usage)
    return
  }
  let mut by_label = false
  let mut aggregate = false
  let mut strict = false
  let mut explain = false
  let watched : Array[String] = []
  let mut i = 1
  while i < argv.length() {
    match argv[i] {
      "--protect" if i + 1 < argv.length() => {
        i += 1
        watched.push(argv[i])
      }
      "--by-label" if !by_label => by_label = true
      "--aggregate" if !aggregate => aggregate = true
      "--fail-on-drop" if !strict => strict = true
      "--explain-drops" if !explain => explain = true
      _ => {
        fail(usage)
        return
      }
    }
    i += 1
  }
  let k : Int32 = @string.parse_int(argv[0], radix=10) catch {
    _ => {
      fail("expected a positive integer K")
      return
    }
  }
  if strict && !watched.is_empty() {
    fail("--protect and --fail-on-drop select different gates, use only one")
    return
  }
  match
    compare(
      stdin(),
      k,
      explain_drops=explain,
      protect=watched,
      aggregate~,
      by_label~,
    ) {
    Err(message) => fail(message)
    Ok((report, dropped)) => {
      println(report.stringify(indent=2))
      if dropped && (strict || !watched.is_empty()) {
        set_exit(3)
      }
    }
  }
}
