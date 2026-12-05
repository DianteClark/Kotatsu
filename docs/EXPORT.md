# Sharing your game

## 1. Export a .love file (built in)

In your project, open **Settings → Export .love file**. Kotatsu saves `exports/<your-game>.love` in its save
folder (**Open exports folder** takes you there). The file contains your game plus the Kotatsu runtime
(no editors), so it's small: Meadow is about 120 KB.

Anyone with [LÖVE 11.5](https://love2d.org) can run it by double-clicking it, or with `love my-game.love`.
In the game, **F11** (or Alt+Enter) switches fullscreen and **Esc** quits.

## 2. Make a standalone app (no LÖVE install needed)

This uses LÖVE's standard "fusing". You only need the official LÖVE 11.5 download for that system.

**Windows** (from the LÖVE 11.5 zip for Windows):

```
copy /b love.exe+my-game.love my-game.exe
```

Ship `my-game.exe` together with all the `.dll` files from the LÖVE folder and `license.txt`.

**Linux:** use the LÖVE AppImage and append your `.love` (see love2d.org/wiki/Game_Distribution), or ship the
`.love` alongside instructions.

**macOS:** copy `love.app`, rename it, put `my-game.love` inside `Contents/Resources/`, and edit `Info.plist`
(full steps: love2d.org/wiki/Game_Distribution).

**Web:** community tools such as love.js can run `.love` files in a browser.

## Coming later

One-click standalone apps from inside Kotatsu (needs the LÖVE binaries bundled with Kotatsu's own release builds).
