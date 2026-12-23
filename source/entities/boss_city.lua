-- The demon city (slot 10).
--
-- Three stacked structures, hit bottom-up in the order an upward shot meets
-- them: an armoured base to erode, a full-width shield band with one moving
-- gap, and the head behind it. The fight is therefore clear the base, read the
-- gap, then lead your shots through it -- which is exactly what the crank's
-- fine horizontal control is good for.

local pd <const> = playdate
local gfx <const> = pd.graphics

class("BossCity").extends(Boss)

--- Laser AABB against an axis-aligned rect. The shot is 2x10, so testing it as
--- a point would let it slip past a 12px band on some frames.
local function laser_in_rect(laser, x, y, w, h)
    return laser.x + LASER_HALF_W > x
       and laser.x - LASER_HALF_W < x + w
       and laser.y + LASER_HALF_H > y
       and laser.y - LASER_HALF_H < y + h
end

function BossCity:init(spec)
    BossCity.super.init(self, spec)

    self.x = SCREEN_WIDTH / 2
    self.y = BOSS_ENTRY_Y
    self.hover_y = BOSS_CITY_HOVER_Y

    self.attack_period = BOSS_CITY_ATTACK_PERIOD
    self.attack_grace = BOSS_CITY_ATTACK_GRACE
    self.telegraph_frames = BOSS_CITY_TELEGRAPH
    self.death_frames = BOSS_CITY_DEATH_FRAMES

    self.hp = BOSS_CITY_HP
    self.base_h = BOSS_CITY_BASE_H
    self.gap_x = 0
end

function BossCity:_update_hover()
    self.y = self.hover_y
        + math.sin(self.t / BOSS_CITY_BOB_PERIOD * 2 * math.pi) * BOSS_CITY_BOB_Y
end

function BossCity:_update_fight()
    self.gap_x = (self.gap_x + BOSS_CITY_GAP_SPEED) % SCREEN_WIDTH

    if self:_tick_attack() then
        self:_queue_shot("beam", self.x, self.y + BOSS_CITY_TOTAL_H)
    end

    self:_tick_escorts()
    self:_update_escort_orbits()
end

--- Escorts spiral outward below the city, then peel off to patrol low near the
--- player. Each has its own age, so the ring is a spiral rather than a rigid
--- formation.
function BossCity:_update_escort_orbits()
    local cy = self.y + BOSS_CITY_TOTAL_H / 2 + 19
    for i = #self.escorts, 1, -1 do
        local e = self.escorts[i]
        e.orbit_age += 1

        if e.orbit_age >= 200 and e.y > 60 then
            e:release(BOSS_CITY_START_ESCORT_Y)
        else
            local radius = math.min(18 + e.orbit_age * 1.5, 56)
            local angle = e.orbit_index * (2 * math.pi / 5)
                + self.t / BOSS_ESCORT_ORBIT_PERIOD * 2 * math.pi
            e.x = self.x + math.cos(angle) * radius
            e.y = cy + math.sin(angle) * radius * 0.6
        end
    end
end

--- The gap slides right and wraps. One modular distance rather than two
--- rectangles: the wrapped case then needs no second branch, which is where
--- this kind of code usually goes wrong.
--- @param x number
--- @return boolean
function BossCity:_in_gap(x)
    return (x - self.gap_x) % SCREEN_WIDTH < BOSS_CITY_GAP_W
end

--- Bottom-up: base, then band, then head. That is the order an upward shot
--- physically meets them, and also the intended fight order.
--- @param laser Laser
--- @return number, number|nil, number|nil
function BossCity:test_hit(laser)
    if not self:is_active() then return BOSS_HIT_NONE end

    local base_top = self.y + BOSS_CITY_BASE_TOP
    if self.base_h > 0 and laser_in_rect(laser, self.x - BOSS_CITY_BASE_HALF_W,
                                         base_top, BOSS_CITY_BASE_HALF_W * 2,
                                         self.base_h) then
        self.base_h = math.max(0, self.base_h - BOSS_CITY_BASE_SHAVE)
        return BOSS_HIT_DAMAGED, laser.x, base_top + self.base_h
    end

    local band_top = self.y + BOSS_CITY_BAND_TOP
    if laser_in_rect(laser, 0, band_top, SCREEN_WIDTH, BOSS_CITY_BAND_H) then
        if not self:_in_gap(laser.x) then
            -- No flash on the band itself. The block is a local event, and the
            -- controller's spark already marks the exact impact point; making
            -- the whole 400px barrier react would be both misleading and
            -- louder than landing an actual hit.
            return BOSS_HIT_BLOCKED, laser.x, band_top + BOSS_CITY_BAND_H
        end
        -- In the gap: fall through and let the shot reach the head.
    end

    local head_top = self.y + BOSS_CITY_HEAD_TOP
    if laser_in_rect(laser, self.x - BOSS_CITY_HEAD_HALF_W, head_top,
                     BOSS_CITY_HEAD_HALF_W * 2, BOSS_CITY_HEAD_H) then
        self.hp -= 1
        self.hurt = BOSS_HURT_FRAMES
        if self.hp <= 0 then self:begin_death() end
        return BOSS_HIT_DAMAGED, laser.x, head_top + BOSS_CITY_HEAD_H
    end

    return BOSS_HIT_NONE
end

function BossCity:_update_death()
    local elapsed = BOSS_CITY_DEATH_FRAMES - self.death_timer
    local front = elapsed * BOSS_CITY_WIPE_SPEED

    if front < SCREEN_WIDTH / 2 and elapsed % 5 == 0 then
        local y = self.y + math.random(0, BOSS_CITY_TOTAL_H)
        self:_queue_shot("burst", self.x - front, y)
        self:_queue_shot("burst", self.x + front, y)
    end
end

function BossCity:draw_back()
    if self.state == "descend" or self:_body_visible() then
        local flash = self.hurt > 0 or (self.hp <= 3 and (self.t // 2) % 2 == 0)
        if flash then gfx.setImageDrawMode(gfx.kDrawModeInverted) end
        ART.boss_city_body:drawAnchored(self.x, self.y, 0.5, 0)
        if flash then gfx.setImageDrawMode(gfx.kDrawModeCopy) end
    end
end

--- During the death wipe the body is erased outward from the centre; once the
--- front passes the screen edge there is nothing left to draw.
--- @return boolean
function BossCity:_body_visible()
    if self.state ~= "dying" then return true end
    local elapsed = BOSS_CITY_DEATH_FRAMES - self.death_timer
    return elapsed * BOSS_CITY_WIPE_SPEED < SCREEN_WIDTH / 2
end

function BossCity:draw_front()
    if not self:_body_visible() then return end

    self:_draw_band()

    if self.base_h > 0 then
        -- Clipped to the remaining height and anchored at its top, so the slab
        -- visibly erodes upward from the face the shots are hitting.
        local base_top = self.y + BOSS_CITY_BASE_TOP
        gfx.setClipRect(self.x - BOSS_CITY_BASE_HALF_W, base_top,
                        BOSS_CITY_BASE_HALF_W * 2, self.base_h)
        ART.boss_city_base:draw(self.x - BOSS_CITY_BASE_HALF_W, base_top)
        gfx.clearClipRect()
    end

    -- The death wipe: an expanding black rectangle. The background is a black
    -- starfield, so this literally erases the city -- one call a frame does the
    -- whole effect.
    if self.state == "dying" then
        local front = (BOSS_CITY_DEATH_FRAMES - self.death_timer) * BOSS_CITY_WIPE_SPEED
        gfx.setColor(gfx.kColorBlack)
        gfx.fillRect(self.x - front, self.y - 4, front * 2, BOSS_CITY_TOTAL_H + 8)
        gfx.setColor(gfx.kColorWhite)
    end
end

--- The band is baked at full width and clipped to the two runs either side of
--- the gap, so the wrap needs no second code path beyond splitting the runs.
function BossCity:_draw_band()
    local band_y = self.y + BOSS_CITY_BAND_TOP

    local right = self.gap_x + BOSS_CITY_GAP_W
    if right <= SCREEN_WIDTH then
        self:_band_run(0, self.gap_x, band_y)
        self:_band_run(right, SCREEN_WIDTH - right, band_y)
    else
        local wrapped = right - SCREEN_WIDTH
        self:_band_run(wrapped, self.gap_x - wrapped, band_y)
    end
end

function BossCity:_band_run(x, w, y)
    if w <= 0 then return end
    gfx.setClipRect(x, y, w, BOSS_CITY_BAND_H)
    ART.boss_city_band:draw(0, y)
    gfx.clearClipRect()
end
