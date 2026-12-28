-- The speedboat: a runabout, quick to plane and to turn, heeling into turns.
local model = require("plugin.boats.model")
local vehicle = require("plugin.boats.vehicle")

local segs, faces, colors = model.speedboat()

return vehicle.boat({
    name = "Speedboat",
    color = "#f2f3f0",
    shape = segs,
    faces = faces,
    face_colors = colors,
    chase = { 9, 14, 24, 45 },
    chase_start = 3,
    eye = { -0.4, 1.8 },
    wake = 2.4,
    handling = {
        accel = 5,
        top = 25,
        turn = 45,
        turn_speed = 8,
        grip = 9,
        heel = 14,
        lift = 6,
        plane_speed = 10,
        length = 7.7,
        width = 2.5,
    },
})
