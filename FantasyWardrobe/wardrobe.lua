-- =========================================================
-- FANTASY WARDROBE: RUNTIME
-- Stacks painted layers into one set of body pieces per outfit and has the Modular Soldiers
-- rig bake that set into the frame for each pose. The game still draws one picture per soldier.
--
-- An outfit is one string, kept in soldier.modularVariant:  "fw|elf07|chest=mail|head=helm"
-- That field is saved with the soldier, and the engine's own patch copies it to the body he
-- leaves on the ground, so nothing else in the game needs changing.
--
--   Wardrobe.setLook(soldier, "elf07")      give him a look (keeps his equipment)
--   Wardrobe.randomLook("elf")              an id for setLook
--   Wardrobe.equip(soldier, "mail")         put an item in its slot; false if there's no such item
--   Wardrobe.unequip(soldier, "chest")      empty a slot
--   Wardrobe.equipped(soldier, "chest")     the item's id, or nil
--   Wardrobe.clear(soldier)                 back to the game's own sprite
--   Wardrobe.setGrip("elven_spear", "spear") how a weapon is held, by its tag (grips.lua)
--   Wardrobe.shieldInHand(soldier)          true while his shield is up, not on his back
--   Wardrobe.catalog.items / .looks         the data (catalog.lua)
-- =========================================================
Wardrobe = Wardrobe or {}
local W = Wardrobe
local C = require("includes/mods/fantasy_wardrobe/catalog")
local G = require("includes/mods/fantasy_wardrobe/grips")
W.catalog, W.grips = C, G

local MOD_ID = "fantasy_wardrobe"
local PREFIX = "fw"
local KIT = "wardrobe"      -- the rig kit's name, for its poses
local BASE = "allied"       -- the stock kit it starts from: poses, proportions, held props
local PAD = 40              -- extra frame size: the stock frames cut off cloaks and tall helmets
W.MAX_OUTFITS = 48          -- outfits kept in memory (about 4 MB each if every pose is used)
local IDLE_SECONDS = 10     -- an outfit drawn this recently is never dropped

local warned = {}
local function warn(message)
    if warned[message] then return end
    warned[message] = true
    print("[Wardrobe] " .. message)
end
W.warnings = warned

-- ---------------------------------------------------------
-- Outfit strings
-- ---------------------------------------------------------
local function format(look, worn)
    local parts = { PREFIX, look }
    for _, slot in ipairs(C.slots) do       -- fixed order: the same outfit is always the same string
        if worn[slot] then parts[#parts + 1] = slot .. "=" .. worn[slot] end
    end
    return table.concat(parts, "|")
end

local parsed = {}
local function parse(key)
    if type(key) ~= "string" or key:sub(1, #PREFIX + 1) ~= PREFIX .. "|" then return nil end
    if not parsed[key] then
        local outfit = { look = key:match("^%w+|([%w_]+)"), worn = {} }
        for slot, item in key:gmatch("|([%w_]+)=([%w_]+)") do outfit.worn[slot] = item end
        parsed[key] = outfit
    end
    return parsed[key]
end

local function write(soldier, look, worn)
    soldier.modularVariant = format(look, worn)
    return true
end

local function copyWorn(soldier)
    local outfit, worn = parse(soldier.modularVariant), {}
    for slot, item in pairs(outfit and outfit.worn or {}) do worn[slot] = item end
    return outfit, worn
end

function W.randomLook(race)
    local list = C.races[race or "elf"]
    return list and list[love.math.random(#list)]   -- not the game's own dice (randNbr)
end

function W.setLook(soldier, look)
    if not (soldier and C.looks[look]) then return false end
    local _, worn = copyWorn(soldier)
    return write(soldier, look, worn)
end

function W.equip(soldier, item)
    local spec = C.items[item]
    if not (soldier and spec) then return false end
    local outfit, worn = copyWorn(soldier)
    worn[spec.slot] = item
    return write(soldier, outfit and outfit.look or W.randomLook("elf"), worn)
end

function W.unequip(soldier, slot)
    local outfit, worn = copyWorn(soldier)
    if not outfit then return false end
    worn[slot] = nil
    return write(soldier, outfit.look, worn)
end

function W.equipped(soldier, slot)
    local outfit = soldier and parse(soldier.modularVariant)
    return outfit and outfit.worn[slot] or nil
end

function W.clear(soldier)
    if parse(soldier.modularVariant) then soldier.modularVariant = nil end
end

-- ---------------------------------------------------------
-- Layer sheets: layers/<file>.png, all cut up the same way by layers/layout.lua
-- ---------------------------------------------------------
-- Looks where the engine looks for painted parts (script_paint.lua). Tests replace it.
function W.readFile(rel)
    local fs = love.filesystem
    for _, base in ipairs({ fs.getSourceBaseDirectory() .. "/Mods/", fs.getSaveDirectory() .. "/Mods/", "Mods/" }) do
        local f = io.open(base .. MOD_ID .. "/" .. rel, "rb")
        if f then
            local bytes = f:read("*a")
            f:close()
            return bytes
        end
    end
end

local layout, sheets = nil, {}

local function getLayout()
    if layout == nil then
        local text = W.readFile("layers/layout.lua")
        local chunk = text and load(text, "=layers/layout.lua", "t", {})
        local ok, result = pcall(chunk or error)
        layout = ok and type(result) == "table" and result or false
        if not layout then warn("layers/layout.lua is missing or broken: nothing can be drawn") end
    end
    return layout
end

local function blank(pixels)
    for y = 0, pixels:getHeight() - 1 do
        for x = 0, pixels:getWidth() - 1 do
            if select(4, pixels:getPixel(x, y)) > 0 then return false end
        end
    end
    return true
end

-- The painted pieces of one sheet: { head = ImageData, ... }. Empty boxes are left out.
local function sheet(file)
    if sheets[file] == nil then
        sheets[file] = false
        local L, path = getLayout(), "layers/" .. file .. ".png"
        local bytes = L and W.readFile(path)
        local ok, all = pcall(function()
            return love.image.newImageData(love.filesystem.newFileData(bytes, file .. ".png"))
        end)
        if not L then return nil end
        if not (bytes and ok) then
            warn(path .. (bytes and " is not a readable PNG" or " is missing"))
        elseif all:getWidth() ~= L.width or all:getHeight() ~= L.height then
            warn(("%s is %dx%d, it must be %dx%d like the template"):format(path, all:getWidth(), all:getHeight(), L.width, L.height))
        else
            local pieces = {}
            for name, box in pairs(L.pieces) do
                local cut = love.image.newImageData(box[3], box[4])
                cut:paste(all, 0, 0, box[1], box[2], box[3], box[4])
                if not blank(cut) then pieces[name] = cut end
            end
            sheets[file] = pieces
        end
    end
    return sheets[file] or nil
end
W.sheet = sheet

-- ---------------------------------------------------------
-- Stacking
-- ---------------------------------------------------------
-- src over dst, colours not premultiplied, src multiplied by (tr, tg, tb)
local function stack(dst, src, tr, tg, tb)
    for y = 0, src:getHeight() - 1 do
        for x = 0, src:getWidth() - 1 do
            local r, g, b, a = src:getPixel(x, y)
            if a > 0 then
                local R, G, B, A = dst:getPixel(x, y)
                local under = A * (1 - a)
                local out = a + under
                dst:setPixel(x, y, (r * tr * a + R * under) / out, (g * tg * a + G * under) / out,
                    (b * tb * a + B * under) / out, out)
            end
        end
    end
end

-- The layers of an outfit, back to front, and the colour of its hands.
local function layersOf(outfit)
    local look = C.looks[outfit.look]
    if not look then
        warn("unknown look " .. tostring(outfit.look) .. ": using another")
        look = C.looks[C.races.elf[1]]
    end
    local groups, hidden, hands = {}, {}, look.hands
    for group, layer in pairs(look.layers) do groups[group] = { layer } end
    for _, slot in ipairs(C.slots) do
        local id = outfit.worn[slot]
        local item = id and C.items[id]
        if item and item.slot == slot then
            groups[slot] = item.layers
            hands = item.hands or hands
            for _, group in ipairs(item.hides or {}) do hidden[group] = true end
        elseif id then
            warn("unknown " .. slot .. " item " .. id .. ": left out")
        end
    end
    local list = {}
    for _, group in ipairs(C.order) do
        if not hidden[group] then
            for _, layer in ipairs(groups[group] or {}) do list[#list + 1] = layer end
        end
    end
    return list, hands
end
W.layersOf = layersOf

local function shade(hex, k)
    local r, g, b = soldierRig.hex(hex)
    return ("%02x%02x%02x"):format(r * k * 255, g * k * 255, b * k * 255)
end

local function buildKit(outfit)
    local L = getLayout()
    if not L then return nil end
    local layers, hands = layersOf(outfit)
    local pixels = {}
    for _, layer in ipairs(layers) do
        local tr, tg, tb = soldierRig.hex(layer.tint or "ffffff")
        for name, src in pairs(sheet(layer[1]) or {}) do
            pixels[name] = pixels[name] or love.image.newImageData(src:getDimensions())
            stack(pixels[name], src, tr, tg, tb)
        end
    end
    if not next(pixels) then return nil end
    local kit = soldierKits.copy(soldierKits[BASE])
    kit.name, kit.images = KIT, {}
    for name, data in pairs(pixels) do
        local box = L.pieces[name]
        kit.images[name] = { image = love.graphics.newImage(data), ax = box[5], ay = box[6], bx = box[7], by = box[8],
            pivot = { data:getPixel(box[5], box[6]) }, angle = box.angle, completeCrouch = name == "torsoCrouch" }
    end
    if hands then kit.colors.skin, kit.colors.skinShade = hands, shade(hands, 0.76) end
    if kit.parts.cuff then kit.parts.cuff.hidden = true end     -- a stock sleeve end in some reload poses
    return kit
end

-- ---------------------------------------------------------
-- Frames, baked the first time an outfit is seen in a pose
-- ---------------------------------------------------------
local outfits, count = {}, 0
local testImages = {}       -- the placeholder weapons, further down

local function drop(key)
    for _, image in pairs(outfits[key].frames) do if image then image:release() end end
    for _, p in pairs(outfits[key].kit and outfits[key].kit.images or {}) do p.image:release() end
    outfits[key], count = nil, count - 1
end

local function makeRoom(now)
    while count >= W.MAX_OUTFITS do
        local oldest
        for key, o in pairs(outfits) do
            if now - o.used > IDLE_SECONDS and (not oldest or o.used < outfits[oldest].used) then oldest = key end
        end
        if not oldest then return end       -- all in use: go over the limit rather than redraw them all
        drop(oldest)
    end
end

function W.outfitCount() return count end

-- A few poses (aim, above all) squeeze a sleeve so hard towards the wrist that a painted one
-- comes out ragged. Keep the wrist at least this wide next to the elbow.
local WRIST_TO_ELBOW = 0.62
local function gentleArm(arm)
    local radii = arm and arm.radii
    if not radii or radii[3] >= radii[2] * WRIST_TO_ELBOW then return arm end
    return setmetatable({ radii = { radii[1], radii[2], radii[2] * WRIST_TO_ELBOW } }, { __index = arm })
end

-- Our own kind of prop for the rig: one of the kit's painted pieces.
local drawProp = soldierProps and soldierProps.draw
if drawProp and not W.hooked then
    function soldierProps.draw(kit, p)
        if p[1] ~= "wardrobe_piece" then return drawProp(kit, p) end
        soldierRig.drawPiece(kit.images[p.piece], p[2], p[3], math.rad(p[4]))
    end
end

-- The pose's props, and his shield: in his hand, or on his back (from above: its edge while he
-- stands, its face when he is bent over or lying down).
local function propsWithShield(kit, pose)
    local held, flat = kit.images.shieldHeld, kit.images.shieldFlat
    if pose.dead or not (held and flat and pose.helmet) then return pose.props end
    local props = {}
    for i, p in ipairs(pose.props or {}) do props[i] = p end
    local s = pose.shield
    if s then
        props[#props + 1] = { "wardrobe_piece", s[1], s[2], s[3], piece = "shieldHeld", layer = "top" }
    else
        local angle, down = pose.body and pose.body.angle or 0, pose.legs or pose.gear
        local back, a = down and -27 or -20, math.rad(angle)
        props[#props + 1] = { "wardrobe_piece", pose.helmet[1] - back * math.sin(a), pose.helmet[2] + back * math.cos(a),
            down and angle or angle + 180, piece = down and "shieldFlat" or "shieldHeld", layer = "body" }
    end
    return props
end

local function bake(kit, state, grip)
    local pose = grip and G.pose(grip, state, kit, kit.images.shieldHeld ~= nil) or soldierPoses.get(state, KIT)
    if not pose then return false end
    local size = pose.size or { soldierRig.SIZE, soldierRig.SIZE }
    -- the game draws frames around their centre, so a bigger one lines up all the same
    local roomy = setmetatable({ props = propsWithShield(kit, pose), size = { size[1] + PAD, size[2] + PAD },
        left = gentleArm(pose.left), right = gentleArm(pose.right) }, { __index = pose })
    local ok, result = pcall(soldierRig.bake, kit, roomy)
    if not ok then warn("could not draw " .. state .. ": " .. tostring(result)) end
    return ok and result or false
end

-- The picture for an outfit in a state, holding a kind of weapon (nil: as a rifle), or nil to let
-- the game draw its own.
function W.frame(key, state, grip)
    local outfit = parse(key)
    if not outfit or state == "deadBBQ" then return nil end     -- (the burnt body stays the game's)
    local now, o = love.timer.getTime(), outfits[key]
    if not o then
        makeRoom(now)
        o = { frames = {}, kit = buildKit(outfit) or false }
        outfits[key], count = o, count + 1
    end
    o.used = now
    if not o.kit then return nil end
    local hold, held = nil, nil
    if grip then hold, held = G.hold(grip, state) end
    local name = hold and not hold.stock and grip .. ":" .. held or state   -- states sharing a hold share the picture
    if o.frames[name] == nil then o.frames[name] = bake(o.kit, state, grip) end
    if o.frames[name] then return o.frames[name] end
    return state ~= "idle" and W.frame(key, "idle", grip) or nil      -- a state the rig has no pose for
end

function W.reload()
    for _, key in ipairs((function() local k = {} for key in pairs(outfits) do k[#k + 1] = key end return k end)()) do drop(key) end
    layout, sheets, testImages = nil, {}, {}
    for message in pairs(warned) do warned[message] = nil end
end

-- ---------------------------------------------------------
-- Weapons in the hand
-- ---------------------------------------------------------
function W.setGrip(tag, grip)
    if grip and not G.grips[grip] then return false end
    G.weapons[tag] = grip
    return true
end

local testing = setmetatable({}, { __mode = "k" })      -- soldier = placeholder weapon; never saved
local function testImage(name, picture)
    local file = "weapons/" .. name .. (picture == "side" and "_side" or "") .. ".png"
    if testImages[file] == nil then
        local bytes = W.readFile(file)
        testImages[file] = bytes and love.graphics.newImage(love.filesystem.newFileData(bytes, "weapon.png")) or false
    end
    return testImages[file] or (picture == "side" and testImage(name)) or nil
end

-- The grip a soldier's body should be drawn with, or nil when the game is to do it its own way.
local function gripOf(soldier)
    if not parse(soldier.modularVariant) or soldier.state == "dead" or soldier.state == "deadBBQ" then return nil end
    if (soldier.onFire or 0) ~= 0 or (soldier.flamer or 0) > 0 or (soldier.extinguishing or 0) > 0 then return nil end
    return testing[soldier] or G.weapons[soldier.weapon and soldier.weapon.tag]
end

local function hasShield(soldier)
    local item = C.items[W.equipped(soldier, "shield") or ""]
    return item ~= nil and item.slot == "shield"
end

function W.shieldInHand(soldier)
    local grip = soldier and hasShield(soldier) and gripOf(soldier)
    local hold = grip and G.hold(grip, soldier.state, true)
    return hold ~= nil and hold ~= false and hold.shield ~= nil
end

-- Called by the patch in drawFiles.lua where the game draws the gun. True: it's been dealt with.
function W.drawWeapon(soldier)
    local grip = gripOf(soldier)
    if not grip then return false end
    local hold = G.hold(grip, soldier.state, hasShield(soldier))
    if hold then            -- (no hold: throwing, calling... his hands are busy, so it isn't shown)
        local tag, picture = soldier.weapon and soldier.weapon.tag, hold.picture or "top"
        local image = testing[soldier] and testImage(testing[soldier], picture)
            or not testing[soldier] and _G[picture .. "_" .. tostring(tag)]
        if image then
            G.draw(image, hold, soldier.x, soldier.y, soldier.rotation)
        else
            warn("no picture " .. picture .. "_" .. tostring(tag))
        end
    end
    return true
end

-- ---------------------------------------------------------
-- Into the game
-- ---------------------------------------------------------
local function setting(name)
    local s = QM and QM.settings and QM.settings[MOD_ID]
    return s and s[name]
end

-- Allied soldiers with no look yet become elves. This goes through the squad itself: the soldier
-- being drawn can be a stand-in for one frame (the landing craft makes them).
local function dressAllies()
    for _, soldier in ipairs(player and player.deployedTroops or {}) do
        if soldier.faction == "allied" and not soldier.modularVariant then W.setLook(soldier, W.randomLook("elf")) end
    end
end

-- Wrapped once, whatever loads this file again.
if modularSoldiers and not W.hooked then
    W.hooked = true
    soldierPoses.addKit(KIT, BASE, true)
    local variantFrame, decoFrame = modularSoldiers.variantFrame, modularSoldiers.decoFrame
    function modularSoldiers.variantFrame(soldier)
        if soldier and not soldier.modularVariant and soldier.faction == "allied" and setting("auto_elves") then
            dressAllies()
        end
        return soldier and W.frame(soldier.modularVariant, soldier.state, gripOf(soldier)) or variantFrame(soldier)
    end
    function modularSoldiers.decoFrame(deco)
        return W.frame(deco.modularVariant, "dead") or decoFrame(deco)
    end
    print("[Wardrobe] ready")
elseif not modularSoldiers then
    print("[Wardrobe] the Modular Soldiers engine did not load: soldiers keep the game's sprites")
end

-- ---------------------------------------------------------
-- Test keys (config.toml)
-- ---------------------------------------------------------
local function testTargets()
    if not setting("test_keys") or not player or player.gameState ~= 0 then return {} end
    local chosen, mine = {}, {}
    for _, soldier in ipairs(player.deployedTroops) do
        if soldier.faction == "allied" and soldier.playerControlled == 1 and soldier.dead == 0 then
            mine[#mine + 1] = soldier
            if soldier.selected then chosen[#chosen + 1] = soldier end
        end
    end
    return #chosen > 0 and chosen or mine
end

local function itemsFor(slot)
    local list = {}
    for id, item in pairs(C.items) do if item.slot == slot then list[#list + 1] = id end end
    table.sort(list)
    return list
end

-- the first soldier's next item, for all of them
local function cycle(slot)
    local soldiers, list = testTargets(), itemsFor(slot)
    if #soldiers == 0 then return end
    local worn, nextItem = W.equipped(soldiers[1], slot), list[1]
    for i, id in ipairs(list) do if id == worn then nextItem = list[i + 1] end end
    for _, soldier in ipairs(soldiers) do
        if nextItem then W.equip(soldier, nextItem) else W.unequip(soldier, slot) end
    end
    print("[Wardrobe] " .. slot .. ": " .. (nextItem or "none"))
end

function W.testChest() cycle("chest") end
function W.testHead() cycle("head") end
function W.testCloak() cycle("cloak") end
function W.testShield() cycle("shield") end
function W.testLook()
    for _, soldier in ipairs(testTargets()) do W.setLook(soldier, W.randomLook("elf")) end
end
function W.testOutfit()
    for _, soldier in ipairs(testTargets()) do
        for _, slot in ipairs(C.slots) do
            local list = itemsFor(slot)
            local item = list[love.math.random(0, #list)]
            if item then W.equip(soldier, item) else W.unequip(soldier, slot) end
        end
    end
end
function W.testWeapon()
    local soldiers = testTargets()
    if #soldiers == 0 then return end
    local nextName = G.tests[1]
    for i, name in ipairs(G.tests) do if testing[soldiers[1]] == name then nextName = G.tests[i + 1] end end
    for _, soldier in ipairs(soldiers) do testing[soldier] = nextName end
    print("[Wardrobe] weapon in hand: " .. (nextName or "his own"))
end
function W.testReload()
    if setting("test_keys") then W.reload() print("[Wardrobe] art reloaded") end
end

return W
