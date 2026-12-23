-- Title and game-over screens: an attract mode of the game's own creatures
-- running silently behind the text.
--
-- The demons here are real Enemy instances, not bespoke drifters -- warp-in,
-- twitchy wander and wing flap all come from the gameplay code, so the title
-- shows the actual game rather than an imitation of it. Each carries a ttl;
-- on expiry it dies in a real Explosion and a replacement warps in, so the
-- screen continuously cycles the game's full visual vocabulary with no ship
-- and no HUD.

local pd <const> = playdate
local gfx <const> = pd.graphics

class("Title").extends()

local BLINK_PERIOD <const> = 30
local LOGO_SCALE <const> = 3

-- The attract band sits in the clear gap between the logo's baseline and the
-- text block. Doubles only: their tight wander_limit_y keeps them inside the
-- band, where a diver's wide vertical roam would walk through the text.
local ATTRACT_COUNT <const> = 4
local ATTRACT_BAND_TOP <const> = 102
local ATTRACT_BAND_H <const> = 36
local ATTRACT_TTL_MIN <const> = 300
local ATTRACT_TTL_MAX <const> = 600
local MAX_ATTRACT_EXPLOSIONS <const> = 3

function Title:init()
    Title.super.init(self)
    self.background = Art.build_background()
    self.blink_timer = 0
    self.blink_visible = true

    -- Wave-1 stats: the attract demons move exactly like the opening wave.
    self.spec = Waves.spec(1)

    self.actors = {}
    self.explosions = {}
    for i = 1, ATTRACT_COUNT do
        -- Staggered warp-ins so the screen builds up rather than popping in
        -- fully populated.
        self.actors[i] = self:_spawn_actor((i - 1) * 40)
    end
end

--- A fresh attract demon at a random anchor inside the band.
--- @param delay number frames before its warp-in begins
--- @return table {enemy, ttl}
function Title:_spawn_actor(delay)
    local x = math.random(GUARD_LEFT_X, GUARD_RIGHT_X)
    local y = ATTRACT_BAND_TOP + math.random(0, ATTRACT_BAND_H)
    return {
        enemy = Enemy(ENEMY_KINDS.double, x, y, self.spec, delay),
        ttl = math.random(ATTRACT_TTL_MIN, ATTRACT_TTL_MAX),
    }
end

function Title:update()
    self.blink_timer += 1
    if self.blink_timer >= BLINK_PERIOD then
        self.blink_timer = 0
        self.blink_visible = not self.blink_visible
    end

    for i = 1, ATTRACT_COUNT do
        local actor = self.actors[i]
        actor.enemy:update()

        -- The ttl only burns once the demon is actually on screen, so a
        -- warp-in is never cut short.
        if actor.enemy:is_active() then
            actor.ttl -= 1
            if actor.ttl <= 0 then
                if #self.explosions < MAX_ATTRACT_EXPLOSIONS then
                    self.explosions[#self.explosions + 1] =
                        Explosion(actor.enemy.x, actor.enemy.y, actor.enemy.half_w)
                end
                self.actors[i] = self:_spawn_actor(math.random(30, 90))
            end
        end
    end

    for i = #self.explosions, 1, -1 do
        if not self.explosions[i]:update() then
            table.remove(self.explosions, i)
        end
    end
end

function Title:draw_background()
    self.background:draw(0, 0)
end

function Title:_draw_attract()
    for i = 1, ATTRACT_COUNT do
        self.actors[i].enemy:draw()
    end
    for _, explosion in ipairs(self.explosions) do
        explosion:draw()
    end
end

--- Draw a baked text image scaled up and horizontally centred.
--- @param image playdate.graphics.image
--- @param y number top edge
local function draw_logo(image, y)
    local w, _ = image:getSize()
    image:drawScaled((SCREEN_WIDTH - w * LOGO_SCALE) // 2, y, LOGO_SCALE)
end

--- Centre text horizontally. Measures against the current font, so callers may
--- set a font first and it still lands centred.
--- @param text string
--- @param y number
local function draw_centered(text, y)
    local width = gfx.getFont():getTextWidth(text)
    gfx.drawText(text, (SCREEN_WIDTH - width) // 2, y)
end

--- @param high_score number
function Title:draw_title(high_score)
    self:draw_background()
    self:_draw_attract()

    -- The logo is baked already white, so it needs no draw mode of its own.
    draw_logo(ART.logo, 26)

    gfx.setImageDrawMode(gfx.kDrawModeFillWhite)
    draw_centered("High Score  " .. high_score, 166)
    if self.blink_visible then
        draw_centered("Press Ⓐ to Start", 190)
    end
    -- The controls are a footnote, not a headline: the hierarchy reads
    -- logo -> show -> score -> prompt, with the instructions at the edge.
    draw_centered("Move: crank / d-pad    Fire: Ⓐ", 222)
    gfx.setImageDrawMode(gfx.kDrawModeCopy)
end

--- @param score number
--- @param high_score number
--- @param is_record boolean
function Title:draw_game_over(score, high_score, is_record)
    self:draw_background()
    self:_draw_attract()

    draw_logo(ART.logo_over, 26)

    gfx.setImageDrawMode(gfx.kDrawModeFillWhite)
    draw_centered("Score  " .. score, 166)
    if is_record then
        draw_centered("NEW HIGH SCORE", 188)
    else
        draw_centered("Best  " .. high_score, 188)
    end
    if self.blink_visible then
        draw_centered("Press Ⓐ to Continue", 216)
    end
    gfx.setImageDrawMode(gfx.kDrawModeCopy)
end
