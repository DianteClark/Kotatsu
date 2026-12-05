-- luacheck settings (run: luacheck .) - used for code scrubs
std = "luajit"
globals = { "love", "KOTATSU_UPDATED" }
read_globals = { "jit" }
max_line_length = 150
exclude_files = { "examples/**", "tests/fixtures/**", "runtime/fonts/**", ".git/**" }
ignore = {
  "212",        -- unused arguments are fine (callbacks have fixed shapes)
  "212/self",   -- unused self is fine in methods
  "611", "612", "613", "614",  -- whitespace nits
}
