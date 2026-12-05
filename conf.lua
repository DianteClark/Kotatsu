function love.conf(t)
  t.identity = "kotatsu"          -- save folder name
  t.version = "11.5"
  t.window.title = "Kotatsu"
  t.window.width = 1280
  t.window.height = 720
  t.window.minwidth = 960
  t.window.minheight = 560
  t.window.resizable = true
  t.window.vsync = 1
  t.window.icon = "assets/icon.png" -- the cozy kotatsu (window and taskbar)
  t.modules.physics = false
end
