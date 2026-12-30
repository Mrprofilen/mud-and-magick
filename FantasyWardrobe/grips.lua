-- =========================================================
-- FANTASY WARDROBE: GRIPS
-- How each kind of weapon is held, pose by pose. The top part is data: edit it freely.
--
-- A hold says where the weapon is. The hands go onto it and the elbows follow by themselves.
-- Positions are sprite pixels from the middle of the soldier's picture (he faces down, +y; the
-- game shows him at half size). Angles are degrees: 0 points ahead (down), 90 to the picture's
-- left, -90 to its right. His main hand is the one on the picture's left.
--
--   at, angle   where the weapon's grip point is and which way it points
--   hand        "main" (default) or "off": the hand at the grip point
--   other       the other hand: a number = also on the shaft, that far ahead of the grip point
--               (behind it if negative); { x, y } = off the weapon, there; "rest" = hanging at his side
--   open        true: the free hand is open (casting), not a fist
--   body        turn of the shoulders: + takes the main shoulder back, - brings it forward
--   picture     "top" (default) or "side": which of the weapon's two pictures
--   with_shield what changes when he carries a shield, instead of G.shield below
--   stock       keep the game's own arms for this state, and only place the weapon
-- =========================================================
local G = {}

-- Lying down and ducking: the game's arms, the weapon beside him.
local function lying(t)
    t.proneAim = { stock = true, at = { 8.5, 57 }, angle = 0 }
    t.pinned = { stock = true, at = { -31, 30 }, angle = 8 }
    t.pinCover = { stock = true, at = { -27, 9 }, angle = 20 }
    return t
end

G.grips = {
    one_hand = lying({
        idle    = { at = { -21, 17 }, angle = 14, other = "rest" },
        aim     = { at = { -17, 24 }, angle = -14, other = { 21, 10 }, body = -14 },
        attack1 = { at = { -36, -4 }, angle = 128, other = { 17, 20 }, body = 26 },
        attack2 = { at = { -25, 25 }, angle = 34, other = { 23, 6 }, body = -12 },
        attack3 = { at = { 3, 30 }, angle = -62, other = { 25, -2 }, body = -34 },
        parry   = { at = { -19, 24 }, angle = -78, other = { 20, 14 }, body = -8 },
    }),
    two_hand = lying({
        idle    = { at = { -10, 23 }, angle = 40, other = -11 },
        aim     = { at = { -8, 25 }, angle = 8, other = -12 },
        attack1 = { at = { -30, 2 }, angle = 135, other = -12, body = 30 },
        attack2 = { at = { -12, 29 }, angle = 30, other = -12, body = -6 },
        attack3 = { at = { 14, 24 }, angle = -66, other = -12, body = -30 },
        parry   = { at = { -14, 25 }, angle = -84, other = -12 },
    }),
    spear = lying({
        idle    = { at = { -19, 11 }, angle = -38, other = 27 },
        aim     = { at = { -20, 3 }, angle = -14, other = 29, body = 24 },
        attack1 = { at = { -25, -8 }, angle = -14, other = 31, body = 34 },
        attack2 = { at = { -12, 24 }, angle = -4, other = 16, body = -16 },
        attack3 = { at = { -14, 18 }, angle = -7, other = 19, body = -4 },
        parry   = { at = { -19, 21 }, angle = -84, other = 33 },
    }),
    -- held low at his side; made for a shield, but works without one
    spear_one_hand = lying({
        idle    = { at = { -23, 12 }, angle = 8, other = "rest" },
        aim     = { at = { -22, 12 }, angle = -7, other = { 21, 12 }, body = 8, with_shield = { shield = { 17, 22, -4 } } },
        attack1 = { at = { -27, -5 }, angle = -7, other = { 17, 20 }, body = 28 },
        attack2 = { at = { -12, 30 }, angle = -2, other = { 23, 4 }, body = -24 },
        attack3 = { at = { -17, 22 }, angle = -5, other = { 23, 8 }, body = -10, with_shield = { shield = { 22, 14, -20 } } },
        parry   = { at = { -18, 22 }, angle = -70, other = { 20, 12 }, with_shield = { shield = { 7, 27, 0 }, at = { -26, 8 }, angle = -4, body = 16 } },
    }),
    staff = lying({
        idle    = { at = { -23, 13 }, angle = 16, other = "rest" },
        aim     = { at = { -19, 22 }, angle = -12, other = { 17, 25 }, open = true },
        fire    = { at = { -13, 30 }, angle = -10, other = { 21, 19 }, open = true, body = -18 },
        reload  = { at = { -13, 22 }, angle = -78, other = 26 },
        attack1 = { at = { -27, 1 }, angle = 128, other = -13, body = 28 },
        attack2 = { at = { -13, 26 }, angle = 28, other = -14, body = -6 },
        attack3 = { at = { 11, 24 }, angle = -62, other = -14, body = -28 },
        attack4 = { at = { -11, 24 }, angle = 20, other = -13 },
        parry   = { at = { -17, 22 }, angle = -84, other = 31 },
    }),
    wand = lying({
        idle    = { at = { -19, 15 }, angle = 8, other = "rest" },
        aim     = { at = { -13, 28 }, angle = -8, other = { 22, 12 }, open = true, body = -16 },
        fire    = { at = { -8, 33 }, angle = -4, other = { 23, 4 }, open = true, body = -26 },
        attack1 = { at = { -29, 5 }, angle = 70, other = { 18, 20 }, open = true, body = 20 },
        attack2 = { at = { -17, 30 }, angle = 14, other = { 23, 8 }, open = true, body = -16 },
        attack3 = { at = { 1, 31 }, angle = -46, other = { 25, 0 }, open = true, body = -30 },
        parry   = { at = { -12, 26 }, angle = -52, other = { 18, 22 }, open = true },
    }),
    bow = lying({
        idle    = { at = { 21, 18 }, angle = 28, hand = "off", other = "rest" },
        aim     = { at = { 0, 36 }, angle = 0, hand = "off", other = { -3, 13 }, body = 40, picture = "side" },
        fire    = { at = { 0, 36 }, angle = 0, hand = "off", other = { -19, 6 }, body = 40 },
        reload  = { at = { 7, 27 }, angle = 14, hand = "off", other = { -3, 20 }, body = 16 },
        attack1 = { at = { 21, 18 }, angle = 28, hand = "off", other = "rest" },
        attack2 = { at = { 8, 30 }, angle = -40, hand = "off", other = { -20, 10 }, body = 24 },
        attack3 = { at = { 8, 30 }, angle = -40, hand = "off", other = { -20, 10 }, body = 24 },
        parry   = { at = { 4, 27 }, angle = 0, hand = "off", other = "rest" },
    }),
}

-- An empty arm at ease, for the picture's right side (mirrored for the left).
G.rest = { hand = { 20, 7 }, elbow = { 22, -4 } }

-- Grips that leave the off hand free for a shield. With any other, and with the game's own guns,
-- it hangs on his back, and so it does while he lies down, ducks or throws.
G.shieldGrips = { one_hand = true, spear_one_hand = true, wand = true }

-- Where the shield is, by state: { x, y, angle } like a weapon's hold. Anything else here replaces
-- that part of the weapon's hold while he carries one.
G.shield = {
    idle    = { shield = { 23, 13, -16 } },
    aim     = { shield = { 20, 17, -8 } },
    attack1 = { shield = { 15, 25, -2 } },
    attack2 = { shield = { 23, 12, -28 } },
    attack3 = { shield = { 25, 1, -52 } },
    parry   = { shield = { 7, 27, 0 }, at = { -26, 11 }, angle = 18, body = 16 },
}

-- Which weapon is held how: weapon tag (faction.toml) = grip. Weapons not listed stay the game's.
-- Another mod adds its own with Wardrobe.setGrip("elven_spear", "spear").
G.weapons = {}

-- Placeholder weapons for the test key and the preview: weapons/<name>.png (and _side.png).
G.tests = { "one_hand", "two_hand", "spear", "spear_one_hand", "bow", "staff", "wand" }

-- ---------------------------------------------------------
-- From here on it is code
-- ---------------------------------------------------------
-- States with no hold of their own use another one's.
local ALIAS = { fire = "aim", attack4 = "aim", proneFire = "proneAim", unjam1 = "idle", unjam2 = "idle", reload = "idle" }
for i = 1, 10 do ALIAS["reload" .. i] = "reload" end

local withShield = {}
function G.hold(grip, state, shielded)
    local holds = G.grips[grip]
    while holds and state and not holds[state] do state = ALIAS[state] end
    local hold = holds and state and holds[state] or nil
    if not (hold and shielded and G.shieldGrips[grip]) or hold.stock then return hold, state end
    if not withShield[hold] then
        withShield[hold] = setmetatable({}, { __index = hold })
        for k, v in pairs(hold.with_shield or G.shield[state] or G.shield[ALIAS[state]] or G.shield.idle) do withShield[hold][k] = v end
    end
    return withShield[hold], state
end

local function turn(x, y, degrees)
    local c, s = math.cos(math.rad(degrees)), math.sin(math.rad(degrees))
    return x * c - y * s, x * s + y * c
end

-- The elbow between a shoulder and a hand, bent outwards (side: -1 = the picture's left).
local UPPER, FORE = 18, 19
local function elbow(sx, sy, hx, hy, side)
    local dx, dy = hx - sx, hy - sy
    local d = math.max(1, math.sqrt(dx * dx + dy * dy))
    local along = math.max(0, math.min(d, (UPPER * UPPER - FORE * FORE + d * d) / (2 * d)))
    local out = math.min(13, math.sqrt(math.max(0, UPPER * UPPER - along * along)))
    local nx, ny = -dy / d, dx / d
    if nx * side < 0 then nx, ny = -nx, -ny end
    return { sx + dx / d * along + nx * out, sy + dy / d * along + ny * out }
end

-- The rig pose for a hold. nil when the game's own pose should be used.
function G.pose(grip, state, kit, shielded)
    local hold = G.hold(grip, state, shielded)
    if not hold or hold.stock then return nil end
    local helmet, body = { 0, 0, (hold.body or 0) * 0.35 }, hold.body or 0
    local function arm(side, x, y, onWeapon)
        local sx, sy = turn(kit.shoulders[side][1], kit.shoulders[side][2], body)
        return { hand = { x, y }, elbow = elbow(helmet[1] + sx, helmet[2] + sy, x, y, side == "left" and -1 or 1),
            handAngle = onWeapon and hold.angle or 0, grip = { map = onWeapon and "fistBino" or hold.open and "palm" or "fistFront", flip = side == "right" } }
    end
    local first, second = "left", "right"
    if hold.hand == "off" then first, second = second, first end
    local pose = { helmet = helmet, body = { angle = body }, armEdge = "armOutline" }
    pose[first] = arm(first, hold.at[1], hold.at[2], true)
    if hold.shield then
        pose[second] = arm(second, hold.shield[1], hold.shield[2], false)
        pose[second].grip.map = "knob"      -- behind the shield, never the open hand
        pose.shield = hold.shield
    elseif hold.other == "rest" then
        local mirror = second == "left" and -1 or 1
        local hx, hy = turn(G.rest.hand[1] * mirror, G.rest.hand[2], body)
        local ex, ey = turn(G.rest.elbow[1] * mirror, G.rest.elbow[2], body)
        pose[second] = arm(second, hx, hy, false)
        pose[second].elbow = { ex, ey }
    elseif type(hold.other) == "number" then
        local ox, oy = turn(0, hold.other, hold.angle)
        pose[second] = arm(second, hold.at[1] + ox, hold.at[2] + oy, true)
    else
        pose[second] = arm(second, hold.other[1], hold.other[2], false)
    end
    return pose
end

-- Draws a weapon picture in the soldier's hand, under his body like the game does. The picture
-- points down, and its middle is the grip point.
function G.draw(image, hold, x, y, rotation)
    local hx, hy = turn(hold.at[1] * 0.5, hold.at[2] * 0.5, math.deg(rotation))
    love.graphics.draw(image, x + hx, y + hy, rotation + math.rad(hold.angle), 1, 1, image:getWidth() / 2, image:getHeight() / 2)
end

return G
