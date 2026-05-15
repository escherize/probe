import gleam/string

/// Cumulative byte offsets of the start of each line.
/// Line 1 starts at byte 0.
pub type LineIndex {
  LineIndex(starts: List(Int), total_bytes: Int)
}

pub fn build(source: String) -> LineIndex {
  let bytes = string.byte_size(source)
  let starts = collect_starts(source, 0, [0])
  LineIndex(starts: starts, total_bytes: bytes)
}

fn collect_starts(source: String, idx: Int, acc: List(Int)) -> List(Int) {
  case string.pop_grapheme(source) {
    Error(_) -> list_reverse(acc)
    Ok(#(g, rest)) -> {
      let size = string.byte_size(g)
      let next = idx + size
      case g {
        "\n" -> collect_starts(rest, next, [next, ..acc])
        _ -> collect_starts(rest, next, acc)
      }
    }
  }
}

fn list_reverse(xs: List(a)) -> List(a) {
  do_reverse(xs, [])
}

fn do_reverse(xs: List(a), acc: List(a)) -> List(a) {
  case xs {
    [] -> acc
    [h, ..t] -> do_reverse(t, [h, ..acc])
  }
}

/// Byte offset -> 1-based line number.
pub fn line_at(idx: LineIndex, byte: Int) -> Int {
  let LineIndex(starts, _) = idx
  find_line(starts, byte, 1, 1)
}

fn find_line(starts: List(Int), byte: Int, line: Int, last: Int) -> Int {
  case starts {
    [] -> last
    [s, ..rest] ->
      case s > byte {
        True -> last
        False -> find_line(rest, byte, line + 1, line)
      }
  }
}
