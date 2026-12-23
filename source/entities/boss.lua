-- Shared boss scaffolding: the entry descent, the hover bob, the escort budget,
-- the attack clock and the death countdown.
--
-- Subclasses own everything that differs -- the hit model, the phases and the
-- art -- and are reached through the _update_fight / test_hit / draw hooks.
-- Like every other entity here a boss never touches the Game's arrays: it
-- queues shot descriptors and raises flags that the controller drains.

local pd <const> = playdate

class("Boss").extends()

--- @param spec table current wave spec
function Boss:init(spec)
    Boss.super.init(self)

    self.spec = spec
    self.t = 0
    self.state = "descend"
    self.hurt = 0
    self.invulnerable = true   -- until the descent finishes

    -- Escorts. The cap climbs with the loop, and the interval falls, so deeper
    -- loops field more of them and field them sooner.
    self.escort_cap = 5 + math.min(spec.loop, 5)
    self.escort_interval = 200 // self.escort_cap
    self.escort_timer = self.escort_interval
    self.escorts = {}
    self.wants_escort = false

    self.attack_timer = 0
    self.telegraph = 0
    self.freeze = 0
    self.death_timer = 0

    self._shots = {}
end

--- Whether the boss can currently be hit or act. False during the descent and
--- the death sequence, mirroring Enemy:is_active.
--- @return boolean
function Boss:is_active()
    return self.state ~= "descend" and self.state ~= "dying"
end

--- @return boolean false once the death sequence has finished and the boss
--- should be removed
function Boss:update()
    self.t += 1
    if self.hurt > 0 then self.hurt -= 1 end

    if self.state == "descend" then
        self:_update_descent()
        return true
    end

    if self.state == "dying" then
        self.death_timer -= 1
        self:_update_death()
        return self.death_timer > 0
    end

    -- A freeze holds the whole boss still while it fires: the pause is the
    -- tell, and removing it would make the attack unreadable.
    if self.freeze > 0 then
        self.freeze -= 1
    else
        self:_update_hover()
    end

    self:_update_fight()
    self:_prune_escorts()
    return true
end

function Boss:_update_descent()
    self.y += BOSS_DESCENT_SPEED
    if self.y >= self.hover_y then
        self.y = self.hover_y
        self.state = "fight"
        self.invulnerable = false
        self.attack_timer = self.attack_grace
    end
end

--- Tick the attack clock. Returns true on the frame the boss should fire, and
--- opens the telegraph window ahead of it so the shot is always announced.
--- @return boolean
function Boss:_tick_attack()
    self.attack_timer -= 1
    if self.attack_timer <= self.telegraph_frames and self.attack_timer > 0 then
        self.telegraph = self.attack_timer
    end
    if self.attack_timer <= 0 then
        self.attack_timer = self.attack_period
        self.telegraph = 0
        return true
    end
    return false
end

--- Tick the escort clock. Raises wants_escort; the controller decides whether
--- the field has room and confirms with took_escort.
function Boss:_tick_escorts()
    if #self.escorts >= self.escort_cap then return end
    self.escort_timer -= 1
    if self.escort_timer <= 0 then
        -- Re-arm regardless of whether the spawn succeeds, so a crowded field
        -- delays an escort rather than losing the budget or spinning on it.
        self.escort_timer = self.escort_interval
        self.wants_escort = true
    end
end

--- The controller managed to place an escort we asked for.
--- @param enemy Enemy
function Boss:took_escort(enemy)
    enemy.orbit_age = 0
    enemy.orbit_index = #self.escorts
    self.escorts[#self.escorts + 1] = enemy
end

--- Drop escorts that died or were released back to free flight.
function Boss:_prune_escorts()
    for i = #self.escorts, 1, -1 do
        local e = self.escorts[i]
        if e.dead or not e.manual then
            table.remove(self.escorts, i)
        end
    end
end

--- Queue a projectile for the controller to create.
--- @param kind string "beam" or "grenade"
--- @param x number
--- @param y number
function Boss:_queue_shot(kind, x, y)
    self._shots[#self._shots + 1] = { kind = kind, x = x, y = y }
end

--- Drain the queued shots. Mirrors Enemy:wants_to_bomb: the entity declares
--- intent, the controller enforces the caps.
--- @return table|nil
function Boss:take_shots()
    if #self._shots == 0 then return nil end
    local shots = self._shots
    self._shots = {}
    return shots
end

function Boss:begin_death()
    self.state = "dying"
    self.invulnerable = true
    self.death_timer = self.death_frames
    self.freeze = 0
end

-- Subclass contract. The base implementations are deliberately empty so a
-- partially-built boss still runs.
function Boss:_update_hover() end
function Boss:_update_fight() end
function Boss:_update_death() end
function Boss:draw_back() end
function Boss:draw_front() end

--- @param laser Laser
--- @return number, number|nil, number|nil BOSS_HIT_* and the impact point
function Boss:test_hit(laser)
    return BOSS_HIT_NONE
end
