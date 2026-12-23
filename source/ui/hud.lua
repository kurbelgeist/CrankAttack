-- Heads-up display: score, wave, lives and the rapid-fire streak.
-- Pure drawing, no state of its own.

local pd <const> = playdate
local gfx <const> = pd.graphics

Hud = {}

local PIP_R <const> = 3

--- @param game Game
function Hud.draw(game)
    gfx.setImageDrawMode(gfx.kDrawModeFillWhite)

    gfx.drawText(game.score, 6, 4)

    local wave_text = "WAVE " .. game.wave
    gfx.drawText(wave_text, SCREEN_WIDTH - gfx.getFont():getTextWidth(wave_text) - 6, 4)

    gfx.setImageDrawMode(gfx.kDrawModeCopy)

    -- Lives, as small ship marks. Capped so a long run cannot overflow the bar.
    for i = 1, math.min(game.lives, 8) do
        gfx.fillRect(6 + (i - 1) * 10, 24, 7, 3)
    end

    -- Rapid-fire progress. Showing the streak is a deliberate addition: the
    -- unlock is otherwise invisible, and a reward nobody notices earning is a
    -- reward that teaches nothing.
    local x = SCREEN_WIDTH - 6 - PIP_R
    for i = RAPID_STREAK_REQUIRED, 1, -1 do
        if game.rapid_fire or i <= game.streak then
            gfx.fillCircleAtPoint(x, 26, PIP_R)
        else
            gfx.drawCircleAtPoint(x, 26, PIP_R)
        end
        x -= PIP_R * 2 + 4
    end
end
