import gleam/int
import gleam/list
import gleam/option.{None, Some}
import gleam/string
import glance
import probe/line_index.{type LineIndex}
import probe/type_print

pub type Kind {
  FunctionKind
  TypeKind
  TypeAliasKind
  ConstantKind
  ImportKind
}

pub type Decl {
  Decl(
    kind: Kind,
    name: String,
    public: Bool,
    line_start: Int,
    line_end: Int,
    signature: String,
    params: List(Param),
    return: String,
    doc: String,
  )
}

pub type Param {
  Param(label: String, name: String, type_: String)
}

pub fn kind_label(k: Kind) -> String {
  case k {
    FunctionKind -> "fn"
    TypeKind -> "type"
    TypeAliasKind -> "alias"
    ConstantKind -> "const"
    ImportKind -> "import"
  }
}

pub fn from_module(
  mod: glance.Module,
  idx: LineIndex,
  source: String,
) -> List(Decl) {
  let lines = string.split(source, "\n")
  let fns = list.map(mod.functions, fn(d) { from_function(d.definition, idx) })
  let types =
    list.map(mod.custom_types, fn(d) { from_custom_type(d.definition, idx) })
  let aliases =
    list.map(mod.type_aliases, fn(d) { from_type_alias(d.definition, idx) })
  let consts =
    list.map(mod.constants, fn(d) { from_constant(d.definition, idx) })
  let imports = list.map(mod.imports, fn(d) { from_import(d.definition, idx) })
  list.flatten([imports, types, aliases, consts, fns])
  |> list.sort(fn(a, b) { int.compare(a.line_start, b.line_start) })
  |> list.map(fn(d) {
    Decl(..d, doc: extract_doc(lines, d.line_start))
  })
}

/// Walks upward from the line above `line_start`, skipping `@attr(...)` lines,
/// collecting contiguous `///` doc-comment lines. Returns the doc body joined
/// with newlines, with the `/// ` prefix stripped, or "" if none.
fn extract_doc(lines: List(String), line_start: Int) -> String {
  // 1-based -> 0-based, minus one (the line above the decl).
  let idx = line_start - 2
  collect_doc(lines, idx, [])
  |> string.join("\n")
}

fn collect_doc(
  lines: List(String),
  idx: Int,
  acc: List(String),
) -> List(String) {
  case idx < 0 {
    True -> acc
    False ->
      case nth(lines, idx) {
        Error(_) -> acc
        Ok(line) -> {
          let trimmed = string.trim_start(line)
          case classify(trimmed) {
            DocLine(body) -> collect_doc(lines, idx - 1, [body, ..acc])
            AttrLine -> collect_doc(lines, idx - 1, acc)
            Other -> acc
          }
        }
      }
  }
}

type LineKind {
  DocLine(String)
  AttrLine
  Other
}

fn classify(trimmed: String) -> LineKind {
  case string.starts_with(trimmed, "///") {
    True -> {
      let body = string.drop_start(trimmed, 3)
      // Strip exactly one leading space if present.
      let body = case string.starts_with(body, " ") {
        True -> string.drop_start(body, 1)
        False -> body
      }
      DocLine(body)
    }
    False ->
      case string.starts_with(trimmed, "@") {
        True -> AttrLine
        False -> Other
      }
  }
}

fn nth(xs: List(a), idx: Int) -> Result(a, Nil) {
  case xs, idx {
    [], _ -> Error(Nil)
    [h, ..], 0 -> Ok(h)
    [_, ..t], n -> nth(t, n - 1)
  }
}

fn from_function(f: glance.Function, idx: LineIndex) -> Decl {
  let glance.Span(start, end) = f.location
  let params = list.map(f.parameters, param_from)
  let ret = type_print.render_option(f.return)
  let sig =
    "fn "
    <> f.name
    <> "("
    <> string.join(list.map(params, param_to_str), ", ")
    <> ") -> "
    <> ret
  Decl(
    kind: FunctionKind,
    name: f.name,
    public: f.publicity == glance.Public,
    line_start: line_index.line_at(idx, start),
    line_end: line_index.line_at(idx, end),
    signature: sig,
    params: params,
    return: ret,
    doc: "",
  )
}

fn param_from(p: glance.FunctionParameter) -> Param {
  let label = case p.label {
    None -> ""
    Some(l) -> l
  }
  let name = case p.name {
    glance.Named(n) -> n
    glance.Discarded(n) -> "_" <> n
  }
  Param(label: label, name: name, type_: type_print.render_option(p.type_))
}

fn param_to_str(p: Param) -> String {
  let head = case p.label {
    "" -> p.name
    l -> l <> " " <> p.name
  }
  head <> ": " <> p.type_
}

fn from_custom_type(t: glance.CustomType, idx: LineIndex) -> Decl {
  let glance.Span(start, end) = t.location
  let head = case t.opaque_ {
    True -> "opaque type "
    False -> "type "
  }
  let params = case t.parameters {
    [] -> ""
    ps -> "(" <> string.join(ps, ", ") <> ")"
  }
  let variants =
    t.variants
    |> list.map(fn(v) { v.name })
    |> string.join(" | ")
  let sig = head <> t.name <> params <> " { " <> variants <> " }"
  Decl(
    kind: TypeKind,
    name: t.name,
    public: t.publicity == glance.Public,
    line_start: line_index.line_at(idx, start),
    line_end: line_index.line_at(idx, end),
    signature: sig,
    params: [],
    return: "",
    doc: "",
  )
}

fn from_type_alias(t: glance.TypeAlias, idx: LineIndex) -> Decl {
  let glance.Span(start, end) = t.location
  let params = case t.parameters {
    [] -> ""
    ps -> "(" <> string.join(ps, ", ") <> ")"
  }
  let sig =
    "type " <> t.name <> params <> " = " <> type_print.render(t.aliased)
  Decl(
    kind: TypeAliasKind,
    name: t.name,
    public: t.publicity == glance.Public,
    line_start: line_index.line_at(idx, start),
    line_end: line_index.line_at(idx, end),
    signature: sig,
    params: [],
    return: type_print.render(t.aliased),
    doc: "",
  )
}

fn from_constant(c: glance.Constant, idx: LineIndex) -> Decl {
  let glance.Span(start, end) = c.location
  let ann = type_print.render_option(c.annotation)
  Decl(
    kind: ConstantKind,
    name: c.name,
    public: c.publicity == glance.Public,
    line_start: line_index.line_at(idx, start),
    line_end: line_index.line_at(idx, end),
    signature: "const " <> c.name <> ": " <> ann,
    params: [],
    return: ann,
    doc: "",
  )
}

fn from_import(i: glance.Import, idx: LineIndex) -> Decl {
  let glance.Span(start, end) = i.location
  let alias = case i.alias {
    None -> ""
    Some(glance.Named(n)) -> " as " <> n
    Some(glance.Discarded(n)) -> " as _" <> n
  }
  Decl(
    kind: ImportKind,
    name: i.module,
    public: False,
    line_start: line_index.line_at(idx, start),
    line_end: line_index.line_at(idx, end),
    signature: "import " <> i.module <> alias,
    params: [],
    return: "",
    doc: "",
  )
}
