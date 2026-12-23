-- Enemy bomb. Falls straight, or on a fixed drift aimed at where the player
-- stood the instant it was dropped.
--
-- The drift is deliberately never recalculated. A bomb that tracked the ship
-- continuously would be unavoidable rather than interesting; aiming once turns
-- the mechanic into "read the drop and step off the line", which is a skill the
-- player can actually learn.

local pd <const> = playdate
local gfx <const> = pd.graphics

class("Bomb").extends()

--- @param x number
--- @param y number
--- @param aim_x number|nil player x to lead, or nil for a straight drop
function Bomb:init(x, y, aim_x)
    Bomb.super.init(self)
    self.x = x
    self.y = y
    self.radius = BOMB_RADIUS
    self.dx = 0
    self.dy = BOMB_SPEED
    self.gravity = 0
    self.dx_decay = 0

    if aim_x then
        local fall = SHIP_Y - y
        if fall > 1 then
            local drift = ((aim_x - x) / fall) * BOMB_SPEED
            -- Clamped, so a bomb released from the far side of the screen
            -- cannot reach the ship however well it was aimed.
            self.dx = math.max(-BOMB_MAX_DRIFT, math.min(BOMB_MAX_DRIFT, drift))
        end
    end
end

--- A lobbed grenade: thrown upward with gravity dragging it back down and its
--- sideways drift bleeding off. Same collision shape as an ordinary bomb, so it
--- costs the hot loop nothing to carry both.
--- @param x number
--- @param y number
--- @return Bomb
function Bomb.grenade(x, y)
    local b = Bomb(x, y, nil)
    b.dy = -2.5 - math.random() * 0.3
    b.dy_max = 4.5
    b.gravity = 0.095
    b.dx = (math.random() * 2 - 1) * 7.5
    b.dx_decay = 0.1125
    b.radius = 4
    return b
end

--- @return boolean false once the bomb has passed the ground line
function Bomb:update()
    if self.gravity > 0 then
        self.dy = math.min(self.dy_max, self.dy + self.gravity)
    end
    if self.dx_decay > 0 then
        -- Bleed toward zero from whichever side, without overshooting into a
        -- drift the other way.
        if self.dx > 0 then
            self.dx = math.max(0, self.dx - self.dx_decay)
        else
            self.dx = math.min(0, self.dx + self.dx_decay)
        end
    end

    self.x += self.dx
    self.y += self.dy
    -- A lobbed grenade starts by travelling upward, so it must not be culled
    -- for being above the ground line before it has come back down.
    return self.y < GROUND_Y
end

function Bomb:draw()
    gfx.fillRect(self.x - 1, self.y - 3, 2, 6)
end
