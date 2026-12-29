-- plugin.boats.vehicle — makes an aircraft for the flight plugin (`tps`)
-- that is a boat: it moves on the water as plugin.boats.sail moves it, and
-- the flight's chase camera and dials follow it.

local sail = require("plugin.boats.sail")
local launch = require("plugin.boats.launch")
local wake = require("plugin.boats.wake")

local M = {}

local function key(id, label, map, axis, sign)
    return {
        id = id,
        label = label,
        map = map,
        press = function(c) sail.press(c.input, axis, sign, ttymap.now(), ttymap.keymap.releases()) end,
        release = function(c) sail.release(c.input, axis, sign) end,
    }
end

-- The map's pan keys drive it: up the throttle, down astern, left and right the rudder.
M.KEYS = {
    key("boats_throttle", "Boats: throttle", { "pan_up" }, "throttle", 1),
    key("boats_reverse", "Boats: astern", { "pan_down" }, "reverse", 1),
    key("boats_left", "Boats: steer left", { "pan_left" }, "steer", -1),
    key("boats_right", "Boats: steer right", { "pan_right" }, "steer", 1),
}

local function gear(c) return c.speed < -0.1 and "astern" or c.speed > 0.1 and "ahead" or "stop" end

local function hud(c)
    local s = string.format("%s %3.0f km/h", gear(c), math.abs(c.speed) * 3.6)
    if c.blind then s = s .. "  water not loaded" end
    return s
end

local function note(c)
    if c.blind then return "water not loaded: waiting", nil end
    return nil, gear(c)
end

-- The points of a drawing: its segments' and faces' corners.
local function points(lists)
    local pts = {}
    for _, list in ipairs(lists) do
        for _, f in ipairs(list) do
            for i = 1, #f - 2, 3 do
                pts[#pts + 1] = { f[i], f[i + 1], f[i + 2] }
            end
        end
    end
    return pts
end

-- Seconds on land, as a finer tile tells it, before it is put back on the water.
local AGROUND = 0.5
-- Metres it looks for water round it then.
local BACK = 500

--- `spec`: name, color, shape, faces, face_colors, chase, chase_start,
--- eye, `handling` as plugin.boats.sail takes it, and `wake`, its width
--- at the stern in metres.
function M.boat(spec)
    local h = sail.handling(spec.handling)
    local hull = points({ spec.shape, spec.faces or {} })
    local room = math.max(30, h.length)
    return {
        name = spec.name,
        color = spec.color,
        shape = spec.shape,
        faces = spec.faces,
        face_colors = spec.face_colors,
        chase = spec.chase,
        chase_start = spec.chase_start,
        eye = spec.eye,
        eye_name = "helm",
        title = "Boat",
        height = false,
        level = true,
        flies = false,
        handling = { max_speed = h.top },
        sail = h,
        keys = M.KEYS,
        start = function(at)
            local c = sail.new(at, h, hull)
            c.wake = wake.new(spec.wake or h.width)
            M.driven = c
            return c
        end,
        step = function(c, dt, ground_at)
            local world = {
                water = ttymap.world.water,
                elevation = ground_at,
                wall = ttymap.world.wall,
                waterway = ttymap.world.waterway,
                deck = ttymap.world.deck,
            }
            local notice = sail.step(c, dt, world, ttymap.now())
            c.dry = c.aground and (c.dry or 0) + dt or 0
            if c.dry >= AGROUND then
                local spot = launch.spot(world, c.lon, c.lat, c.heading, room, h, BACK)
                if not spot then
                    wake.clear(c.wake)
                    c.ended = "on land, no water near"
                    return
                end
                c.lon, c.lat, c.heading, c.course = spot.lon, spot.lat, spot.heading, spot.heading
                c.speed, c.yaw, c.dry = 0, 0, 0
                notice = "back on the water"
            end
            wake.step(c.wake, c, dt)
            return notice
        end,
        pose = sail.pose,
        hud = hud,
        note = note,
        hint = "↑ throttle, ↓ astern, ← → steer, + - camera, f stop",
    }
end

return M
