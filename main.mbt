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
  let usage = "usage: tagdiff K [--fail-on-drop] < cases.jsonl"
  if argv == ["--help"] {
    println(usage)
    return
  }
  if argv.length() < 1 ||
    argv.length() > 2 ||
    (argv.length() == 2 && argv[1] != "--fail-on-drop") {
    fail(usage)
    return
  }
  let k : Int32 = @string.parse_int(argv[0], radix=10) catch {
    _ => {
      fail("expected a positive integer K")
      return
    }
  }
  match compare(stdin(), k) {
    Err(message) => fail(message)
    Ok((report, dropped)) => {
      println(report.stringify(indent=2))
      if dropped && argv.length() == 2 {
        set_exit(3)
      }
    }
  }
}
