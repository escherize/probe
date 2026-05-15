/// Sets the process exit code on JS target. No-op on Erlang.
@external(javascript, "../probe_exit_ffi.mjs", "set_exit_code")
pub fn set_exit_code(code: Int) -> Nil {
  let _ = code
  Nil
}
