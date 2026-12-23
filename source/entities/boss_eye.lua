-- The eye alien (slot 9).
--
-- The hull itself is never damageable -- only the eleven eyes orbiting it, 18
-- hits in total. Strip them all and the ring collapses inward to feed the last
-- survivor, which is briefly untouchable before regrowing into a second phase
-- that lobs grenades and heals if you let it.

local pd <const> = playdate
local gfx <const> = pd.graphics

class("BossEye").extends(Boss)

-- The eyes are evenly spaced, so only the ring's base angle needs trig: each
-- eye is the previous one rotated by a constant step, which is two multiply-
-- adds. Two trig calls a frame instead of twenty-two.
local STEP_COS <const> = math.cos(2 * math.pi / BOSS_EYE_COUNT)
local STEP_SIN <const> = math.sin(2 * math.pi / BOSS_EYE_COUNT)

local CONVERGE_FRAMES <const> = 49

function BossEye:init(spec)
    BossEye.super.init(self, spec)

    self.x = BOSS_EYE_HOME_X
    self.y = BOSS_ENTRY_Y
    self.hover_y = BOSS_EYE_HOVER_Y

    self.attack_period = BOSS_EYE_ATTACK_PERIOD
    self.attack_grace = BOSS_EYE_ATTACK_GRACE
    self.telegraph_frames = 30
    self.death_frames = BOSS_EYE_DEATH_FRAMES

    self.spin = 0
    self.phase = 1
    self.eyes_alive = BOSS_EYE_COUNT
    self.grenade_timer = 0
    self.hp = 0

    self.eyes = {}
    for i = 1, BOSS_EYE_COUNT do
        local size = (i - 1) % 6 + 1
        self.eyes[i] = {
            size = size,
            r = BOSS_EYE_RADII[size],
            hp = BOSS_EYE_HP[size],
            max_hp = BOSS_EYE_HP[size],
            orbit = BOSS_EYE_ORBIT,
            flash = 0,
            x = self.x,
            y = self.y,
        }
    end
    self:_place_eyes()
end

function BossEye:_update_hover()
    self.x = BOSS_EYE_HOME_X
        + math.sin(self.t / BOSS_EYE_BOB_X_PERIOD * 2 * math.pi) * BOSS_EYE_BOB_X
    self.y = self.hover_y
        + math.sin(self.t / BOSS_EYE_BOB_Y_PERIOD * 2 * math.pi) * BOSS_EYE_BOB_Y
end

function BossEye:_place_eyes()
    local ux, uy = math.cos(self.spin), math.sin(self.spin)
    for i = 1, BOSS_EYE_COUNT do
        local eye = self.eyes[i]
        eye.x = self.x + ux * eye.orbit
        eye.y = self.y + uy * eye.orbit
        ux, uy = ux * STEP_COS - uy * STEP_SIN, ux * STEP_SIN + uy * STEP_COS
    end
end

--- The lowest eye still alive -- the one an upward shot reaches first, and the
--- one that fires.
--- @return table|nil
function BossEye:_lowest_eye()
    local best, best_y = nil, -math.huge
    for i = 1, BOSS_EYE_COUNT do
        local eye = self.eyes[i]
        if eye.hp > 0 and eye.y > best_y then
            best, best_y = eye, eye.y
        end
    end
    return best
end

function BossEye:_update_fight()
    self.spin += (self.telegraph > 0) and BOSS_EYE_SPIN_FAST or BOSS_EYE_SPIN

    for i = 1, BOSS_EYE_COUNT do
        local eye = self.eyes[i]
        if eye.flash > 0 then eye.flash -= 1 end
    end

    if self.state == "fight" then
        self:_place_eyes()
        self:_tick_escorts()
        self:_update_escort_orbits()

        if self:_tick_attack() then
            local eye = self:_lowest_eye()
            if eye then
                self:_queue_shot("beam", eye.x, eye.y + eye.r)
                self.freeze = BOSS_EYE_FREEZE
            end
        end

        -- The last eye alive is the trigger: escorts stop, attacks stop, and
        -- the ring pulls itself inward around the survivor.
        if self.eyes_alive <= 1 then
            for _, e in ipairs(self.escorts) do e:release(e.y) end
            self.wants_escort = false   -- one falling due right now would hang in the air
            self.state = "converge"
            self.invulnerable = true
            self.telegraph = 0
            self.freeze = 0
            self.converge_timer = CONVERGE_FRAMES
            Sfx.play("deflect")
        end

    elseif self.state == "converge" then
        self.converge_timer -= 1
        local done = true
        for i = 1, BOSS_EYE_COUNT do
            local eye = self.eyes[i]
            eye.orbit = math.max(BOSS_EYE_ORBIT_INNER,
                                 eye.orbit - BOSS_EYE_CONVERGE_SPEED)
            if eye.orbit > BOSS_EYE_ORBIT_INNER then done = false end
        end
        self:_place_eyes()

        if done or self.converge_timer <= 0 then
            self.state = "final"
            self.phase = 2
            self.invulnerable = false
            self.hp = BOSS_EYE_FINAL_HP
            self.grenade_timer = 50   -- a grace beat before the first volley
        end

    elseif self.state == "final" then
        self:_place_eyes()
        -- Left alone it heals, so phase 2 is a race rather than a stalemate.
        self.hp = math.min(BOSS_EYE_FINAL_HP, self.hp + BOSS_EYE_REGEN)
        self:_update_grenades()
    end
end

--- Phase 2 has no laser, only grenades. Keeping the two phases' attacks
--- disjoint is what makes the second feel like a different fight rather than
--- the first with more health.
function BossEye:_update_grenades()
    self.grenade_timer -= 1
    if self.grenade_timer > 0 then return end

    local survivor = self:_lowest_eye()
    if survivor then
        self:_queue_shot("grenade", survivor.x, survivor.y)
    end
    -- Volleys of three, then a long pause.
    self.grenade_volley = (self.grenade_volley or 0) + 1
    if self.grenade_volley >= 3 then
        self.grenade_volley = 0
        self.grenade_timer = 120
    else
        self.grenade_timer = 10
    end
end

--- Escorts spiral outward from the hull, then peel off to free flight.
function BossEye:_update_escort_orbits()
    for i = #self.escorts, 1, -1 do
        local e = self.escorts[i]
        e.orbit_age += 1

        if e.orbit_age >= 417 and e.y > 60 then
            e:release(e.y)
        else
            local radius = math.min(18 + e.orbit_age * 1.5, 68)
            local angle = e.orbit_index * (2 * math.pi / 5)
                + self.t / BOSS_ESCORT_ORBIT_PERIOD * 2 * math.pi
            e.x = self.x + math.cos(angle) * radius
            e.y = self.y + math.sin(angle) * radius
        end
    end
end

--- Eyes overlap on the ring, so several can contain one shot. The lowest wins:
--- that is the one an upward-travelling shot physically reaches first, and it
--- is the only rule a player can form an intuition about.
--- @param laser Laser
--- @return number, number|nil, number|nil
function BossEye:test_hit(laser)
    if not self:is_active() then return BOSS_HIT_NONE end

    local best, best_y = nil, -math.huge
    for i = 1, BOSS_EYE_COUNT do
        local eye = self.eyes[i]
        if eye.hp > 0 and eye.y > best_y then
            local dx, dy = laser.x - eye.x, laser.y - eye.y
            -- Matches overlaps() exactly, so shot geometry against an eye is
            -- identical to shot geometry against a bird.
            local r = eye.r + LASER_HALF_H
            if dx * dx + dy * dy < r * r then
                best, best_y = eye, eye.y
            end
        end
    end

    if not best then return BOSS_HIT_NONE end

    -- The convergence is the one window where nothing can be hurt. The shot is
    -- still consumed, so it reads as absorbed rather than as passing through.
    if self.invulnerable then
        return BOSS_HIT_BLOCKED, best.x, best.y + best.r
    end

    if self.phase == 2 then
        self.hp -= 1
        best.flash = BOSS_HURT_FRAMES
        if self.hp <= 0 then
            self:begin_death()
        end
        return BOSS_HIT_DAMAGED, best.x, best.y
    end

    -- Two shots in one frame must not take the last two eyes: the final phase
    -- needs one eye to shoot at.
    if self.eyes_alive <= 1 then
        return BOSS_HIT_BLOCKED, best.x, best.y + best.r
    end

    best.hp -= 1
    best.flash = BOSS_HURT_FRAMES
    if best.hp <= 0 then
        self.eyes_alive -= 1
    end
    return BOSS_HIT_DAMAGED, best.x, best.y
end

function BossEye:_update_death()
    local elapsed = BOSS_EYE_DEATH_FRAMES - self.death_timer
    if elapsed % 6 == 0 then
        local angle = math.random() * 2 * math.pi
        local radius = math.random(0, 55)
        self:_queue_shot("burst",
                         self.x + math.cos(angle) * radius,
                         self.y + math.sin(angle) * radius)
    end
end

--- Sustained inversion on a 4-on/4-off cycle. The game has already taught this
--- idiom twice -- Enemy:draw flashes inverted on a hit, and Ship:draw blinks on
--- the same cadence while invulnerable -- so a sustained version reads as "not
--- a valid target right now" without ever needing to be explained.
--- @return boolean
function BossEye:_blinking()
    return self.invulnerable and (self.t // 4) % 2 == 0
end

function BossEye:draw_back()
    local blink = self:_blinking()
    if blink then gfx.setImageDrawMode(gfx.kDrawModeInverted) end
    ART.boss_eye_hull:drawAnchored(self.x, self.y, 0.5, 0.5)
    if blink then gfx.setImageDrawMode(gfx.kDrawModeCopy) end
end

function BossEye:draw_front()
    if self.state == "dying" then return end

    local blink = self:_blinking()

    for i = 1, BOSS_EYE_COUNT do
        local eye = self.eyes[i]
        if eye.hp > 0 then
            local invert = blink or eye.flash > 0
            if invert then gfx.setImageDrawMode(gfx.kDrawModeInverted) end
            if self.phase == 2 then
                self:_draw_final_eye(eye)
            else
                ART.boss_eye[eye.size][eye.hp]:drawAnchored(eye.x, eye.y, 0.5, 0.5)
            end
            if invert then gfx.setImageDrawMode(gfx.kDrawModeCopy) end
        elseif self.state == "converge" then
            -- Dead eyes keep converging as hollow rings, so the collapse reads
            -- as the ring feeding the survivor rather than simply vanishing.
            gfx.drawCircleAtPoint(eye.x, eye.y, eye.r * 0.5)
        end
    end
end

--- The phase-2 eye's pupil tracks a float HP that regenerates, so it is the one
--- eye drawn as a blit plus a primitive rather than from the baked set.
function BossEye:_draw_final_eye(eye)
    ART.boss_eye_final:drawAnchored(eye.x, eye.y, 0.5, 0.5)
    -- Matches the baked eyes: the pupil blows wide as health drops.
    local pupil = 16 * (0.28 + 0.30 * (1 - self.hp / BOSS_EYE_FINAL_HP))
    if pupil > 0.5 then
        gfx.setColor(gfx.kColorBlack)
        gfx.fillCircleAtPoint(eye.x, eye.y, pupil)
        gfx.setColor(gfx.kColorWhite)
    end
end
