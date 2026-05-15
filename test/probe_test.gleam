import gleam/list
import gleeunit
import glance
import probe/decl
import probe/line_index

pub fn main() -> Nil {
  gleeunit.main()
}

const sample = "import gleam/io

pub type Color {
  Red
  Green
  Blue
}

pub fn greet(name: String) -> String {
  \"hello \" <> name
}

fn helper(x: Int, y: Int) -> Int {
  x + y
}

const pi: Float = 3.14
"

pub fn line_index_basic_test() {
  let idx = line_index.build("a\nbb\nccc")
  // Byte 0 -> line 1, byte 2 (after first \n) -> line 2, byte 5 -> line 3
  assert line_index.line_at(idx, 0) == 1
  assert line_index.line_at(idx, 2) == 2
  assert line_index.line_at(idx, 5) == 3
}

pub fn parse_sample_test() {
  let assert Ok(mod) = glance.module(sample)
  let idx = line_index.build(sample)
  let decls = decl.from_module(mod, idx, sample)

  // Expect: 1 import, 1 type, 2 fns, 1 const = 5 decls
  assert list.length(decls) == 5

  let names = list.map(decls, fn(d) { d.name })
  assert list.contains(names, "gleam/io")
  assert list.contains(names, "Color")
  assert list.contains(names, "greet")
  assert list.contains(names, "helper")
  assert list.contains(names, "pi")
}

pub fn function_signature_test() {
  let assert Ok(mod) = glance.module(sample)
  let idx = line_index.build(sample)
  let decls = decl.from_module(mod, idx, sample)
  let assert Ok(greet) =
    list.find(decls, fn(d) { d.name == "greet" })
  assert greet.kind == decl.FunctionKind
  assert greet.public == True
  assert greet.return == "String"
  assert list.length(greet.params) == 1
}

pub fn private_function_test() {
  let assert Ok(mod) = glance.module(sample)
  let idx = line_index.build(sample)
  let decls = decl.from_module(mod, idx, sample)
  let assert Ok(helper) = list.find(decls, fn(d) { d.name == "helper" })
  assert helper.public == False
  assert list.length(helper.params) == 2
}

const doc_sample = "/// First line of docs.
/// Second line.
@deprecated(\"old\")
pub fn documented() -> Int {
  1
}

pub fn undocumented() -> Int {
  2
}
"

pub fn doc_extraction_test() {
  let assert Ok(mod) = glance.module(doc_sample)
  let idx = line_index.build(doc_sample)
  let decls = decl.from_module(mod, idx, doc_sample)
  let assert Ok(d) = list.find(decls, fn(x) { x.name == "documented" })
  assert d.doc == "First line of docs.\nSecond line."
  let assert Ok(u) = list.find(decls, fn(x) { x.name == "undocumented" })
  assert u.doc == ""
}
