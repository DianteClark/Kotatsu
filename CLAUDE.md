# Working on Kotatsu

Kotatsu is a cozy all-in-one game workshop built on LÖVE 11.5 (LuaJIT). Read `docs/DESIGN.md` first; it holds
every decision made so far and the milestone plan. Record new decisions there, and user-facing changes in
`docs/CHANGELOG.md`.

## Ground rules

- Plain Lua 5.1 / LuaJIT in the app code (no `goto`, no integer division `//`, no 5.3+ features).
- Keep `runtime/` independent of `app/` and `ui/`. Exported games ship the runtime without the editors.
- Game-facing API names follow PICO-8 / Picotron where one exists. Document every API change in `docs/API.md`.
- The project owner learns best from simple, plain-language explanations; keep comments and docs friendly.
- Free and MIT forever: no paywalled features.

## Checking your work

- `love . --test` runs the unit tests (needs a display; use Xvfb with `SDL_AUDIODRIVER=dummy` in CI/headless).
- `love . --example shmup --play` opens an example and plays it.
- For UI changes, run under Xvfb, drive with `xdotool`, and look at screenshots/GIFs before calling it done.
