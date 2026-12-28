local sail = require("plugin.boats.sail")
local h = require("helper")

local function boat(x, y, heading, handling)
    local lon, lat = h.at(x or 0, y or 0)
    return sail.new({ lon = lon, lat = lat, heading = heading or 0, ground = 0 }, handling)
end

local function where(c) return h.xy(c.lon, c.lat) end
local function off(a, b) return (a - b + 180) % 360 - 180 end

-- Land north of `n` metres.
local function shore(n)
    return h.world({ land = function(_, y) return y > n end })
end

describe("sail", function()
    it("gathers way on the throttle and comes to a stop soon after it is let go", function()
        local c, w = boat(), h.world()
        h.run(sail, c, w, 6, { throttle = 1 })
        assert(c.speed > 0.8 * c.h.top, "near its top after 6 s: " .. c.speed)
        local fast = c.speed
        h.run(sail, c, w, c.h.coast)
        assert(c.speed < fast * 0.4, "a third left after `coast` seconds: " .. c.speed)
        h.run(sail, c, w, 20)
        assert(c.speed == 0, "stopped: " .. c.speed)
    end)

    it("goes astern on the reverse, and the reverse first takes the way off", function()
        local c, w = boat(), h.world()
        h.run(sail, c, w, 4, { throttle = 1 })
        h.run(sail, c, w, 1.5, { reverse = 1 })
        assert(c.speed >= 0 and c.speed < 5, "stopped before going astern: " .. c.speed)
        h.run(sail, c, w, 4, { reverse = 1 })
        local _, y = where(c)
        assert(c.speed < -2 and c.speed >= -c.h.reverse_top, "astern: " .. c.speed)
        h.run(sail, c, w, 2, { reverse = 1 })
        local _, y2 = where(c)
        assert(y2 < y, "moving back")
    end)

    it("turns at once, heels into the turn, lifts its bow and slides out of the turn", function()
        local c, w = boat(), h.world()
        h.run(sail, c, w, 4, { throttle = 1 })
        local before = c.heading
        h.run(sail, c, w, 0.3, { throttle = 1, steer = 1 })
        assert(off(c.heading, before) > 5, "turned right within 0.3 s: " .. c.heading)
        h.run(sail, c, w, 1, { throttle = 1, steer = 1 })
        assert(c.roll > 5, "heels right, into the turn: " .. c.roll)
        assert(c.pitch > 2, "bow up: " .. c.pitch)
        assert(off(c.heading, c.course) > 1, "its way lags its heading")
        h.run(sail, c, w, 1, { throttle = 1, steer = -1 })
        h.run(sail, c, w, 1, { throttle = 1, steer = -1 })
        assert(c.roll < -5, "heels left: " .. c.roll)
    end)

    it("turns from a standstill, so it can always turn away", function()
        local c, w = boat(), h.world()
        h.run(sail, c, w, 2, { steer = -1 })
        assert(off(c.heading, 0) < -20, "turned left in place: " .. c.heading)
    end)

    it("the ferry is slow to gather way and to turn, but answers", function()
        local f = require("plugin.boats.aircraft.ferry")
        local c, w =
            sail.new({ lon = h.LON, lat = h.LAT, heading = 0, ground = 0 }, {
                accel = 0.9,
                top = 9,
                turn = 9,
                yaw_tau = 0.7,
                grip = 1.5,
                length = 40,
                width = 11.4,
            }), h.world()
        assert(f.name == "Ferry" and f.handling.max_speed == 9)
        h.run(sail, c, w, 1, { throttle = 1 })
        assert(c.speed > 0.5 and c.speed < 2, "under way in a second: " .. c.speed)
        h.run(sail, c, w, 2, { throttle = 1, steer = 1 })
        assert(off(c.heading, 0) > 3 and off(c.heading, 0) < 20, "turning: " .. c.heading)
    end)

    it("never goes on land, and slides along the shore it is driven at", function()
        local c, w = boat(0, 0, 30), shore(100)
        local most = -math.huge
        h.run(sail, c, w, 25, { throttle = 1 }, function(b)
            local _, y = where(b)
            most = math.max(most, y)
            assert(w.water(b.lon, b.lat), "on land at " .. y)
        end)
        assert(most <= 100 - c.h.width / 2, "its side stays off: " .. most)
        local x = where(c)
        assert(x > 150, "slid along the shore: " .. x)
        assert(math.abs(off(c.heading, 90)) < 30, "turned along it: " .. c.heading)
    end)

    it("met head on, the shore stops it, and it backs and turns away", function()
        local c, w = boat(0, 0, 0), shore(100)
        h.run(sail, c, w, 15, { throttle = 1 })
        local _, y = where(c)
        assert(y < 100 and y > 80, "stopped at the shore: " .. y)
        assert(math.abs(c.speed) < 1, "stopped: " .. c.speed)
        h.run(sail, c, w, 3, { reverse = 1 })
        local _, y2 = where(c)
        assert(y2 < y - 3, "backed away: " .. y2)
        local c2 = boat(0, 0, 0)
        h.run(sail, c2, w, 15, { throttle = 1 })
        h.run(sail, c2, w, 3, { steer = 1 })
        h.run(sail, c2, w, 5, { throttle = 1 })
        local x = where(c2)
        assert(x > 20, "turned away along the shore: " .. x)
    end)

    it("takes ground well over the water for land, as a quay the water's cells cover", function()
        local w = h.world({ ground = function(_, y) return y > 100 and 4 or 0 end })
        local c = boat(0, 0, 0)
        h.run(sail, c, w, 15, { throttle = 1 })
        local _, y = where(c)
        assert(y < 100, "stopped at the quay: " .. y)
        assert(math.abs(c.surface) < 0.01, "the surface is the sea's: " .. c.surface)
    end)

    it("stands on a lake above the sea, and stays on the water a low bank lifts", function()
        local w = h.world({
            surface = 85,
            ground = function(x) return x > 50 and 85.8 or nil end,
            land = function(x) return x > 120 end,
        })
        local c = boat(0, 0, 90)
        h.run(sail, c, w, 1)
        assert(math.abs(c.surface - 85) < 0.01, "the lake's surface: " .. c.surface)
        assert(c.alt >= 85 and c.alt < 86, "on it: " .. c.alt)
        h.run(sail, c, w, 6, { throttle = 1 })
        assert(c.alt >= 85.7, "on the water the 3D view draws by the bank: " .. c.alt)
    end)

    it("stops at a wall, and passes under a bridge's deck", function()
        -- A pier across the way 60 m north, standing from the water.
        local pier = h.world({
            wall = function(_, y, heading, distance, width)
                local north = math.cos(math.rad(heading))
                if north <= 1e-6 then return false end
                local d = (60 - y - width / 2) / north
                if d < 0 or d > distance then return false end
                return d, 5, 180
            end,
        })
        local c = boat()
        h.run(sail, c, pier, 10, { throttle = 1 })
        local _, y = where(c)
        assert(y < 60, "stopped at the pier: " .. y)
        local c2 = boat()
        h.run(sail, c2, h.world(), 10, { throttle = 1 })
        local _, y2 = where(c2)
        assert(y2 > 100, "nothing in the way: " .. y2)
    end)

    it("waits where the water is not loaded", function()
        local w = h.world({ unknown = function() return true end })
        local c = boat()
        h.run(sail, c, w, 2, { throttle = 1 })
        local x, y = where(c)
        assert(c.blind and math.abs(x) + math.abs(y) < 1e-6, "still")
    end)

    it("keeps the throttle on a terminal's repeats and stops soon after they stop", function()
        local c, w = boat(), h.world()
        c.input = sail.new_input()
        local t = 0
        local presses = { 0 }
        for k = 0.5, 3, 0.03 do
            presses[#presses + 1] = k
        end
        local i = 1
        local gone
        while t < 6 do
            t = t + 1 / 60
            while presses[i] and presses[i] <= t do
                sail.press(c.input, "throttle", 1, presses[i], false)
                i = i + 1
            end
            sail.step(c, 1 / 60, w, t)
            if t > 0.2 and t < 3 then assert(sail.value(c.input, "throttle", t) == 1, "held at " .. t) end
            if not gone and t > 3 and sail.value(c.input, "throttle", t) == 0 then gone = t end
        end
        assert(gone and gone < 3.5, "let go: " .. tostring(gone))
    end)
end)
