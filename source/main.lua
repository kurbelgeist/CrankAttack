import "CoreLibs/object"
import "CoreLibs/graphics"
import "CoreLibs/timer"

import "constants"
import "waves"
import "art"
import "sfx"
import "model/highscore"
import "ui/title"
import "ui/hud"
import "entities/ship"
import "entities/laser"
import "entities/bomb"
import "entities/enemy"
import "entities/explosion"
import "entities/beam"
import "entities/boss"
import "entities/boss_eye"
import "entities/boss_city"
import "game"

local pd <const> = playdate

pd.display.setRefreshRate(REFRESH_RATE)

local game = Game()

function pd.update()
    game:update()
    pd.timer.updateTimers()
end

-- Cranking inside the system menu piles up in getCrankChange(); discard it so
-- the ship does not lurch on resume.
function pd.gameWillResume()
    pd.getCrankChange()
end
pd.deviceDidUnlock = pd.gameWillResume   -- unlocking does not go through resume

local function keep() game.high_score:keep(game.score) end
pd.gameWillTerminate = keep
pd.deviceWillSleep = keep
