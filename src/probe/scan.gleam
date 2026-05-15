import gleam/list
import gleam/result
import gleam/string
import simplifile

/// Expand a path/glob to a list of `.gleam` files.
/// Supported forms:
///   - literal file path
///   - directory (recurses)
///   - "**/*.gleam" or "src/**/*.gleam" (recursive)
///   - "*.gleam" or "src/*.gleam" (single dir)
pub fn expand(pattern: String) -> Result(List(String), String) {
  case string.contains(pattern, "*") {
    True -> expand_glob(pattern)
    False -> expand_path(pattern)
  }
}

fn expand_path(path: String) -> Result(List(String), String) {
  case simplifile.is_directory(path) {
    Ok(True) -> walk_dir(path)
    _ ->
      case simplifile.is_file(path) {
        Ok(True) -> Ok([path])
        _ -> Error("No such file or directory: " <> path)
      }
  }
}

fn walk_dir(root: String) -> Result(List(String), String) {
  case simplifile.get_files(root) {
    Ok(files) ->
      Ok(list.filter(files, fn(f) { string.ends_with(f, ".gleam") }))
    Error(e) -> Error("Failed to walk " <> root <> ": " <> describe(e))
  }
}

fn expand_glob(pattern: String) -> Result(List(String), String) {
  let recursive = string.contains(pattern, "**")
  let #(base, suffix) = split_base(pattern)
  let base = case base {
    "" -> "."
    b -> b
  }
  case recursive {
    True -> {
      use files <- result.try(walk_dir(base))
      Ok(list.filter(files, fn(p) { matches_suffix(p, suffix) }))
    }
    False -> {
      use entries <- result.try(case simplifile.read_directory(base) {
        Ok(es) -> Ok(es)
        Error(e) -> Error("Failed to read " <> base <> ": " <> describe(e))
      })
      let files =
        entries
        |> list.map(fn(e) { join(base, e) })
        |> list.filter(fn(p) { matches_suffix(p, suffix) })
        |> list.filter(fn(p) {
          case simplifile.is_file(p) {
            Ok(True) -> True
            _ -> False
          }
        })
      Ok(files)
    }
  }
}

fn split_base(pattern: String) -> #(String, String) {
  let parts = string.split(pattern, "/")
  do_split_base(parts, [])
}

fn do_split_base(parts: List(String), acc: List(String)) -> #(String, String) {
  case parts {
    [] -> #(string.join(list_reverse(acc), "/"), "")
    [head, ..rest] ->
      case string.contains(head, "*") {
        True -> #(
          string.join(list_reverse(acc), "/"),
          string.join([head, ..rest], "/"),
        )
        False -> do_split_base(rest, [head, ..acc])
      }
  }
}

fn list_reverse(xs: List(a)) -> List(a) {
  list.reverse(xs)
}

fn matches_suffix(path: String, suffix: String) -> Bool {
  // Only support `*.ext` style for now after the base.
  // For `**/*.gleam` or `*.gleam`, just check extension at tail.
  case string.split(suffix, "*") {
    [_, ext] -> string.ends_with(path, ext)
    _ -> True
  }
}

fn join(a: String, b: String) -> String {
  case string.ends_with(a, "/") {
    True -> a <> b
    False -> a <> "/" <> b
  }
}

fn describe(e: simplifile.FileError) -> String {
  simplifile.describe_error(e)
}
