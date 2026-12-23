-- Shared constants for CrankAttack.
-- Screen is 400x240, 1-bit. Globals by convention, as in KranKross's constants.lua.

SCREEN_WIDTH = 400
SCREEN_HEIGHT = 240

REFRESH_RATE = 50

-- The reference game ran 128x128 at 60fps. We use the full 400x240 rather than
-- a 240-wide letterboxed playfield: the extra width is what makes a full crank
-- revolution worth sweeping, and dodging room is the whole point of the input.
-- Positions scale per-axis; sprites scale uniformly so nothing is stretched.
-- Per-frame speeds also carry a 60/50 factor, folded in here.
SPEED_SCALE_X = (SCREEN_WIDTH / 128) * (60 / REFRESH_RATE)   -- 3.75
SPEED_SCALE_Y = (SCREEN_HEIGHT / 128) * (60 / REFRESH_RATE)  -- 2.25

-- Ship geometry. The ship sits just above the bottom edge; bombs that reach
-- GROUND_Y have missed and are culled.
SHIP_Y = 214
SHIP_HALF_W = 10
SHIP_HALF_H = 7
SHIP_MIN_X = SHIP_HALF_W + 2
SHIP_MAX_X = SCREEN_WIDTH - SHIP_HALF_W - 2
SHIP_RADIUS = 8
GROUND_Y = 232

-- One full crank revolution sweeps the playfield exactly once. Players form an
-- intuition for that mapping in seconds, and it is the reason the crank is the
-- primary input rather than a gimmick.
CRANK_PX_PER_DEGREE = (SHIP_MAX_X - SHIP_MIN_X) / 360

-- D-pad fallback. A tap nudges at the base speed; holding ramps to the max, so
-- fine positioning and full-width dashes are both available without the crank.
-- The reference moved a flat 1 px/frame, which scales to 3.75 here; the ramp
-- straddles that rather than matching it, because a flat rate feels inert
-- alongside the crank.
DPAD_SPEED_BASE = 2.2
DPAD_SPEED_MAX = 6.0
DPAD_ACCEL = 0.35

-- Firing. One bullet in flight is the Demon Attack rule; it is also what makes
-- the rapid-fire streak unambiguous (see Game:_note_hit).
NORMAL_MAX_LASERS = 1
RAPID_MAX_LASERS = 4
NORMAL_FIRE_COOLDOWN = 8
RAPID_FIRE_COOLDOWN = 4
LASER_SPEED = 11
LASER_HALF_W = 1
LASER_HALF_H = 5

-- Divers killed back-to-back to earn rapid fire. Hitting a double breaks the
-- streak; pods do not.
RAPID_STREAK_REQUIRED = 3

-- Bombs
BOMB_SPEED = 3.6
BOMB_RADIUS = 3
BOMB_AIM_LOOP = 2          -- from this loop on, bombs are aimed at spawn
BOMB_MAX_DRIFT = 1.125     -- aimed drift is clamped, so far-side bombs cannot reach

-- Entity caps. Checked at spawn, never exceeded, so the per-frame cost has a
-- hard ceiling regardless of how badly a wave goes.
MAX_ENEMIES = 24
MAX_EXPLOSIONS = 8

-- Enemy wander model. The reference birds do not weave on a sinusoid; they
-- random-walk around an anchor with decaying velocity and periodic re-rolls,
-- which is what gives them their twitchy, unpredictable feel.
WANDER_DECAY = 0.94        -- 0.95/frame at 60fps
WANDER_REROLL_Y = 17       -- 20 frames at 60fps
WANDER_REROLL_X = 50       -- 60 frames at 60fps
GUARD_LEFT_X = 75
GUARD_RIGHT_X = 325
GUARD_TOP_Y = 15

ENEMY_SPAWN_FRAMES = 25    -- warp-in; harmless and invulnerable throughout

-- Enemy roster. The reference has exactly two bird types plus pods; every other
-- creature is a reskin of the double. Splitting is expressed as data: a kind
-- names what it splits into, and the diver names nothing, so the recursion
-- terminates structurally rather than by a depth counter.
ENEMY_KINDS = {
    double = {
        name = "double",
        w = 28, h = 24, radius = 13,
        points = 25,
        wander_limit_y = 4,
        burst_max = 8,
        splits_into = "diver",
        anim_period = 7, frames = 4,
    },
    diver = {
        name = "diver",
        w = 14, h = 14, radius = 7,
        points = 50,
        wander_limit_y = 37,
        burst_max = 4,
        splits_into = nil,
        anim_period = 4, frames = 4,
        -- The only enemy that advances the rapid-fire streak.
        counts_for_streak = true,
    },
    pod = {
        name = "pod",
        w = 20, h = 20, radius = 9,
        points = 150,
        wander_limit_y = 0,
        burst_max = 0,
        splits_into = nil,
        anim_period = 10, frames = 2,
    },
}

-- Scoring. The reference scores 1 per bird and 100 per boss, which makes the
-- high score a survival timer rather than a skill signal, so these are ours.
-- Divers are worth more than doubles because they are harder and because they
-- are what feeds rapid fire.
SCORE_WAVE_CLEAR = 100
SCORE_BOSS = 1000

-- Lives. Level-based rather than score-based, as in the reference.
STARTING_LIVES = 3
BONUS_LIFE_EVERY_LEVELS = 3

-- No enemy bomb spawns for this long after a state reset. The reference has no
-- true invulnerability; this bomb blackout is the practical respawn grace.
BOMB_BLACKOUT_FRAMES = 50
SHIP_INVULN_FRAMES = 50

STATE_START = "start"
STATE_WAVE_INTRO = "waveIntro"
STATE_PLAYING = "playing"
STATE_WAVE_BONUS = "waveBonus"
STATE_GAME_OVER = "gameOver"

WAVE_INTRO_FRAMES = 75
WAVE_BONUS_FRAMES = 75

SAVE_KEY = "crankattack"

-- ------------------------------------------------------------------ bosses
--
-- Slots 9 and 10 of every cycle are bosses. Geometry follows one rule:
-- positions scale per-axis from the 128x128 reference, anything that must stay
-- a circle scales uniformly, and horizontal structures scale by the x factor so
-- they still span our wider screen.

-- Three outcomes rather than a boolean, because "blocked" has to consume a shot
-- without rewarding it -- that distinction is the entire shield mechanic.
BOSS_HIT_NONE = 0
BOSS_HIT_BLOCKED = 1
BOSS_HIT_DAMAGED = 2

BOSS_ENTRY_Y = -150
BOSS_DESCENT_SPEED = 2.25
BOSS_HURT_FRAMES = 4
BOSS_DEFLECT_FRAMES = 8
BOSS_DEATH_INVULN = 120

MAX_BEAMS = 3
-- Grenades are exempt from the ordinary bomb cap, as in the reference, but a
-- headroom constant is the honest version of "exempt" -- unbounded would be a
-- frame-budget hole.
BOSS_BOMB_HEADROOM = 4

BOSS_ESCORT_ORBIT_PERIOD = 167
ESCORT_WANDER_LIMIT_Y = 12

-- Eye alien (slot 9)
BOSS_EYE_COUNT = 11
BOSS_EYE_HOVER_Y = 84
BOSS_EYE_BOB_Y = 26
BOSS_EYE_BOB_Y_PERIOD = 125
BOSS_EYE_HOME_X = 200
BOSS_EYE_BOB_X = 75
BOSS_EYE_BOB_X_PERIOD = 200
BOSS_EYE_HULL_W = 124
BOSS_EYE_HULL_H = 116
BOSS_EYE_ORBIT = 38
BOSS_EYE_ORBIT_INNER = 15
BOSS_EYE_RADII = { 11, 12, 13, 14, 15, 16 }
-- Indexed (i-1)%6+1 across 11 eyes this sums to exactly 18 hits. Storing HP as
-- an integer and deriving the pupil from it beats the reference's shrinking
-- float radius, which loses two hits to rounding once the radii are integers.
BOSS_EYE_HP = { 1, 1, 2, 2, 2, 2 }
BOSS_EYE_SPIN = 0.0151
BOSS_EYE_SPIN_FAST = 0.0754
BOSS_EYE_ATTACK_PERIOD = 150
BOSS_EYE_ATTACK_GRACE = 100
BOSS_EYE_FREEZE = 25
BOSS_EYE_CONVERGE_SPEED = 0.47
BOSS_EYE_FINAL_HP = 3
BOSS_EYE_REGEN = 0.006
BOSS_EYE_DEATH_FRAMES = 75

-- Demon city (slot 10). All offsets are from self.y, the top of the city.
BOSS_CITY_HOVER_Y = 26
BOSS_CITY_BOB_Y = 6
BOSS_CITY_BOB_PERIOD = 200
BOSS_CITY_BODY_W = 340
BOSS_CITY_BODY_H = 56
BOSS_CITY_HEAD_TOP = 4
BOSS_CITY_HEAD_H = 50
BOSS_CITY_HEAD_HALF_W = 75
BOSS_CITY_HP = 10
BOSS_CITY_BAND_TOP = 54
-- INVARIANT: must stay above LASER_SPEED (11), or a shot can step over the
-- shield between two frames on some alignments and the boss is cheesable.
BOSS_CITY_BAND_H = 12
-- Width and slide speed are both x-scaled, which is what preserves the
-- reference's 0.53s window at a given x. Uniform-scaling the width while the
-- speed is x-scaled would halve the window into a much meaner game.
BOSS_CITY_GAP_W = 44
BOSS_CITY_GAP_SPEED = 1.875
BOSS_CITY_BASE_TOP = 66
BOSS_CITY_BASE_H = 16
BOSS_CITY_BASE_HALF_W = 175
BOSS_CITY_BASE_SHAVE = 2
BOSS_CITY_TOTAL_H = 82
BOSS_CITY_ATTACK_PERIOD = 150
BOSS_CITY_ATTACK_GRACE = 100
BOSS_CITY_TELEGRAPH = 24
BOSS_CITY_WIPE_SPEED = 3.8
BOSS_CITY_DEATH_FRAMES = 107
BOSS_CITY_START_ESCORTS = { 100, 200, 300 }
BOSS_CITY_START_ESCORT_Y = 150

BEAM_HALF_W = 2
BEAM_H = 44
BEAM_SPEED = 3.6

-- Set true to overlay sim/draw milliseconds and entity counts. The Simulator is
-- far faster than the hardware, so these numbers only mean something on device.
DEBUG_PERF = false

-- Set to a wave number to skip straight to it. Reaching wave 21 by playing
-- takes far too long to iterate on the loop-escalation behaviour.
DEBUG_START_WAVE = nil
