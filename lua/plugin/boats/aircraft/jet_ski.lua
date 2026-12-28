-- The jet ski: small and quick, it turns sharpest, leans hardest and slides most.
local model = require("plugin.boats.model")
local vehicle = require("plugin.boats.vehicle")

local segs, faces, colors = model.jet_ski()

return vehicle.boat({
    name = "Jet ski",
    color = "#f2c200",
    shape = segs,
    faces = faces,
    face_colors = colors,
    chase = { 5, 8, 14, 30 },
    chase_start = 3,
    eye = { -0.1, 1.6 },
    wake = 1.1,
    handling = {
        accel = 7,
        top = 22,
        reverse_top = 3,
        turn = 80,
        turn_speed = 6,
        pivot = 0.5,
        grip = 12,
        yaw_tau = 0.08,
        slip_tau = 0.45,
        heel = 28,
        lift = 4,
        plane_speed = 7,
        coast = 1.8,
        length = 3.3,
        width = 1.2,
        channel = 4,
    },
})
