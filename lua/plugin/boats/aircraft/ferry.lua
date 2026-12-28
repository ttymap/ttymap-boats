-- The ferry: 40 m long, slow to gather way and to turn, but it answers.
local model = require("plugin.boats.model")
local vehicle = require("plugin.boats.vehicle")

local segs, faces, colors = model.ferry()

return vehicle.boat({
    name = "Ferry",
    color = "#1d3f7a",
    shape = segs,
    faces = faces,
    face_colors = colors,
    chase = { 55, 80, 130, 240 },
    chase_start = 2,
    eye = { 9.5, 12.5 },
    wake = 10,
    handling = {
        accel = 0.9,
        top = 9,
        reverse_accel = 0.6,
        reverse_top = 3,
        stop = 1.2,
        coast = 5,
        turn = 9,
        turn_speed = 4,
        pivot = 0.5,
        grip = 1.5,
        yaw_tau = 0.7,
        slip_tau = 0.9,
        heel = 3,
        lift = 0.5,
        plane_speed = 6,
        length = 40,
        width = 11.4,
        channel = 30,
    },
})
