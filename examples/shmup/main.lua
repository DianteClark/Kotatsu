-- shmup: 10 levels, 3 waves + a boss each
-- arrows = move, z = fire
-- this is the picotron version of our shmup, running in kotatsu.
-- changes: the save name, and sound effects (made in the sfx tab):
--   sfx 0 shoot, 1 explosion, 2 ouch, 3 level up

local W, H = 480, 270
local PY = H - 30   -- ship's y position
local SAVE = "hiscore"

-- ===== setup =====
function _init()
	local data = fetch(SAVE)
	hi = (data and data.hi) or 0
	state = "title"
	ot = 0
end

function start_game()
	score, lives, level, win = 0, 3, 1, false
	px, pcd, inv = W/2 - 12, 0, 0
	start_level()
	state = "play"
end

function start_level()
	wave, boss = 0, nil
	pb, eb, en = {}, {}, {}
	wt = 90
end

function game_over()
	state, ot = "over", 60
	if score > hi then
		hi = score
		store(SAVE, {hi = hi})
	end
end

function hit(ax,ay,aw,ah, bx,by,bw,bh)
	return ax < bx+bw and bx < ax+aw and ay < by+bh and by < ay+ah
end

-- ===== spawning =====
function spawn_wave()
	wave += 1
	local n = min(3 + flr(level/2), 8)
	local mk = min(3, 1 + flr((level-1)/3))
	for i = 0, n-1 do
		local x = (i + 0.5) * W / n
		add(en, {x=x, bx=x, y=-24-(i%2)*36, t=0, k=1+i%mk})
	end
end

function spawn_boss()
	local hp = 20 + level*8
	boss = {x=W/2, y=-60, hp=hp, mhp=hp, dir=1, t=0}
end

-- ===== update (60 times a second) =====
function _update()
	if state ~= "play" then
		ot -= 1
		if ot <= 0 and (btnp(4) or btnp(5)) then start_game() end
		return
	end
	update_player()
	update_waves()
	update_enemies()
	update_boss()
	update_bullets()
	check_hits()
end

function update_player()
	if btn(0) then px -= 4.5 end
	if btn(1) then px += 4.5 end
	px = mid(0, px, W - 24)
	pcd -= 1
	if btn(4) and pcd <= 0 then
		add(pb, {x=px+11, y=PY-20})
		pcd = 8
		sfx(0)
	end
	if inv > 0 then inv -= 1 end
end

function update_waves()
	if #en > 0 or boss then return end
	wt -= 1
	if wt > 0 then return end
	if wave < 3 then spawn_wave() else spawn_boss() end
	wt = 60
end

function update_enemies()
	local spd = 1.2 + level*0.15
	local fr = 0.003 + level*0.0015
	for e in all(en) do
		e.t += 1
		e.y += spd
		if e.k == 2 then e.x = e.bx + sin(e.t/90)*36 end
		if e.k == 3 and e.y > 90 then
			e.y += spd
			e.x += (px+12 > e.x) and 1.8 or -1.8
		end
		if e.y > 0 and rnd() < fr then
			add(eb, {x=e.x, y=e.y+12, dx=0, dy=3+level*0.3})
		end
		if e.y > H+12 then del(en, e) end
	end
end

function update_boss()
	if not boss then return end
	local b = boss
	b.t += 1
	if b.y < 60 then b.y += 1.5 return end
	b.x += b.dir * (1.5 + level*0.24)
	if b.x < 48 or b.x > W-48 then b.dir = -b.dir end
	if b.t % max(20, 60 - level*4) == 0 then
		for a = -2, 2 do
			add(eb, {x=b.x, y=b.y+24, dx=a*1.2, dy=3.6})
		end
	end
	if level >= 5 and b.t % 45 == 0 then
		local dx, dy = px+12-b.x, PY-b.y
		local d = sqrt(dx*dx + dy*dy)
		add(eb, {x=b.x, y=b.y+24, dx=dx/d*4.5, dy=dy/d*4.5})
	end
end

function update_bullets()
	for b in all(pb) do
		b.y -= 9
		if b.y < -12 then del(pb, b) end
	end
	for b in all(eb) do
		b.x += b.dx
		b.y += b.dy
		if b.y > H+12 or b.x < -12 or b.x > W+12 then del(eb, b) end
	end
end

function check_hits()
	for b in all(pb) do
		local used = false
		for e in all(en) do
			if not used and hit(b.x,b.y,3,12, e.x-12,e.y-12,24,24) then
				del(en, e)
				sfx(1)
				score += 10
				used = true
			end
		end
		if not used and boss and hit(b.x,b.y,3,12, boss.x-36,boss.y-24,72,48) then
			boss.hp -= 1
			used = true
		end
		if used then del(pb, b) end
	end

	if boss and boss.hp <= 0 then
		score += 100*level
		level += 1
		sfx(3)
		if level > 10 then win = true game_over() return end
		start_level()
		return
	end

	if inv > 0 then return end
	local hurt = false
	for b in all(eb) do
		if hit(b.x-3,b.y-3,6,6, px,PY,24,18) then hurt = true end
	end
	for e in all(en) do
		if hit(e.x-12,e.y-12,24,24, px,PY,24,18) then
			hurt = true
			del(en, e)
		end
	end
	if hurt then
		lives -= 1
		inv = 120
		sfx(2)
		eb = {}
		if lives <= 0 then game_over() end
	end
end

-- ===== draw =====
function ctext(s, y, c)
	print(s, W/2 - text_width(s)/2, y, c)
end

function _draw()
	cls(0)
	if state == "title" then
		ctext("SHMUP", 90, 7)
		ctext("PRESS Z TO START", 140, 6)
		ctext("HI "..hi, 170, 10)
		return
	end
	if state == "over" then
		ctext(win and "YOU WIN!" or "GAME OVER", 90, 7)
		ctext("SCORE "..score, 120, 7)
		ctext("HI "..hi, 140, 10)
		if ot <= 0 then ctext("PRESS Z", 180, 6) end
		return
	end
	if inv % 8 < 4 then
		rectfill(px, PY, px+23, PY+17, 12)
		rectfill(px+10, PY-8, px+13, PY-1, 7)
	end
	for b in all(pb) do rectfill(b.x, b.y, b.x+2, b.y+11, 10) end
	local cols = {8, 11, 9}
	for e in all(en) do circfill(e.x, e.y, 12, cols[e.k]) end
	for b in all(eb) do circfill(b.x, b.y, 3, 14) end
	if boss then
		rectfill(boss.x-36, boss.y-24, boss.x+36, boss.y+24, 2)
		rectfill(boss.x-16, boss.y-6, boss.x+16, boss.y+6, 8)
		rectfill(W/2-100, 16, W/2-100 + 200*boss.hp/boss.mhp, 19, 8)
	end
	print("SCORE "..score, 6, 4, 7)
	print("HI "..hi, 180, 4, 10)
	print("LV "..level, 320, 4, 6)
	print("LIVES "..lives, 400, 4, 8)
	if wave == 0 and not boss then ctext("LEVEL "..level, H/2, 7) end
end
