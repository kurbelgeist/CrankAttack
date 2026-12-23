-- Sound effects: one pre-allocated synth per effect, dispatched by name.
-- No audio files anywhere, matching the sibling games -- CranKommand's synth
-- table is the pattern this follows.

local pd <const> = playdate
local snd <const> = pd.sound

Sfx = {}

local voices = {}

function Sfx.init()
    voices.fire = snd.synth.new(snd.kWaveSquare)
    voices.fire:setADSR(0, 0.05, 0, 0.05)

    voices.hit = snd.synth.new(snd.kWaveNoise)
    voices.hit:setADSR(0, 0.12, 0, 0.10)

    voices.split = snd.synth.new(snd.kWaveSawtooth)
    voices.split:setADSR(0, 0.10, 0, 0.10)

    voices.death = snd.synth.new(snd.kWaveSawtooth)
    voices.death:setADSR(0, 0.3, 0.2, 0.4)

    voices.rapid = snd.synth.new(snd.kWaveSquare)
    voices.rapid:setADSR(0, 0.08, 0.2, 0.15)

    voices.wave = snd.synth.new(snd.kWaveSquare)
    voices.wave:setADSR(0, 0.1, 0.3, 0.2)

    voices.bomb = snd.synth.new(snd.kWaveTriangle)
    voices.bomb:setADSR(0, 0.04, 0, 0.04)

    -- Deliberately a soft blip rather than the noise burst of "hit": a blocked
    -- shot has to sound like nothing happened.
    voices.deflect = snd.synth.new(snd.kWaveTriangle)
    voices.deflect:setADSR(0, 0.05, 0, 0.06)

    voices.beam = snd.synth.new(snd.kWaveSawtooth)
    voices.beam:setADSR(0, 0.15, 0.1, 0.2)

    voices.boss_die = snd.synth.new(snd.kWaveNoise)
    voices.boss_die:setADSR(0, 0.6, 0.4, 0.8)
end

--- @param name string one of fire, hit, split, death, rapid, wave, bomb
function Sfx.play(name)
    if name == "fire" then
        voices.fire:playNote(720, 0.25, 0.06)
    elseif name == "hit" then
        voices.hit:playNote(200, 0.4, 0.12)
    elseif name == "split" then
        voices.split:playNote(420, 0.3, 0.12)
    elseif name == "death" then
        voices.death:playNote(90, 0.5, 0.6)
    elseif name == "rapid" then
        voices.rapid:playNote(1180, 0.4, 0.25)
    elseif name == "wave" then
        voices.wave:playNote(600, 0.35, 0.3)
    elseif name == "bomb" then
        voices.bomb:playNote(150, 0.18, 0.05)
    elseif name == "deflect" then
        voices.deflect:playNote(120, 0.3, 0.07)
    elseif name == "beam" then
        voices.beam:playNote(320, 0.4, 0.35)
    elseif name == "boss_die" then
        voices.boss_die:playNote(70, 0.6, 1.0)
    end
end
