import argv
import glance
import gleam/io
import gleam/list
import glint
import probe/decl
import probe/exit
import probe/line_index
import probe/render.{type FileResult, FileResult}
import probe/scan
import simplifile

pub const version = "0.1.0"

pub fn main() -> Nil {
  let raw_args = argv.load().arguments
  case raw_args {
    ["--version"] | ["-V"] -> {
      io.println(version)
      Nil
    }
    _ -> {
      let args = list.map(raw_args, rewrite_short_help)
      glint.new()
      |> glint.with_name("gleam-probe")
      |> glint.pretty_help(glint.default_pretty_help())
      |> glint.global_help(
        "gleam-probe — inspect Gleam source files.\n\nReturns line ranges, types, and signatures for top-level declarations.",
      )
      |> glint.add(at: [], do: root_command())
      |> glint.add(at: ["ls"], do: ls_command())
      |> glint.run(args)
    }
  }
}

fn rewrite_short_help(arg: String) -> String {
  case arg {
    "-h" -> "--help"
    other -> other
  }
}

fn root_command() -> glint.Command(Nil) {
  use <- glint.command_help(
    "Run `gleam-probe ls <file-or-glob>` to list declarations.",
  )
  use _named, _args, _flags <- glint.command()
  io.println("gleam-probe — inspect Gleam source files.")
  io.println("")
  io.println("Usage:")
  io.println("  gleam-probe ls <file-or-glob> [--json]")
  io.println("")
  io.println("Run `gleam-probe --help` for more.")
}

fn ls_command() -> glint.Command(Nil) {
  use <- glint.command_help(
    "List top-level declarations (fn/type/const/import) with line ranges and signatures.",
  )
  use json_flag <- glint.flag(
    glint.bool_flag("json")
    |> glint.flag_default(False)
    |> glint.flag_help("Emit JSON instead of a table"),
  )
  use doc_flag <- glint.flag(
    glint.bool_flag("doc")
    |> glint.flag_default(False)
    |> glint.flag_help("Include leading /// doc comments in table output"),
  )
  use _named, args, flags <- glint.command()
  let as_json = case json_flag(flags) {
    Ok(v) -> v
    Error(_) -> False
  }
  let show_doc = case doc_flag(flags) {
    Ok(v) -> v
    Error(_) -> False
  }
  case args {
    [] -> {
      io.println_error("usage: gleam-probe ls <file-or-glob> [--json] [--doc]")
      Nil
    }
    paths -> run_ls(paths, as_json, show_doc)
  }
}

fn run_ls(patterns: List(String), as_json: Bool, show_doc: Bool) -> Nil {
  let #(files, scan_errors) =
    list.fold(patterns, #([], 0), fn(acc, p) {
      let #(fs, errs) = acc
      case scan.expand(p) {
        Ok(more) -> #(list.append(fs, more), errs)
        Error(msg) -> {
          io.println_error(msg)
          #(fs, errs + 1)
        }
      }
    })
  let processed = list.map(files, process_file)
  let results =
    list.filter_map(processed, fn(r) {
      case r {
        Ok(fr) -> Ok(fr)
        Error(_) -> Error(Nil)
      }
    })
  let parse_errors =
    list.fold(processed, 0, fn(n, r) {
      case r {
        Ok(_) -> n
        Error(_) -> n + 1
      }
    })
  let out = case as_json {
    True -> render.json(results)
    False -> render.table(results, show_doc)
  }
  io.println(out)
  case scan_errors + parse_errors > 0 {
    True -> exit.set_exit_code(1)
    False -> Nil
  }
}

fn process_file(path: String) -> Result(FileResult, Nil) {
  case simplifile.read(path) {
    Error(_) -> {
      io.println_error("Cannot read: " <> path)
      Error(Nil)
    }
    Ok(source) -> {
      case glance.module(source) {
        Error(_) -> {
          io.println_error("Parse error: " <> path)
          Error(Nil)
        }
        Ok(mod) -> {
          let idx = line_index.build(source)
          let decls = decl.from_module(mod, idx, source)
          Ok(FileResult(path: path, decls: decls))
        }
      }
    }
  }
}
