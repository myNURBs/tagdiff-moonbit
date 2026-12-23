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
fn cli_error(message : String) -> Unit {
  warn(message)
  set_exit(2)
}

///|
/// Read the comparison file as bytes and reject malformed UTF-8.
/// Keep file paths private on errors.
extern "js" fn trial_text(path : String) -> String =
  #| path => {
  #|   try {
  #|     const raw = process.getBuiltinModule("node:fs").readFileSync(path);
  #|     return new TextDecoder("utf-8", {fatal:true}).decode(raw)
  #|   } catch {
  #|     console.error("cannot read the comparison file as UTF-8");
  #|     process.exit(2)
  #|   }
  #| }

///|
fn main {
  let argv = args()
  let usage = "usage: tagdiff K [--fail-on-drop] [--explain-drops] [--protect LABEL]... [--aggregate] [--by-label] [--join PATH] [--markdown] [--sweep] < cases.jsonl"
  if argv == ["--help"] {
    println(usage)
    return
  }
  if argv.length() < 1 {
    cli_error(usage)
    return
  }
  let mut by_label = false
  let mut trial_file : String? = None
  let mut markdown = false
  let mut sweep = false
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
      "--join" if trial_file is None && i + 1 < argv.length() => {
        i += 1
        trial_file = Some(argv[i])
      }
      "--markdown" if !markdown => markdown = true
      "--sweep" if !sweep => sweep = true
      "--aggregate" if !aggregate => aggregate = true
      "--fail-on-drop" if !strict => strict = true
      "--explain-drops" if !explain => explain = true
      _ => {
        cli_error(usage)
        return
      }
    }
    i += 1
  }
  let k : Int32 = @string.parse_int(argv[0], radix=10) catch {
    _ => {
      cli_error("expected a positive integer K")
      return
    }
  }
  if strict && !watched.is_empty() {
    cli_error(
      "--protect and --fail-on-drop select different gates, use only one",
    )
    return
  }
  if markdown && (aggregate || explain || by_label || sweep) {
    cli_error(
      "--markdown is a standalone output format, remove JSON display options",
    )
    return
  }
  let input = match trial_file {
    None => stdin()
    Some(path) => {
      let trial = trial_text(path)
      match align_inputs(stdin(), trial) {
        Ok(data) => data
        Err(message) => {
          cli_error(message)
          return
        }
      }
    }
  }
  match
    compare(
      input,
      k,
      explain_drops=explain,
      protect=watched,
      aggregate~,
      by_label~,
      sweep~,
    ) {
    Err(message) => cli_error(message)
    Ok((report, dropped)) => {
      if markdown {
        println(render_markdown(report))
      } else {
        println(report.stringify(indent=2))
      }
      if dropped && (strict || !watched.is_empty()) {
        set_exit(3)
      }
    }
  }
}
