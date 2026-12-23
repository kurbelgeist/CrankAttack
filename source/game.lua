-- Central game controller: state machine, entity arrays, collision resolution,
-- scoring and wave flow.
--
-- Entities never mutate these arrays themselves; they signal through return
-- values and flags, which is what keeps the reverse-iterate-and-remove loops
-- safe while a frame is being resolved.

local pd <const> = playdate
local gfx <const> = pd.graphics

class("Game").extends()

-- A bird killed higher than this can leave a pod behind. Low kills do not, so
-- clearing enemies early is rewarded and letting them descend is punished.
local POD_SPAWN_MAX_Y <const> = 169

--- Squared distance. Squared, because every caller compares it against a sum of
--- radii, and comparing squares gives the same answer without the square root.
local function dist2(x1, y1, x2, y2)
    local dx, dy = x1 - x2, y1 - y2
    return dx * dx + dy * dy
end

--- @param a table entity with x, y, radius
--- @param b table entity with x, y, radius
--- @return boolean
local function overlaps(a, b)
    local r = a.radius + b.radius
    return dist2(a.x, a.y, b.x, b.y) < r * r
end

function Game:init()
    Game.super.init(self)

    Art.build()
    Sfx.init()

    self.high_score = HighScore()
    self.title = Title()
    self.background = self.title.background

    self.state = STATE_START
    self.state_timer = 0
    self.score = 0
    self.lives = STARTING_LIVES
    self.wave = 1
    self.was_record = false

    self.ship = Ship()
    self.enemies = {}
    self.lasers = {}
    self.bombs = {}
    self.beams = {}
    self.explosions = {}
    self.sparks = {}
    self.boss = nil

    self.streak = 0
    self.rapid_fire = false

    self.wait_for_a_release = false
end

-- ---------------------------------------------------------------- lifecycle

function Game:_start_game()
    self.score = 0
    self.lives = STARTING_LIVES
    self.wave = DEBUG_START_WAVE or 1
    self.was_record = false
    self.streak = 0
    self.rapid_fire = false
    self.ship = Ship()
    self.wait_for_a_release = true
    self:_setup_wave()
end

function Game:_setup_wave()
    self.spec = Waves.spec(self.wave)
    self.enemies = {}
    self.bombs = {}
    self.beams = {}
    self.explosions = {}
    self.sparks = {}
    self.lasers = {}
    self.boss = nil
    self.formation = nil
    self.bomb_blackout = BOMB_BLACKOUT_FRAMES
    self.reserves = self.spec.reserves
    self.ship.rapid_fire = self.rapid_fire

    if self.spec.boss == BOSS_EYE then
        self.boss = BossEye(self.spec)
    elseif self.spec.boss == BOSS_CITY then
        self.boss = BossCity(self.spec)
        -- The city opens with escorts already in free flight, so the fight has
        -- pressure from the first frame rather than only after the descent.
        for _, x in ipairs(BOSS_CITY_START_ESCORTS) do
            local e = Enemy(ENEMY_KINDS.diver, x, BOSS_CITY_START_ESCORT_Y,
                            self.spec, nil)
            e.spawning = 0
            self:_add_enemy(e)
        end
    elseif self.spec.formation then
        self:_setup_formation()
    else
        for i, anchor in ipairs(WAVE_ANCHORS) do
            self:_add_enemy(Enemy(ENEMY_KINDS.double, anchor.x, anchor.y,
                                  self.spec, WAVE_SPAWN_DELAYS[i]))
        end
    end

    self:_set_state(STATE_WAVE_INTRO)
end

--- Formation levels, after the reference: the controller owns every unit's
--- position (Enemy.manual) and there are no reserves, so you clear exactly what
--- is placed. Circle: eight doubles that always split, on a turning, breathing
--- ring. Invaders: a block of divers that marches, drops, and once low enough
--- releases one unit into free flight at each reversal.
function Game:_setup_formation()
    self.reserves = 0
    local circle = self.spec.formation == FORMATION_CIRCLE
    self.formation = { circle = circle, angle = 0, r = 50, dr = 0.4, dir = 1 }
    local count = circle and 8 or 24
    for i = 1, count do
        local e = circle
            and Enemy(ENEMY_KINDS.double, 200, 78, self.spec, 17 + i * 6)
            or Enemy(ENEMY_KINDS.diver, 60 + ((i - 1) % 8) * 30,
                     26 + ((i - 1) // 8) * 22, self.spec, 17 + i * 3)
        e.manual = true
        e.form_slot = i
        if circle then e.splits = true end
        -- Lockstep flap: a formation should look drilled, not organic.
        e.anim_timer, e.anim_index, e.anim_frame = 0, 1, 1
        self:_add_enemy(e)
    end
    self:_update_formation()
end

function Game:_update_formation()
    local f = self.formation
    if f.circle then
        f.angle += 2 * math.pi / 170
        f.r += f.dr
        if f.r <= 40 or f.r >= 75 then f.dr = -f.dr end
        for _, e in ipairs(self.enemies) do
            if e.manual and e.form_slot then
                local a = f.angle + e.form_slot * (2 * math.pi / 8)
                e.x = 200 + math.cos(a) * f.r * 1.6
                e.y = 78 + math.sin(a) * f.r * 0.7
            end
        end
        return
    end

    local lo_x, hi_x, low_y, lowest = SCREEN_WIDTH, 0, 0, nil
    for _, e in ipairs(self.enemies) do
        if e.manual and e.form_slot then
            e.x += f.dir * 0.8
            lo_x, hi_x = math.min(lo_x, e.x), math.max(hi_x, e.x)
            if e.y >= low_y then low_y, lowest = e.y, e end
        end
    end
    if not lowest then return end
    if (f.dir < 0 and lo_x <= 16) or (f.dir > 0 and hi_x >= SCREEN_WIDTH - 16) then
        f.dir = -f.dir
        if low_y < 120 then
            for _, e in ipairs(self.enemies) do
                if e.manual and e.form_slot then e.y += 8 end
            end
        else
            lowest:release(lowest.y)
        end
    end
end

--- @param state string one of the STATE_* constants
function Game:_set_state(state)
    self.state = state
    self.state_timer = 0
end

--- Respect the entity cap at the call site, so cap policy lives in one place.
--- @param enemy Enemy
--- @return boolean whether it was actually added
function Game:_add_enemy(enemy)
    if #self.enemies >= MAX_ENEMIES then return false end
    self.enemies[#self.enemies + 1] = enemy
    return true
end

-- ------------------------------------------------------------- rapid fire

--- A shot resolved against an enemy. Only divers advance the streak; hitting
--- anything else is a wrong target and breaks it.
--- @param enemy Enemy
function Game:_note_hit(enemy)
    if self.rapid_fire then return end

    if enemy.kind.counts_for_streak then
        self.streak += 1
        if self.streak >= RAPID_STREAK_REQUIRED then
            self.rapid_fire = true
            self.streak = 0
            self.ship.rapid_fire = true
            Sfx.play("rapid")
        end
    elseif enemy.kind.name ~= "pod" then
        -- Pods are deliberately neutral: they are scenery you may choose to
        -- clear, and punishing that choice would make the streak feel arbitrary.
        self.streak = 0
    end
end

--- A shot left the top of the screen without hitting anything.
--
-- "In a row" is unambiguous only because at most one shot is in flight before
-- rapid fire is earned, so each resolves fully before the next exists. Raising
-- NORMAL_MAX_LASERS above 1 would silently make this order-dependent.
function Game:_note_miss()
    if not self.rapid_fire then
        self.streak = 0
    end
end

function Game:_note_death()
    self.rapid_fire = false
    self.streak = 0
    self.ship.rapid_fire = false
end

-- ---------------------------------------------------------------- scoring

--- @param points number base value before the loop multiplier
function Game:_add_score(points)
    self.score += points * self.spec.multiplier
end

-- --------------------------------------------------------------- updating

function Game:update()
    self.state_timer += 1

    -- The ship reads the crank only in play. Drain it everywhere else, or a
    -- turn made under a banner or on the title lands on the first play frame.
    if self.state ~= STATE_PLAYING then pd.getCrankChange() end

    if self.state == STATE_START then
        self.title:update()
        if pd.buttonJustPressed(pd.kButtonA) then
            self:_start_game()
        end
        self.title:draw_title(self.high_score:best())

    elseif self.state == STATE_WAVE_INTRO then
        self:_update_entities(true)
        self:_draw_field()
        self:_draw_banner(self.spec.boss and "WARNING" or ("WAVE " .. self.wave))
        if self.state_timer >= WAVE_INTRO_FRAMES then
            self:_set_state(STATE_PLAYING)
        end

    elseif self.state == STATE_PLAYING then
        self:_update_playing()
        self:_draw_field()
        Hud.draw(self)

    elseif self.state == STATE_WAVE_BONUS then
        self:_update_entities(true)
        self:_draw_field()
        local banner = self.spec.boss and "BOSS DOWN" or "WAVE CLEARED"
        self:_draw_banner(self.bonus_life and (banner .. "   +1 SHIP") or banner)
        if self.state_timer >= WAVE_BONUS_FRAMES then
            self.wave += 1
            self:_setup_wave()
        end

    elseif self.state == STATE_GAME_OVER then
        self.title:update()
        -- A is fire too: ignore it for a moment, or the results flash past
        if self.state_timer > 40 and pd.buttonJustPressed(pd.kButtonA) then
            self:_set_state(STATE_START)
        end
        self.title:draw_game_over(self.score, self.high_score:best(), self.was_record)
    end
end

function Game:_update_playing()
    -- Hold off firing until A has been released once, so the press that started
    -- the game does not carry through into the first shot.
    if self.wait_for_a_release then
        if not pd.buttonIsPressed(pd.kButtonA) then
            self.wait_for_a_release = false
        end
    end

    self.ship:update()
    self:_handle_fire()
    self:_update_entities(false)
    self:_resolve_collisions()

    -- The last life can go on the same frame the last enemy dies. Game over
    -- wins; a cleared-wave banner must not resurrect a finished run.
    if self.state ~= STATE_PLAYING then return end

    -- On a boss level the escorts are endless, so clearing the field is not the
    -- goal and #self.enemies says nothing. The boss's own death is the test.
    local cleared
    if self.spec.boss then
        cleared = self.boss == nil
    else
        cleared = #self.enemies == 0 and self.reserves <= 0
    end

    if cleared then
        self:_add_score(SCORE_WAVE_CLEAR)

        -- A life every third wave cleared, as in the reference. Level-based
        -- rather than score-based, so it rewards getting deeper rather than
        -- farming, and it arrives just often enough to keep a good run alive.
        if self.wave % BONUS_LIFE_EVERY_LEVELS == 0 then
            self.lives += 1
            self.bonus_life = true
            Sfx.play("rapid")
        else
            self.bonus_life = false
            Sfx.play("wave")
        end

        self:_set_state(STATE_WAVE_BONUS)
    end
end

function Game:_handle_fire()
    if self.wait_for_a_release then return end

    -- Rapid fire switches to autofire; before that every shot is a decision.
    local pressed = self.rapid_fire
        and (pd.buttonIsPressed(pd.kButtonA) or pd.buttonIsPressed(pd.kButtonB))
        or (pd.buttonJustPressed(pd.kButtonA) or pd.buttonJustPressed(pd.kButtonB))

    if pressed and self.ship:can_fire(#self.lasers) then
        self.lasers[#self.lasers + 1] = Laser(self.ship.x, self.ship.y - SHIP_HALF_H)
        self.ship:on_fired()
        Sfx.play("fire")
    end
end

--- @param frozen boolean true during intro/bonus banners: things animate but
--- nothing shoots and nothing can die
function Game:_update_entities(frozen)
    for i = #self.explosions, 1, -1 do
        if not self.explosions[i]:update() then
            table.remove(self.explosions, i)
        end
    end

    for i = #self.sparks, 1, -1 do
        local spark = self.sparks[i]
        spark.t -= 1
        if spark.t <= 0 then table.remove(self.sparks, i) end
    end

    for i = #self.enemies, 1, -1 do
        if not self.enemies[i]:update() then
            table.remove(self.enemies, i)
        end
    end

    if self.formation then self:_update_formation() end

    -- After the enemies: a boss owns the position of its orbiting escorts and
    -- must overwrite the wander they just did. It still updates while frozen,
    -- so the descent plays out under the WAVE banner -- only its projectiles
    -- and escort spawning are suppressed.
    if self.boss then
        if not self.boss:update() then
            self:_finish_boss()
        elseif not frozen then
            self:_service_boss()
        end
    end

    if frozen then return end

    if self.bomb_blackout > 0 then
        self.bomb_blackout -= 1
    end

    for i = #self.bombs, 1, -1 do
        if not self.bombs[i]:update() then
            table.remove(self.bombs, i)
        end
    end

    for i = #self.beams, 1, -1 do
        if not self.beams[i]:update() then
            table.remove(self.beams, i)
        end
    end

    self:_spawn_bombs()
end

--- Turn the boss's queued intents into real entities. Bosses never touch these
--- arrays; they describe what they want and the controller decides whether the
--- field has room, exactly as Enemy:wants_to_bomb() does for birds.
function Game:_service_boss()
    local boss = self.boss

    local shots = boss:take_shots()
    if shots then
        for _, shot in ipairs(shots) do
            if shot.kind == "beam" then
                if #self.beams < MAX_BEAMS then
                    self.beams[#self.beams + 1] = Beam(shot.x, shot.y)
                    Sfx.play("beam")
                end
            elseif shot.kind == "burst" then
                self:_add_explosion(shot.x, shot.y, 22)
            elseif #self.bombs < self.spec.max_bombs + BOSS_BOMB_HEADROOM then
                self.bombs[#self.bombs + 1] = Bomb.grenade(shot.x, shot.y)
                Sfx.play("bomb")
            end
        end
    end

    if boss.wants_escort then
        local e = Enemy(ENEMY_KINDS.diver, boss.x, boss.y, self.spec, nil)
        e.spawning = 0
        e.manual = true
        e.wander_limit_y = ESCORT_WANDER_LIMIT_Y
        -- Only confirm on success, so a refused add delays an escort rather
        -- than silently burning the boss's budget.
        if self:_add_enemy(e) then boss:took_escort(e) end
        boss.wants_escort = false
    end
end

--- The boss's death sequence has run out. Everything it owned goes with it.
function Game:_finish_boss()
    self.boss = nil
    self.enemies = {}
    self.bombs = {}
    self.beams = {}
end

--- At most one bomb may be created per frame across every enemy. That single
--- limiter is what stops a full wave from arriving as an unreadable wall.
function Game:_spawn_bombs()
    if self.bomb_blackout > 0 then return end
    if #self.bombs >= self.spec.max_bombs then return end

    for _, enemy in ipairs(self.enemies) do
        if enemy:wants_to_bomb() then
            local aim = self.spec.aimed_bombs and self.ship.x or nil
            local x = enemy.x + math.random(-3, 3)
            self.bombs[#self.bombs + 1] = Bomb(x, enemy.y + enemy.half_h, aim)
            Sfx.play("bomb")
            return
        end
    end
end

-- ------------------------------------------------------------- collisions

function Game:_resolve_collisions()
    self:_resolve_lasers()

    if not self.ship:is_vulnerable() then return end

    for _, bomb in ipairs(self.bombs) do
        if overlaps(bomb, self.ship) then
            self:_kill_ship()
            return
        end
    end

    for _, beam in ipairs(self.beams) do
        if beam:hits(self.ship) then
            self:_kill_ship()
            return
        end
    end

    for _, enemy in ipairs(self.enemies) do
        if enemy:is_active() and overlaps(enemy, self.ship) then
            self:_kill_ship()
            return
        end
    end
end

--- Test, move, test again. A shot travelling 11 px per frame against hitboxes a
--- fraction of that tall would otherwise tunnel straight through a target
--- between two frames.
function Game:_resolve_lasers()
    for i = #self.lasers, 1, -1 do
        local laser = self.lasers[i]

        local consumed = self:_resolve_laser_at(laser)
        if not consumed then
            if laser:update() then
                consumed = self:_resolve_laser_at(laser)
            else
                self:_note_miss()
                table.remove(self.lasers, i)
                goto continue
            end
        end

        if consumed then
            table.remove(self.lasers, i)
        end

        ::continue::
    end
end

--- Resolve one shot against the world at its current position. Enemies are
--- tested before the boss: escorts always fly at or below the structures that
--- would occlude them, so "enemies first" is "lowest first", which is what an
--- upward-travelling shot meets first.
--- @param laser Laser
--- @return boolean whether the shot was consumed
function Game:_resolve_laser_at(laser)
    local index = self:_laser_hit_index(laser)
    if index then
        self:_resolve_enemy_hit(index)
        return true
    end
    if self.boss then
        return self:_resolve_boss_hit(laser)
    end
    return false
end

--- @param laser Laser
--- @return boolean whether the shot was consumed
function Game:_resolve_boss_hit(laser)
    local result, x, y = self.boss:test_hit(laser)
    if result == BOSS_HIT_NONE then return false end

    if result == BOSS_HIT_BLOCKED then
        -- Deliberately not an explosion. An outward spark reads as "bounced"
        -- where the inward-collapsing dithered disc reads as "damage", and the
        -- player learns the difference from the contrast alone.
        self.sparks[#self.sparks + 1] = { x = x, y = y, t = BOSS_DEFLECT_FRAMES }
        Sfx.play("deflect")
        return true
    end

    self:_add_explosion(x, y, 10)
    Sfx.play("hit")

    if self.boss.state == "dying" then
        self:_add_score(SCORE_BOSS)
        self:_begin_boss_death()
    end
    return true
end

--- The boss is finished. Everything it was fielding dies with it, and the ship
--- is made safe: nobody should lose a life to a stray bomb during a spectacle
--- they have already won.
function Game:_begin_boss_death()
    Sfx.play("boss_die")
    self.bombs = {}
    self.beams = {}
    self.ship.invuln = BOSS_DEATH_INVULN

    -- Capped well under MAX_EXPLOSIONS so the boss's own sequence still has
    -- budget to spend.
    local budget = MAX_EXPLOSIONS // 2
    for _, e in ipairs(self.enemies) do
        if budget <= 0 then break end
        self:_add_explosion(e.x, e.y, e.half_w)
        budget -= 1
    end
    self.enemies = {}
end

--- @param laser Laser
--- @return number|nil index into self.enemies
function Game:_laser_hit_index(laser)
    for i = 1, #self.enemies do
        local enemy = self.enemies[i]
        if enemy:is_active() and overlaps(laser, enemy) then
            return i
        end
    end
    return nil
end

--- @param index number index into self.enemies
function Game:_resolve_enemy_hit(index)
    local enemy = self.enemies[index]

    -- So anything holding a reference -- a boss's escort list -- can prune
    -- without searching the enemy array.
    enemy.dead = true

    self:_note_hit(enemy)
    self:_add_score(enemy.kind.points)
    self:_add_explosion(enemy.x, enemy.y, enemy.half_w)

    local count = Waves.splits_into_four(self.wave) and 4 or 2
    local children = enemy:split(self.spec, count)

    table.remove(self.enemies, index)

    if children then
        Sfx.play("split")
        for _, child in ipairs(children) do
            self:_add_enemy(child)
        end
    else
        Sfx.play("hit")
        self:_maybe_spawn_pod(enemy)
    end

    -- A dead double is replaced from the reserve pool, which is what keeps a
    -- wave feeling like a siege rather than a fixed set of targets.
    if enemy.kind.name == "double" and self.reserves > 0 then
        self.reserves -= 1
        self:_add_enemy(Enemy(ENEMY_KINDS.double, enemy.x, enemy.y, self.spec, 75))
    end
end

--- Only birds that died intact, and died high, leave a pod.
--- @param enemy Enemy
function Game:_maybe_spawn_pod(enemy)
    if not self.spec.pods_enabled then return end
    if enemy.kind.name == "pod" then return end
    if enemy.y > POD_SPAWN_MAX_Y then return end

    self:_add_enemy(Enemy(ENEMY_KINDS.pod, enemy.x, enemy.y, self.spec, nil))
end

function Game:_add_explosion(x, y, radius)
    if #self.explosions >= MAX_EXPLOSIONS then return end
    self.explosions[#self.explosions + 1] = Explosion(x, y, radius)
end

function Game:_kill_ship()
    Sfx.play("death")
    self:_add_explosion(self.ship.x, self.ship.y, 16)
    self:_note_death()
    self.lives -= 1

    if self.lives <= 0 then
        self.was_record = self.high_score:record(self.score)
        self:_set_state(STATE_GAME_OVER)
        return
    end

    self.ship:respawn()
    self.bombs = {}
    self.bomb_blackout = BOMB_BLACKOUT_FRAMES
end

-- --------------------------------------------------------------- drawing

function Game:_draw_field()
    self.background:draw(0, 0)

    -- Two boss hooks, not one: the eye alien's escorts orbit out past its eye
    -- ring, so hull-behind and eyes-in-front puts them weaving inside the ring.
    -- The city gets the same split for free, which makes its band read as a
    -- solid barrier that things pass behind.
    if self.boss then self.boss:draw_back() end

    for _, bomb in ipairs(self.bombs) do bomb:draw() end
    for _, enemy in ipairs(self.enemies) do enemy:draw() end

    if self.boss then self.boss:draw_front() end

    for _, beam in ipairs(self.beams) do beam:draw() end
    for _, laser in ipairs(self.lasers) do laser:draw() end
    for _, explosion in ipairs(self.explosions) do explosion:draw() end
    self:_draw_sparks()

    self.ship:draw()

    if DEBUG_PERF then
        gfx.setImageDrawMode(gfx.kDrawModeFillWhite)
        pd.drawFPS(4, SCREEN_HEIGHT - 18)
        gfx.drawText(#self.enemies .. "e " .. #self.bombs .. "b", 40, SCREEN_HEIGHT - 20)
        gfx.setImageDrawMode(gfx.kDrawModeCopy)
    end
end

--- Deflection sparks: two chevrons opening outward from the impact point. The
--- opposite motion to an Explosion's inward collapse, which is what teaches the
--- player that a blocked shot did nothing.
function Game:_draw_sparks()
    for _, spark in ipairs(self.sparks) do
        local r = (BOSS_DEFLECT_FRAMES - spark.t) * 1.6 + 3
        gfx.drawLine(spark.x - r, spark.y + r, spark.x, spark.y)
        gfx.drawLine(spark.x + r, spark.y + r, spark.x, spark.y)
    end
end

--- @param text string
function Game:_draw_banner(text)
    gfx.setImageDrawMode(gfx.kDrawModeFillWhite)
    local width = gfx.getFont():getTextWidth(text)
    gfx.drawText(text, (SCREEN_WIDTH - width) // 2, 104)
    gfx.setImageDrawMode(gfx.kDrawModeCopy)
end
