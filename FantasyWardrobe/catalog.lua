-- =========================================================
-- FANTASY WARDROBE: CATALOG (data only)
-- Everything a soldier can look like or wear. To add something: paint
-- layers/<file>.png (README, "Add a piece of armour"), then add a line here.
--
-- A layer is { "file", tint = "rrggbb" }: layers/file.png, its colours multiplied by the
-- tint. Paint tintable layers in white and light grey.
-- Ids are saved in the player's save: never rename or reuse one that has been released.
-- Ids use a-z, 0-9 and _ only.
-- =========================================================
local C = {}

-- Drawing order, back to front. The first group is the soldier himself, the rest the slots.
C.order = { "skin", "trousers", "boots", "tunic", "ears", "chest", "cloak", "hair", "head", "shield" }
-- Equipment slots (each is also a name in C.order).
C.slots = { "chest", "cloak", "head", "shield" }

-- ---------------------------------------------------------
-- Looks: who he is, under any equipment
-- ---------------------------------------------------------
C.looks = {}
C.races = {}

local SKIN = { fair = "f6cfa6", tan = "d9a374", brown = "a8714a", dark = "74492f", pale = "e6dcd8", dusk = "9a92b4" }
local HAIR = { gold = "f0cf6e", silver = "e4e8ee", black = "3c3438", auburn = "b0562c", brown = "7a5232", moss = "7d9a58" }
local CLOTH = { green = "6f8f52", blue = "5b7da6", rust = "a8603e", grey = "8d8f8c", plum = "80577f", sand = "c0a878" }

local function elf(id, hair, hairColour, skin, cloth)
    C.looks[id] = {
        race = "elf",
        hands = SKIN[skin],     -- the rig draws bare hands itself, in this colour
        layers = {
            skin = { "skin", tint = SKIN[skin] },
            trousers = { "trousers", tint = "8a7458" },
            boots = { "boots" },
            tunic = { "tunic", tint = CLOTH[cloth] },
            ears = { "ears_elf", tint = SKIN[skin] },
            hair = { "hair_" .. hair, tint = HAIR[hairColour] },
        },
    }
    C.races.elf = C.races.elf or {}
    table.insert(C.races.elf, id)
end

--   id       hair        hair colour  skin     tunic
elf("elf01", "long",     "gold",      "fair",  "green")
elf("elf02", "long",     "silver",    "pale",  "blue")
elf("elf03", "long",     "black",     "tan",   "rust")
elf("elf04", "short",    "brown",     "fair",  "sand")
elf("elf05", "short",    "gold",      "tan",   "green")
elf("elf06", "short",    "black",     "dark",  "grey")
elf("elf07", "ponytail", "auburn",    "fair",  "green")
elf("elf08", "ponytail", "silver",    "dusk",  "plum")
elf("elf09", "ponytail", "black",     "brown", "sand")
elf("elf10", "braid",    "gold",      "fair",  "blue")
elf("elf11", "braid",    "auburn",    "pale",  "grey")
elf("elf12", "braid",    "moss",      "tan",   "green")
elf("elf13", "twin",     "auburn",    "fair",  "sand")
elf("elf14", "twin",     "silver",    "dark",  "blue")
elf("elf15", "twin",     "brown",     "tan",   "plum")
elf("elf16", "topknot",  "black",     "fair",  "grey")
elf("elf17", "topknot",  "silver",    "brown", "rust")
elf("elf18", "topknot",  "gold",      "dark",  "green")
elf("elf19", "mohawk",   "auburn",    "tan",   "rust")
elf("elf20", "mohawk",   "silver",    "dusk",  "grey")
elf("elf21", "mohawk",   "moss",      "fair",  "sand")
elf("elf22", "wild",     "brown",     "brown", "green")
elf("elf23", "wild",     "silver",    "pale",  "plum")
elf("elf24", "wild",     "auburn",    "fair",  "blue")

-- ---------------------------------------------------------
-- Items: what he wears
--   slot    one of C.slots
--   layers  one or more layers, back to front
--   hides   groups of C.order this item covers up ("hair", "ears"...)
--   hands   colour of gloves or gauntlets (recolours the rig's hands, no painting needed)
-- ---------------------------------------------------------
C.items = {
    leather     = { slot = "chest", name = "Leather jerkin", layers = { { "leather" } } },
    mail        = { slot = "chest", name = "Mail hauberk",   layers = { { "mail" } } },
    plate       = { slot = "chest", name = "Plate armour",   layers = { { "plate" } }, hands = "9ba6b2" },

    green_cloak = { slot = "cloak", name = "Forest cloak",   layers = { { "cloak", tint = "5a7a48" } } },
    red_cloak   = { slot = "cloak", name = "Crimson cloak",  layers = { { "cloak", tint = "a8323a" } } },
    grey_cloak  = { slot = "cloak", name = "Traveller's cloak", layers = { { "cloak", tint = "8c8a84" } } },

    circlet     = { slot = "head", name = "Silver circlet",  layers = { { "circlet" } } },
    green_hood  = { slot = "head", name = "Ranger's hood",   layers = { { "hood", tint = "5a7a48" } }, hides = { "hair", "ears" } },
    helm        = { slot = "head", name = "Winged helm",     layers = { { "helm" } }, hides = { "hair", "ears" } },

    -- in his off hand with a grip that leaves it free (grips.lua), else on his back
    round_shield = { slot = "shield", name = "Round shield", layers = { { "shield_round" } } },
    kite_shield  = { slot = "shield", name = "Kite shield",  layers = { { "shield_kite" } } },
}

return C
