# Changelog

## 0.1.0: Milestone 0 (foundation)

- App shell on LÖVE 11.5 with a cozy theme and a small immediate-mode UI kit.
- Home screen: New Project, Open Projects Folder, your projects (most recent first), bundled examples.
- Projects are plain folders: `project.json`, `main.lua`, optional `sprites.png`.
- Workspace with Code / Sprites / Map / SFX / Music tabs (code is read-only with syntax colours for now; the
  other tabs show what's coming).
- Play / Stop (F5 / Esc). Games run sandboxed at a fixed 60 fps on their own 480×270 screen, scaled crisply.
- Live reload: save `main.lua` in any editor and the running game restarts.
- Friendly error box with the line number and a **Show in code** button.
- Runtime: Lua + `+=`-style operators and `!=`, PICO-8-style drawing, input, maths, tables, strings,
  `store`/`fetch` saving, original 3×5 pixel font, 32-colour palette.
- Status bar with lines, PICO-8-style token count and characters.
- Examples: **Cozy Steam** (the starter) and **Shmup** (ported from Picotron with two small changes).
- Tests: `love . --test`.
