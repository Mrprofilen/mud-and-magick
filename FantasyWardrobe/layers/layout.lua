-- Where each body piece is on every layer sheet (all sheets are this size). Read by wardrobe.lua
-- and by tools/sheet.py, so keep one piece per line in this form:
--   name = { x, y, width, height, joint x, joint y [, far joint x, far joint y] }
-- Joints are counted from the box's own top left corner. Moving a box breaks every painted sheet.
return {
  width = 472, height = 360,
  pieces = {
    head = { 8, 8, 64, 64, 32, 32 },
    torso = { 80, 8, 120, 96, 60, 64 },
    torsoCrouch = { 208, 8, 120, 112, 60, 84 },
    torsoProne = { 336, 8, 120, 112, 60, 84 },
    upperArmLeft = { 8, 132, 44, 56, 22, 16, 22, 36 },
    upperArmRight = { 60, 132, 44, 56, 22, 16, 22, 36 },
    forearmLeft = { 112, 132, 44, 60, 22, 16, 22, 41 },
    forearmRight = { 164, 132, 44, 60, 22, 16, 22, 41 },
    thighLeft = { 216, 132, 52, 64, 26, 20, 26, 42 },
    thighRight = { 276, 132, 52, 64, 26, 20, 26, 42 },
    shinLeft = { 336, 132, 44, 56, 22, 12, 22, 33 },
    shinRight = { 388, 132, 44, 56, 22, 12, 22, 33 },
    dead = { 8, 208, 128, 144, 64, 72 },
    bootDown = { 144, 208, 48, 48, 24, 24 },
    bootSide = { 200, 208, 56, 48, 34, 20, angle = 70 },
    shieldHeld = { 264, 208, 64, 48, 32, 24 },
    shieldFlat = { 336, 208, 64, 72, 32, 36 },
  },
}
