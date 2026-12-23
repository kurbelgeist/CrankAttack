-- Player shot. Travels straight up until it hits something or leaves the top.
--
-- At 11 px/frame against hitboxes a fraction of that tall, a single end-of-frame
-- collision test would let shots tunnel through thin targets. The controller
-- therefore tests before moving and again after; this class only owns motion.

local pd <const> = playdate
local gfx <const> = pd.graphics

class("Laser").extends()

function Laser:init(x, y)
    Laser.super.init(self)
    self.x = x
    self.y = y
    self.radius = LASER_HALF_H
end

--- Move one frame.
--- @return boolean false once the shot has left the top of the screen, which
--- the controller reads as a miss for the rapid-fire streak
function Laser:update()
    self.y -= LASER_SPEED
    return self.y > -LASER_HALF_H
end

function Laser:draw()
    gfx.fillRect(self.x - LASER_HALF_W, self.y - LASER_HALF_H,
                 LASER_HALF_W * 2, LASER_HALF_H * 2)
end
