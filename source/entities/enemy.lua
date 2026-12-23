-- One kind-driven enemy class covering doubles, divers and pods.
--
-- The kinds differ almost entirely in numbers, so they are rows in ENEMY_KINDS
-- rather than subclasses; four classes would be mostly duplicated code and
-- would force type dispatch in the collision loop.
--
-- Movement is a decaying random walk around an anchor, not a sinusoid. That is
-- what makes these read as twitchy and unpredictable rather than mechanical,
-- and it is the single most characteristic thing about the enemies here.

local pd <const> = playdate
local gfx <const> = pd.graphics

class("Enemy").extends()

local FLAP_ORDER <const> = { 1, 2, 3, 2 }
local FLASH_FRAMES <const> = 3

--- @param kind table a row from ENEMY_KINDS
--- @param x number anchor x
--- @param y number anchor y
--- @param spec table current wave spec
--- @param spawn_delay number|nil frames to wait before warping in
function Enemy:init(kind, x, y, spec, spawn_delay)
    Enemy.super.init(self)

    self.kind = kind
    self.x = x
    self.y = y
    self.anchor_y = y
    self.radius = kind.radius
    self.half_w = kind.w / 2
    self.half_h = kind.h / 2

    self.vx = 0
    self.vy = 0
    self.reroll_x = 0
    self.reroll_y = 0

    self.max_speed = spec.max_speed
    self.splits = spec.splits and kind.splits_into ~= nil

    -- While manual, an outside owner writes x/y each frame -- boss escorts on
    -- their orbit, and later the formation levels. The enemy stays fully alive
    -- in every other respect: it animates, bombs, collides and dies normally,
    -- which is why this is a flag rather than a separate Escort class.
    self.manual = false
    self.dead = false
    -- Shadows the kind's limit so a boss can tighten its escorts without
    -- mutating the shared kind table.
    self.wander_limit_y = kind.wander_limit_y

    self.delay = spawn_delay or 0
    self.spawning = ENEMY_SPAWN_FRAMES
    self.age = 0
    self.flash = 0

    -- Burst state: how many bombs are still owed from the current volley.
    self.burst = 0
    self.burst_gap = 0
    self.burst_wait = 0

    -- Offset the flap so a row of enemies does not beat in lockstep, which
    -- looks mechanical. Formations deliberately override this back to zero.
    self.anim_timer = math.random(0, kind.anim_period - 1)
    self.anim_index = math.random(1, 4)
    self.anim_frame = FLAP_ORDER[self.anim_index]
end

--- Whether this enemy can currently be hit or do harm. False during the
--- warp-in, which is what makes the entrance readable instead of unfair.
--- @return boolean
function Enemy:is_active()
    return self.delay <= 0 and self.spawning <= 0
end

function Enemy:_animate()
    self.anim_timer += 1
    if self.anim_timer >= self.kind.anim_period then
        self.anim_timer = 0
        self.anim_index = self.anim_index % 4 + 1
        self.anim_frame = FLAP_ORDER[self.anim_index]
    end
end

--- Re-roll one axis of the random walk. Vertical speed is drawn near the
--- ceiling so descent stays purposeful; horizontal is drawn from a much wider
--- band so lateral movement is the unpredictable part.
function Enemy:_reroll()
    if self.reroll_y <= 0 then
        self.reroll_y = WANDER_REROLL_Y
        local lo = self.max_speed - 0.5
        local speed = (lo + math.random() * (self.max_speed - lo)) * SPEED_SCALE_Y
        -- Steer back toward the anchor row rather than picking a free direction,
        -- which is what keeps a kind inside its wander band.
        local limit = self.wander_limit_y
        self.vy = (self.y > self.anchor_y + limit) and -speed
            or (self.y < self.anchor_y - limit) and speed
            or (math.random() < 0.5 and -speed or speed)
    end

    if self.reroll_x <= 0 then
        self.reroll_x = WANDER_REROLL_X
        local hi = math.min(0.2 + self.max_speed, self.max_speed * 1.2)
        local speed = (0.2 + math.random() * (hi - 0.2)) * SPEED_SCALE_X
        self.vx = math.random() < 0.5 and -speed or speed
    end

    -- Soft guard rails: nudge back toward the middle rather than clamping, so
    -- the walk stays organic at the edges instead of sticking to them.
    if self.x < GUARD_LEFT_X then
        self.vx = math.abs(self.vx)
    elseif self.x > GUARD_RIGHT_X then
        self.vx = -math.abs(self.vx)
    end
    if self.y < GUARD_TOP_Y then
        self.vy = math.abs(self.vy)
    end
end

--- @return boolean false when the enemy should be culled
function Enemy:update()
    if self.delay > 0 then
        self.delay -= 1
        return true
    end

    if self.spawning > 0 then
        self.spawning -= 1
        self:_animate()
        return true
    end

    -- Someone else owns our position this frame; skip the wander but stay
    -- otherwise fully alive.
    if self.manual then
        self.age += 1
        if self.flash > 0 then self.flash -= 1 end
        self:_animate()
        return true
    end

    self.age += 1
    if self.flash > 0 then self.flash -= 1 end
    self:_animate()

    self.reroll_x -= 1
    self.reroll_y -= 1
    self:_reroll()

    self.x += self.vx
    self.y += self.vy
    self.vx *= WANDER_DECAY
    self.vy *= WANDER_DECAY

    -- Decayed to a standstill counts as expiry for the re-roll timers, so a
    -- stalled enemy picks a new direction immediately instead of drifting.
    if math.abs(self.vx) < 0.1 then self.reroll_x = 0 end
    if math.abs(self.vy) < 0.05 then self.reroll_y = 0 end

    self.x = math.max(self.half_w, math.min(SCREEN_WIDTH - self.half_w, self.x))

    return self.y < SCREEN_HEIGHT + 20
end

--- Roll for a bomb this frame. The controller enforces the global one-bomb-
--- per-frame limit and the on-screen cap; this only decides intent.
--- @return boolean
function Enemy:wants_to_bomb()
    if not self:is_active() or self.kind.burst_max <= 0 then return false end
    if self.age < 20 then return false end

    if self.burst > 0 then
        self.burst_gap -= 1
        if self.burst_gap <= 0 then
            self.burst -= 1
            self.burst_gap = 2
            if self.burst <= 0 then self.burst_wait = 33 end
            return true
        end
        return false
    end

    if self.burst_wait > 0 then
        self.burst_wait -= 1
        return false
    end

    -- A fresh volley is considered on a fixed cadence, not every frame, which
    -- is what keeps bombing feeling like bursts rather than a drizzle.
    if self.age % 17 == 0 and math.random() < 0.5 then
        self.burst = 1 + math.random(0, self.kind.burst_max - 1)
        self.burst_gap = 0
    end
    return false
end

function Enemy:hit()
    self.flash = FLASH_FRAMES
end

--- Hand control back to the enemy's own wander. The anchor row is set to where
--- the release happened, not to a spawn anchor it left long ago.
--- @param anchor_y number
function Enemy:release(anchor_y)
    self.manual = false
    self.anchor_y = anchor_y
    self.reroll_x = 0
    self.reroll_y = 0
end

--- Children to replace this enemy with, or nil if it simply dies.
--- The kind table names what it splits into and the diver names nothing, so
--- the recursion terminates structurally -- there is no depth counter to get
--- wrong and no way to produce an infinite split.
--- @param spec table current wave spec
--- @param count number how many children to produce
--- @return table|nil
function Enemy:split(spec, count)
    local child_key = self.kind.splits_into
    if not child_key or not self.splits then return nil end

    local child = ENEMY_KINDS[child_key]
    local out = {}
    for i = 1, count do
        -- Fan the children out around the parent so they diverge immediately
        -- instead of overlapping into a single indistinct blob.
        local spread = (i - (count + 1) / 2) * 18
        local e = Enemy(child, self.x + spread, self.y, spec, nil)
        e.spawning = 0
        e.vx = spread * 0.35
        out[#out + 1] = e
    end
    return out
end

function Enemy:draw()
    if self.delay > 0 then return end

    local art = ART[self.kind.name]

    if self.spawning > 0 then
        -- Warp-in: an expanding ring, so the arrival is visible before the
        -- enemy is solid enough to matter.
        local t = 1 - (self.spawning / ENEMY_SPAWN_FRAMES)
        gfx.drawCircleAtPoint(self.x, self.y, self.half_w * (1.6 - t * 0.6))
        return
    end

    if self.flash > 0 then
        gfx.setImageDrawMode(gfx.kDrawModeInverted)
    end
    art[self.anim_frame]:drawAnchored(self.x, self.y, 0.5, 0.5)
    if self.flash > 0 then
        gfx.setImageDrawMode(gfx.kDrawModeCopy)
    end
end
