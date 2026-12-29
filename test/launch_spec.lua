---@diagnostic disable: duplicate-set-field
local launch = require("plugin.boats.launch")
local h = require("helper")

describe("launch", function()
    it("starts at the point itself where it is water with room", function()
        local spot, unknown = launch.find(h.world(), h.LON, h.LAT, 90, 30)
        assert(spot and spot.lon == h.LON and spot.lat == h.LAT and not unknown)
        assert(spot.heading == 90, "facing as asked, with water ahead")
    end)

    it("finds the nearest water with room, facing where the water is open", function()
        -- Land west of 400 m east; a 30 m channel at 200 m that is too narrow.
        local w = h.world({ land = function(x) return x < 400 and not (x > 190 and x < 220) end })
        local spot = launch.find(w, h.LON, h.LAT, 270, 30)
        assert(spot, "found")
        local x, y = h.xy(spot.lon, spot.lat)
        assert(x >= 430 and x < 480 and math.abs(y) < 41, "at the open water's edge: " .. x .. "," .. y)
        local sail = require("plugin.boats.sail")
        for d = 20, 200, 20 do
            assert(w.water(sail.move(spot.lon, spot.lat, spot.heading, d)), "water ahead along " .. spot.heading)
        end
    end)

    it("gives nothing where there is no water within reach", function()
        local w = h.world({ land = function() return true end })
        local spot, unknown = launch.find(w, h.LON, h.LAT, 0, 30, 400)
        assert(spot == nil and not unknown)
    end)

    it("says when nearer water may yet come with its tiles", function()
        local w = h.world({
            unknown = function(x) return x < 0 end,
            land = function(x) return x < 300 end,
        })
        local spot, unknown = launch.find(w, h.LON, h.LAT, 0, 30)
        assert(spot and unknown, "found, with tiles missing nearer")
    end)

    it("takes no quay the water's cells cover", function()
        local w = h.world({ ground = function(x, y) return math.abs(x) < 40 and math.abs(y) < 40 and 3 or 0 end })
        local spot = launch.find(w, h.LON, h.LAT, 0, 30)
        assert(spot, "found")
        local x, y = h.xy(spot.lon, spot.lat)
        assert(math.max(math.abs(x), math.abs(y)) > 60, "off the quay: " .. x .. "," .. y)
    end)

    it("starts in the middle of the nearest band wide enough, along it", function()
        -- Land, with a 12 m canal running north-east 300 m east, and a stream nearer.
        local function off(x, y, at) return math.abs((x - at) - y) / math.sqrt(2) end
        local w = h.world({
            land = function() return true end,
            band = function(x, y)
                if off(x, y, 300) <= 6 then return 12, 0, 45 end
                if math.abs(x - 100) <= 2 then return 4, 0, 0 end
                return false
            end,
        })
        local spot = launch.spot(w, h.LON, h.LAT, 200, 30, { channel = 12, length = 7.7 })
        assert(spot, "found")
        local x, y = h.xy(spot.lon, spot.lat)
        assert(off(x, y, 300) < 0.5, "in its middle: " .. off(x, y, 300))
        assert(math.sqrt(x * x + y * y) < 260, "near the nearest point of it: " .. x .. "," .. y)
        assert(spot.heading == 225, "along it, the way nearest the map's: " .. spot.heading)
        local jet = launch.spot(w, h.LON, h.LAT, 0, 30, { channel = 4, length = 3.3 })
        assert(jet, "found one for the jet ski")
        local jx = h.xy(jet.lon, jet.lat)
        assert(math.abs(jx - 100) < 0.5 and jet.heading == 0, "the jet ski takes the stream: " .. jx)
        -- A stream ending 20 m north: it starts facing south, where it goes on.
        local short = h.world({
            land = function() return true end,
            band = function(bx, by) return math.abs(bx - 100) <= 2 and by < 20 and 4, 0, 0 or false end,
        })
        local back = launch.spot(short, h.LON, h.LAT, 0, 30, { channel = 4, length = 3.3 })
        assert(back and back.heading == 180, "facing where it goes on: " .. tostring(back and back.heading))
    end)
    it("starts on a band at once where no water still coming can be nearer", function()
        -- Land, a 12 m canal along x = 100, and the water's tiles past 1 km still coming.
        local w = h.world({
            land = function() return true end,
            band = function(x) return math.abs(x - 100) <= 6 and 12 or false, 0, 0 end,
        })
        local water = w.water
        w.water = function(lon, lat)
            local x, y = h.xy(lon, lat)
            if math.sqrt(x * x + y * y) > 1000 then return nil end
            return water(lon, lat)
        end
        local spot, unknown = launch.spot(w, h.LON, h.LAT, 0, 30, { channel = 12, length = 7.7 })
        assert(spot and not unknown, "on the canal now")
        local x = h.xy(spot.lon, spot.lat)
        assert(math.abs(x - 100) < 1, "in its middle: " .. x)
    end)

    it("tells, finding nothing, whether any point within reach is not loaded", function()
        local dry = h.world({ land = function() return true end })
        local spot, unknown, unseen = launch.spot(dry, h.LON, h.LAT, 0, 60, { channel = 30, length = 30 }, 500, true)
        assert(spot == nil and not unknown and not unseen, "all known")
        local far = h.world({ land = function() return true end, unknown = function(x) return x > 400 end })
        local none, _, coming = launch.spot(far, h.LON, h.LAT, 0, 60, { channel = 30, length = 30 }, 500, true)
        assert(none == nil and coming, "not loaded past 400 m")
    end)
end)
