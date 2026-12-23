-- lua tests/test_smoke.lua (from the project root)
local H = dofile("tests/stub.lua")
math.randomseed(5)
H.load("main", "\nGAME = game")
local g, ok = GAME, H.ok
for _ = 1, 200 do if g.state == "playing" then break end H.frame(g.state == "start" and "A" or "") end
ok(g.state == "playing", "A starts a run")

g:_set_state("gameOver")
for _ = 1, 30 do H.frame("A") end
ok(g.state == "gameOver", "tapping fire does not skip the result")
for _ = 1, 15 do H.frame() end
H.frame("A")
ok(g.state == "start", "A leads on after a moment")

-- the eye boss always keeps one eye to shoot at
local boss = BossEye({ hp = 1, loop = 0 })
boss.invulnerable, boss.state, boss.phase = false, "hover", 1
for i, eye in ipairs(boss.eyes) do eye.hp = i <= 2 and 1 or 0 end
boss.eyes_alive = 2
boss:_place_eyes()
for _, eye in ipairs(boss.eyes) do
	if eye.hp > 0 then boss:test_hit(eye) end
end
ok(boss.eyes_alive >= 1, "two shots at once leave the last eye (" .. boss.eyes_alive .. ")")

H.fuzz(60000)
ok(true, "random input")
H.done()
