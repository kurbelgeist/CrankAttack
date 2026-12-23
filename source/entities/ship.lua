-- The player ship: horizontal movement from crank and d-pad, fire cooldown,
-- rapid-fire state, and post-death invulnerability.

local pd <const> = playdate
local gfx <const> = pd.graphics

class("Ship").extends()

function Ship:init()
    Ship.super.init(self)
    self.x = SCREEN_WIDTH / 2
    self.y = SHIP_Y
    self.radius = 8
    self.cooldown = 0
    self.invuln = 0
    self.rapid_fire = false
    self.dpad_speed = 0
    self.dpad_dir = 0
end

--- Advance one frame. Never culled, so the return value is always true; it
--- matches the entity contract the other update loops rely on.
--- @return boolean
function Ship:update()
    local dx = 0

    local dir = 0
    if pd.buttonIsPressed(pd.kButtonLeft) then
        dir = -1
    elseif pd.buttonIsPressed(pd.kButtonRight) then
        dir = 1
    end

    if dir == 0 then
        self.dpad_speed = 0
    else
        -- Reversing starts the ramp over, so a direction change is a nudge
        -- rather than a full-speed lurch the other way.
        if self.dpad_speed == 0 or dir ~= self.dpad_dir then
            self.dpad_speed = DPAD_SPEED_BASE
        else
            self.dpad_speed = math.min(DPAD_SPEED_MAX, self.dpad_speed + DPAD_ACCEL)
        end
        dx += dir * self.dpad_speed
    end
    self.dpad_dir = dir

    -- Crank contributes a delta, deliberately, not an absolute position.
    -- pd.getCrankPosition() would teleport the ship across the screen at the
    -- 359.99 -> 0 wrap, and being authoritative it would override the d-pad
    -- every frame. Two deltas simply sum, so neither input can win.
    -- getCrankChange() returns 0 while docked, so no docked case is needed.
    -- getCrankAcceleratedChange() is avoided on purpose: it breaks the
    -- one-revolution-equals-one-sweep mapping the player learns.
    dx += pd.getCrankChange() * CRANK_PX_PER_DEGREE

    self.x = math.max(SHIP_MIN_X, math.min(SHIP_MAX_X, self.x + dx))

    if self.cooldown > 0 then self.cooldown -= 1 end
    if self.invuln > 0 then self.invuln -= 1 end
    return true
end

--- Whether a shot may be fired this frame.
--- @param laser_count number lasers currently in flight
--- @return boolean
function Ship:can_fire(laser_count)
    if self.cooldown > 0 then return false end
    local limit = self.rapid_fire and RAPID_MAX_LASERS or NORMAL_MAX_LASERS
    return laser_count < limit
end

function Ship:on_fired()
    self.cooldown = self.rapid_fire and RAPID_FIRE_COOLDOWN or NORMAL_FIRE_COOLDOWN
end

--- Whether the ship is currently able to be hit.
--- @return boolean
function Ship:is_vulnerable()
    return self.invuln <= 0
end

function Ship:respawn()
    self.x = SCREEN_WIDTH / 2
    self.invuln = SHIP_INVULN_FRAMES
    self.cooldown = 0
    self.dpad_speed = 0
end

function Ship:draw()
    -- Blink through the invulnerability window so the state is legible without
    -- a HUD element. Skipping alternate 4-frame groups reads as a flicker at
    -- 50fps without being painful to look at.
    if self.invuln > 0 and (self.invuln // 4) % 2 == 0 then
        return
    end
    ART.ship:drawAnchored(self.x, self.y, 0.5, 0.5)
end
