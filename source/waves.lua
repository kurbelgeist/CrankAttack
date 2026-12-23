-- Wave definitions.
--
-- Three independent axes drive difficulty, kept separate so any one can be
-- retuned without disturbing the others:
--   slot    -- position in a 10-level cycle; decides what kind of level it is
--   loop    -- how many cycles are complete; decides what hazards exist at all
--   formula -- monotone f(level) for the quantities that scale smoothly
--
-- Slots 1-8 are bird waves; 9 and 10 are bosses. Independently, every 13th
-- level is a formation level unless it is already a boss level (laid out and
-- driven by Game:_setup_formation / _update_formation).

Waves = {}

local CYCLE_LEN <const> = 10
local FORMATION_EVERY <const> = 13

BOSS_EYE = "eye"
BOSS_CITY = "city"

FORMATION_CIRCLE = "circle"
FORMATION_INVADERS = "invaders"

-- Anchor points for the three doubles that open a normal wave, converted from
-- the reference's 128x128 layout and spread across our wider playfield.
WAVE_ANCHORS = {
    { x = 100, y = 52 },
    { x = 200, y = 90 },
    { x = 300, y = 127 },
}

-- Spawn delays for those three, in frames at 50fps.
WAVE_SPAWN_DELAYS = { 17, 67, 117 }

--- Wander speed ceiling for a bird, in reference units per frame. Callers scale
--- it by SPEED_SCALE_X / SPEED_SCALE_Y at the point of use.
--- @param loop number
--- @return number
local function max_speed(loop)
    return 1.25 + 0.075 * loop
end

--- Score multiplier, climbing with the loop so that surviving deeper is worth
--- more per kill rather than only worth more in total.
--- @param loop number
--- @return number
function Waves.multiplier(loop)
    return math.min(1 + loop, 8)
end

--- Full description of a level. Called once per level transition, never per
--- frame; entities copy out the few fields they need rather than holding a
--- reference and dereferencing through it in a hot loop.
--- @param level number 1-based
--- @return table
function Waves.spec(level)
    local slot = 1 + (level - 1) % CYCLE_LEN
    local loop = (level - 1) // CYCLE_LEN

    local spec = {
        level = level,
        slot = slot,
        loop = loop,
        max_speed = max_speed(loop),
        multiplier = Waves.multiplier(loop),

        -- Rises 9 -> 14 and then stops.
        max_bombs = 9 + math.min(loop, 5),

        -- Doubles hold together for the first two slots of every cycle, which
        -- is what makes slots 1-2 the breather they are meant to be.
        splits = slot > 2,

        -- Reserve doubles queued behind the opening three.
        reserves = 3 + (slot > 1 and 1 or 0) + (loop > 0 and 1 or 0),

        -- Aimed bombs, not homing: the drift is fixed at spawn. Below this
        -- loop bombs fall dead straight.
        aimed_bombs = loop >= BOMB_AIM_LOOP,

        -- Pods need a completed cycle, and never appear on boss levels.
        pods_enabled = loop > 0,
    }

    if slot == 9 then
        spec.boss = BOSS_EYE
    elseif slot == 10 then
        spec.boss = BOSS_CITY
    elseif level % FORMATION_EVERY == 0 then
        -- The reference clamps every formation past the first to the circle,
        -- so its second formation is reachable exactly once in a whole game.
        -- We alternate instead, which is almost certainly what was intended.
        local n = level // FORMATION_EVERY
        spec.formation = (n % 2 == 1) and FORMATION_CIRCLE or FORMATION_INVADERS
    end

    spec.pods_enabled = spec.pods_enabled and spec.boss == nil

    if spec.boss then
        -- A boss level has no reserve pool: the clear test is the boss's own
        -- death, and a non-zero reserve count would leave it unclearable. The
        -- bomb cap also drops, because the boss's projectiles share it.
        spec.reserves = 0
        spec.max_bombs = 6 + math.min(loop, 4)
    end

    return spec
end

--- Whether a double on this level splits into four rather than two. The
--- reference ties this to a cosmetic skin that cycles every two levels; we key
--- it off the same cadence so the surprise still arrives on schedule.
--- @param level number
--- @return boolean
function Waves.splits_into_four(level)
    return (1 + ((level - 1) // 2) % 4) == 3
end
