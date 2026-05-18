import glance
import gleam/list
import gleam/option.{type Option, None, Some}
import gleam/string

pub fn render(t: glance.Type) -> String {
  case t {
    glance.NamedType(_, name, module, params) -> {
      let prefix = case module {
        None -> name
        Some(m) -> m <> "." <> name
      }
      case params {
        [] -> prefix
        _ -> prefix <> "(" <> render_list(params) <> ")"
      }
    }
    glance.TupleType(_, elements) -> "#(" <> render_list(elements) <> ")"
    glance.FunctionType(_, params, return) ->
      "fn(" <> render_list(params) <> ") -> " <> render(return)
    glance.VariableType(_, name) -> name
    glance.HoleType(_, name) -> "_" <> name
  }
}

pub fn render_option(t: Option(glance.Type)) -> String {
  case t {
    None -> "_"
    Some(ty) -> render(ty)
  }
}

fn render_list(ts: List(glance.Type)) -> String {
  ts
  |> list.map(render)
  |> string.join(", ")
}
