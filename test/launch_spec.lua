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
end)
