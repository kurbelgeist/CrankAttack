-- The boss laser: a tall thin column that falls.
--
-- Kept out of Bomb because the bomb collision path is radius-only, and the
-- smallest circle containing a 4x44 column has radius 22 -- it would kill the
-- player from 20px to the side. Its own array and its own AABB test are
-- cheaper than either a wrong hitbox or a type test in the hot bomb loop.

local pd <const> = playdate
local gfx <const> = pd.graphics

class("Beam").extends()

function Beam:init(x, y)
    Beam.super.init(self)
    self.x = x
    self.y = y
end

--- @return boolean false once the beam has passed the ground line
function Beam:update()
    self.y += BEAM_SPEED
    return self.y < GROUND_Y + BEAM_H
end

--- Axis-aligned test against the ship. The ship's radius is used as a half-
--- extent, which slightly under-reports the corners -- deliberately generous,
--- since being clipped by a corner you cannot see reads as unfair.
--- @param ship Ship
--- @return boolean
function Beam:hits(ship)
    return math.abs(ship.x - self.x) < BEAM_HALF_W + ship.radius
        and ship.y + ship.radius > self.y
        and ship.y - ship.radius < self.y + BEAM_H
end

function Beam:draw()
    gfx.fillRect(self.x - BEAM_HALF_W, self.y, BEAM_HALF_W * 2, BEAM_H)
end
