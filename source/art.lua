-- Sprite baking. Every recurring sprite is drawn once at boot into a
-- gfx.image and blitted thereafter, because the per-frame cost that matters on
-- Playdate is the number of Lua->C crossings, not the number of pixels.
-- A creature built from a dozen primitives costs a dozen crossings every frame;
-- baked, it costs one image:draw().
--
-- Nothing here is a binary asset -- it is the same vector code the sibling
-- games write, just run once into an image instead of 50 times a second into
-- the framebuffer.

local pd <const> = playdate
local gfx <const> = pd.graphics

-- Art is the module; ART holds the baked images, kept flat so the draw path
-- indexes it directly instead of walking a namespace every frame.
Art = {}
ART = {}

--- Draw into a fresh image and return it.
--- gfx.image.new defaults its background to kColorClear, so untouched pixels
--- stay transparent and the mask comes for free.
--- @param w number image width
--- @param h number image height
--- @param draw_fn function called with (cx, cy), the image centre
--- @return playdate.graphics.image
local function bake(w, h, draw_fn)
    local img = gfx.image.new(w, h)
    gfx.pushContext(img)
    gfx.setColor(gfx.kColorWhite)
    draw_fn(w / 2, h / 2)
    gfx.popContext()
    return img
end

--- The player ship: a blocky arrowhead with a raised cannon.
local function draw_ship(cx, cy)
    gfx.fillRect(cx - 10, cy + 2, 20, 5)
    gfx.fillRect(cx - 6, cy - 2, 12, 4)
    gfx.fillRect(cx - 2, cy - 7, 4, 5)
end

--- The double: a broad winged body whose wingtips rise and fall with the flap.
--- @param flap number 1 (up) to 3 (down)
local function draw_double(cx, cy, flap)
    local tip = ({ -8, -1, 6 })[flap]

    gfx.fillTriangle(cx - 4, cy - 3, cx - 13, cy + tip, cx - 4, cy + 5)
    gfx.fillTriangle(cx + 4, cy - 3, cx + 13, cy + tip, cx + 4, cy + 5)
    gfx.fillEllipseInRect(cx - 6, cy - 7, 12, 15)

    -- Eyes punched back out in black. Free: this happens once, at boot.
    gfx.setColor(gfx.kColorBlack)
    gfx.fillRect(cx - 4, cy - 4, 2, 3)
    gfx.fillRect(cx + 2, cy - 4, 2, 3)
    gfx.setColor(gfx.kColorWhite)
end

--- The diver: deliberately a narrower, pointier silhouette than the double.
--- Telling the two apart at a glance is a gameplay requirement, not a cosmetic
--- one -- only divers advance the rapid-fire streak.
local function draw_diver(cx, cy, flap)
    local tip = ({ -5, -1, 3 })[flap]

    gfx.fillTriangle(cx - 2, cy - 2, cx - 7, cy + tip, cx - 2, cy + 3)
    gfx.fillTriangle(cx + 2, cy - 2, cx + 7, cy + tip, cx + 2, cy + 3)
    gfx.fillRect(cx - 2, cy - 5, 4, 9)
    gfx.fillTriangle(cx - 3, cy + 3, cx + 3, cy + 3, cx, cy + 7)
end

--- The pod: a segmented shell that pulses between two frames.
local function draw_pod(cx, cy, frame)
    local r = frame == 1 and 8 or 9
    gfx.fillCircleAtPoint(cx, cy, r)
    gfx.setColor(gfx.kColorBlack)
    gfx.drawLine(cx - r, cy - 2, cx + r, cy - 2)
    gfx.drawLine(cx - r, cy + 2, cx + r, cy + 2)
    gfx.setColor(gfx.kColorWhite)
end

--- Bake a string into a tightly-fitting image so it can be blitted or scaled.
--- Playdate's system font is small and there is no large one in this project;
--- baking once and drawing scaled gives a chunky 1-bit logo without shipping a
--- font file, which keeps the "no binary assets" character of the codebase.
--- @param text string
--- @return playdate.graphics.image
local function bake_text(text)
    local font = gfx.getSystemFont()
    local img = gfx.image.new(font:getTextWidth(text), font:getHeight())
    gfx.pushContext(img)
    gfx.setImageDrawMode(gfx.kDrawModeFillWhite)
    gfx.drawText(text, 0, 0)
    gfx.setImageDrawMode(gfx.kDrawModeCopy)
    gfx.popContext()
    return img
end

--- The eye alien's hull: a solid saucer with a raised dome. Kept solid rather
--- than hollowed out, so the ring of eyes reads as mounted on a body instead of
--- floating around a hole.
local function draw_eye_hull(cx, cy)
    gfx.fillEllipseInRect(cx - 46, cy - 26, 92, 52)
    gfx.fillEllipseInRect(cx - 26, cy - 42, 52, 34)
    gfx.setColor(gfx.kColorBlack)
    -- A seam and a row of vents, so the hull has some surface without becoming
    -- a competing shape.
    gfx.drawLine(cx - 42, cy, cx + 42, cy)
    for a = -2, 2 do
        gfx.fillRect(cx + a * 12 - 2, cy + 8, 4, 5)
    end
    gfx.setColor(gfx.kColorWhite)
end

--- One eye: a white disc with a black rim, so overlapping eyes on the ring stay
--- individually readable, and a pupil that *grows* as the eye takes damage --
--- a healthy eye is alert and small-pupilled, a hurt one is blown wide open.
--- The disc itself never changes size, so the hitbox is constant and hitting
--- them stays fair.
local function draw_eye(cx, cy, r, hp, max_hp)
    gfx.fillCircleAtPoint(cx, cy, r)
    gfx.setColor(gfx.kColorBlack)
    gfx.drawCircleAtPoint(cx, cy, r)
    gfx.fillCircleAtPoint(cx, cy, r * (0.28 + 0.30 * (1 - hp / max_hp)))
    gfx.setColor(gfx.kColorWhite)
end

--- The demon city: one enormous horned skull, flanked by a low skyline.
---
--- The skull spans the head hitbox exactly (BOSS_CITY_HEAD_HALF_W either side
--- of centre), because the player has to be able to see what they are aiming
--- at -- an invisible weak point is the difference between a puzzle and a
--- guess. The horns and skyline reach further out than the hitbox does, which
--- is what makes the creature feel bigger than its target.
local function draw_city_body(cx, cy)
    local hw = BOSS_CITY_HEAD_HALF_W
    local top = cy + BOSS_CITY_HEAD_TOP
    local left = cx - BOSS_CITY_BODY_W / 2

    -- Flanking skyline, outboard of the skull and kept low so it frames the
    -- face rather than competing with it.
    local heights = { 9, 15, 11, 19, 13 }
    for i, h in ipairs(heights) do
        local x = 14 + (i - 1) * 15
        gfx.fillRect(left + x, cy + (56 - h), 11, h)
        gfx.fillRect(cx + hw + x - 8, cy + (56 - h), 11, h)
    end
    gfx.fillRect(left, cy + 48, BOSS_CITY_BODY_W, 8)

    -- Horns: tall, angled outward, rising well above the skull. The most
    -- recognisable part of the silhouette.
    gfx.fillTriangle(cx - hw + 6, top + 26, cx - hw + 30, top + 12, cx - hw - 4, top - 4)
    gfx.fillTriangle(cx + hw - 6, top + 26, cx + hw - 30, top + 12, cx + hw + 4, top - 4)

    -- The skull: a broad wedge, wider at the brow than at the jaw.
    gfx.fillTriangle(cx - hw, top + 12, cx + hw, top + 12, cx, top + 4)
    gfx.fillRect(cx - hw, top + 12, hw * 2, 26)
    gfx.fillTriangle(cx - hw, top + 38, cx + hw, top + 38, cx, top + 50)
    gfx.fillRect(cx - hw + 16, top + 38, hw * 2 - 32, 10)

    -- Eyes: heavy angled slashes under a brow ridge, set high and wide.
    gfx.setColor(gfx.kColorBlack)
    gfx.fillTriangle(cx - 62, top + 17, cx - 16, top + 22, cx - 60, top + 30)
    gfx.fillTriangle(cx + 62, top + 17, cx + 16, top + 22, cx + 60, top + 30)

    -- The maw: a wide dark band with teeth hanging into it, reading as both a
    -- mouth and a colonnade.
    gfx.fillRect(cx - 52, top + 34, 104, 12)
    gfx.setColor(gfx.kColorWhite)
    for i = 0, 7 do
        gfx.fillRect(cx - 48 + i * 13, top + 34, 5, 8)
    end
end

--- The shield band: a dithered energy field between two solid rails. Dither
--- rather than a solid bar so it reads as a field you might pass through, which
--- is exactly what the gap invites you to try.
local function draw_city_band(_, _)
    local h = BOSS_CITY_BAND_H
    gfx.setDitherPattern(0.45, gfx.image.kDitherTypeBayer4x4)
    gfx.fillRect(0, 0, SCREEN_WIDTH, h)
    gfx.setColor(gfx.kColorWhite)
    gfx.fillRect(0, 0, SCREEN_WIDTH, 2)
    gfx.fillRect(0, h - 2, SCREEN_WIDTH, 2)
end

--- The armour slab: solid plate with a black seam, so it reads as hard cover
--- against the band's translucent field.
local function draw_city_base(_, _)
    local w = BOSS_CITY_BASE_HALF_W * 2
    gfx.fillRect(0, 0, w, BOSS_CITY_BASE_H)
    gfx.setColor(gfx.kColorBlack)
    gfx.fillRect(0, 4, w, 1)
    for x = 8, w - 8, 20 do
        gfx.fillRect(x, 8, 6, 4)
    end
    gfx.setColor(gfx.kColorWhite)
end

--- Starfield. Baked once per game rather than scattered as ~50 one-pixel
--- fillRects every frame, and it replaces gfx.clear() as well: 50 calls -> 1.
--- @return playdate.graphics.image
function Art.build_background()
    local img = gfx.image.new(SCREEN_WIDTH, SCREEN_HEIGHT, gfx.kColorBlack)
    gfx.pushContext(img)
    gfx.setColor(gfx.kColorWhite)
    for _ = 1, 48 do
        gfx.fillRect(math.random(0, SCREEN_WIDTH - 1), math.random(0, SCREEN_HEIGHT - 1), 1, 1)
    end
    gfx.popContext()
    return img
end

--- Bake everything that does not change between games. Called once at boot.
function Art.build()
    ART.ship = bake(SHIP_HALF_W * 2 + 2, SHIP_HALF_H * 2 + 2, draw_ship)
    ART.logo = bake_text("CRANKATTACK")
    ART.logo_over = bake_text("GAME OVER")

    local double = ENEMY_KINDS.double
    local diver = ENEMY_KINDS.diver
    local pod = ENEMY_KINDS.pod

    ART.double = {}
    ART.diver = {}
    ART.pod = {}

    for frame = 1, 3 do
        ART.double[frame] = bake(double.w, double.h, function(cx, cy)
            draw_double(cx, cy, frame)
        end)
        ART.diver[frame] = bake(diver.w, diver.h, function(cx, cy)
            draw_diver(cx, cy, frame)
        end)
    end

    -- Pods only ever show two frames; index 3 aliases frame 1 so the shared
    -- flap lookup can index every kind without a special case.
    for frame = 1, 3 do
        ART.pod[frame] = bake(pod.w, pod.h, function(cx, cy)
            draw_pod(cx, cy, frame == 2 and 2 or 1)
        end)
    end

    -- Bosses. The band and base are baked at full size and drawn through clip
    -- rects: their visible extent changes every frame, but that is a clip, not
    -- a redraw, so one blit still covers it.
    ART.boss_eye_hull = bake(BOSS_EYE_HULL_W, BOSS_EYE_HULL_H, draw_eye_hull)

    -- Twelve small images -- six sizes at up to two HP -- reduce the ring from
    -- 11 blits plus 22 primitives down to 11 blits. Memory is cheap here;
    -- Lua->C crossings are not.
    ART.boss_eye = {}
    for size = 1, 6 do
        local r = BOSS_EYE_RADII[size]
        local max_hp = BOSS_EYE_HP[size]
        ART.boss_eye[size] = {}
        for hp = 1, max_hp do
            ART.boss_eye[size][hp] = bake(r * 2 + 4, r * 2 + 4, function(cx, cy)
                draw_eye(cx, cy, r, hp, max_hp)
            end)
        end
    end

    -- The phase-2 eye's pupil tracks a regenerating float, so only its white is
    -- baked and the pupil is drawn over it.
    ART.boss_eye_final = bake(36, 36, function(cx, cy)
        gfx.fillCircleAtPoint(cx, cy, 16)
        gfx.setColor(gfx.kColorBlack)
        gfx.drawCircleAtPoint(cx, cy, 16)
        gfx.setColor(gfx.kColorWhite)
    end)

    ART.boss_city_body = bake(BOSS_CITY_BODY_W, BOSS_CITY_BODY_H, function(cx, _)
        draw_city_body(cx, 0)
    end)
    ART.boss_city_band = bake(SCREEN_WIDTH, BOSS_CITY_BAND_H, draw_city_band)
    ART.boss_city_base = bake(BOSS_CITY_BASE_HALF_W * 2, BOSS_CITY_BASE_H, draw_city_base)
end
