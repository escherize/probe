import gleam/int
import gleam/list
import gleam/string
import probe/decl.{type Decl, ImportKind}

pub type FileResult {
  FileResult(path: String, decls: List(Decl))
}

pub fn table(results: List(FileResult), show_doc: Bool) -> String {
  results
  |> list.map(fn(r) { file_block(r, show_doc) })
  |> string.join("\n\n")
}

fn file_block(r: FileResult, show_doc: Bool) -> String {
  let FileResult(path, decls) = r
  let count = int.to_string(list.length(decls))
  let header = path <> " (" <> count <> " decls)"
  let #(imports, others) =
    list.partition(decls, fn(d) { d.kind == ImportKind })
  let import_line = case imports {
    [] -> ""
    _ ->
      "imports: "
      <> string.join(list.map(imports, fn(d) { d.name }), ", ")
  }
  let rows = list.map(others, fn(d) { row(d, show_doc) })
  let body_parts =
    [import_line, ..rows]
    |> list.filter(fn(s) { s != "" })
  let body = case body_parts {
    [] -> "(no top-level declarations)"
    _ -> string.join(body_parts, "\n")
  }
  header <> "\n" <> body
}

fn row(d: Decl, show_doc: Bool) -> String {
  let line_tag = case d.line_start == d.line_end {
    True -> "L" <> int.to_string(d.line_start)
    False ->
      "L"
      <> int.to_string(d.line_start)
      <> "-"
      <> int.to_string(d.line_end)
  }
  let vis = case d.public {
    True -> "pub "
    False -> ""
  }
  let sig = strip_leading_kind(d.signature)
  let main = line_tag <> " " <> vis <> sig
  case show_doc, d.doc {
    True, doc if doc != "" -> main <> "\n" <> indent_doc(doc)
    _, _ ->
      case d.doc {
        "" -> main
        doc -> main <> "  -- " <> first_line_truncated(doc)
      }
  }
}

fn strip_leading_kind(sig: String) -> String {
  // Signatures from decl.gleam are like "fn name(...) -> ...", "type Foo { ... }",
  // "opaque type Foo ...", "const x: ...". Return them as-is — these are the
  // Gleam keyword forms we want in the LLM-readable output.
  sig
}

fn first_line_truncated(doc: String) -> String {
  let first = case string.split_once(doc, "\n") {
    Ok(#(line, _)) -> line
    Error(_) -> doc
  }
  let trimmed = string.trim(first)
  case string.length(trimmed) > 80 {
    True -> string.slice(trimmed, 0, 77) <> "..."
    False -> trimmed
  }
}

fn indent_doc(doc: String) -> String {
  doc
  |> string.split("\n")
  |> list.map(fn(l) { "    /// " <> l })
  |> string.join("\n")
}

pub fn json(results: List(FileResult)) -> String {
  "[" <> string.join(list.map(results, file_json), ",") <> "]"
}

fn file_json(r: FileResult) -> String {
  "{\"path\":"
  <> quote(r.path)
  <> ",\"decls\":["
  <> string.join(list.map(r.decls, decl_json), ",")
  <> "]}"
}

fn decl_json(d: Decl) -> String {
  "{\"kind\":"
  <> quote(decl.kind_label(d.kind))
  <> ",\"name\":"
  <> quote(d.name)
  <> ",\"public\":"
  <> bool_str(d.public)
  <> ",\"line_start\":"
  <> int.to_string(d.line_start)
  <> ",\"line_end\":"
  <> int.to_string(d.line_end)
  <> ",\"signature\":"
  <> quote(d.signature)
  <> ",\"params\":["
  <> string.join(list.map(d.params, param_json), ",")
  <> "],\"return\":"
  <> quote(d.return)
  <> ",\"doc\":"
  <> quote(d.doc)
  <> "}"
}

fn param_json(p: decl.Param) -> String {
  "{\"label\":"
  <> quote(p.label)
  <> ",\"name\":"
  <> quote(p.name)
  <> ",\"type\":"
  <> quote(p.type_)
  <> "}"
}

fn bool_str(b: Bool) -> String {
  case b {
    True -> "true"
    False -> "false"
  }
}

fn quote(s: String) -> String {
  "\"" <> escape(s) <> "\""
}

fn escape(s: String) -> String {
  s
  |> string.replace("\\", "\\\\")
  |> string.replace("\"", "\\\"")
  |> string.replace("\n", "\\n")
  |> string.replace("\t", "\\t")
}
