# Sharing your game

## 1. Export a .love file (built in)

In your project, open **Settings → Share → .love file**. Kotatsu saves `exports/<your-game>.love` in its save
folder (**Open exports folder** takes you there). The file contains your game plus the Kotatsu runtime
(no editors), so it's small: Meadow is about 120 KB.

Anyone with [LÖVE 11.5](https://love2d.org) can run it by double-clicking it, or with `love my-game.love`.
In the game, **F11** (or Alt+Enter) switches fullscreen and **Esc** quits.

## 2. One click: Windows app (built in, Windows download only)

In the Windows download of Kotatsu, **Settings → Share → Windows app** makes a folder
`exports/<your-game>-windows/` with `<Your Game>.exe` and the files it needs. Zip that folder and share it;
players just unzip and double-click. (It uses the plain copy of LÖVE, `love-runtime.exe`, that ships with Kotatsu.)

## 2½. One click: the web (itch.io)

**Settings → Share → For the web (itch.io)** makes `exports/<your-game>-web/` (open `index.html` through a web
server to play) and `exports/<your-game>-web.zip`. On itch.io, make a new project, set *Kind of project*
to **HTML**, upload the .zip and tick *This file will be played in the browser*. Done!

The first time, Kotatsu downloads LÖVE for browsers ([love.js](https://github.com/Davidobot/love.js),
MIT licence, about 5 MB) and keeps it, so later exports work offline. Web games use LÖVE 11.4; the few
things that differ are handled for you. Players click the game once so the browser lets it make sound.

## 3. Do it by hand (any system)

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

One-click Mac and Linux apps, and Android.
