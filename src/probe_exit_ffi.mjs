export function set_exit_code(code) {
  if (typeof process !== "undefined" && process) {
    process.exitCode = code;
  }
  return undefined;
}
