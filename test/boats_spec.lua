---@diagnostic disable: duplicate-set-field
local t = require("ttymap.test")
local h = require("helper")

-- The plugin's setup with the flight, ttymap.pack and the world's water
-- stood in for. `tps` is what ttymap.pack says of the flight: "waiting"
-- while it is fetched, "loaded", or nil when it is off.
local function with(tps, world, fn)
    local saved = {
        on_tick = ttymap.on_tick,
        register_palette_command = ttymap.register_palette_command,
        notify = ttymap.notify,
        palette = ttymap.palette,
        camera = ttymap.map.camera,
        water = ttymap.world.water,
        elevation = ttymap.world.elevation,
        waterway = ttymap.world.waterway,
        tps = package.loaded["plugin.tps"],
        pack = package.loaded["ttymap.pack"],
    }
    local ticks, commands, said, ids = {}, {}, {}, {}
    ttymap.on_tick = function(f)
        ticks[f] = true
        return { remove = function() ticks[f] = nil end }
    end
    ttymap.register_palette_command = function(spec)
        commands[spec.label] = spec.invoke
        ids[spec.label] = spec.id
    end
    local list = {}
    ttymap.palette = { open = function(spec) list.open = spec end }
    ttymap.map.camera = function() return { lon = h.LON, lat = h.LAT, heading = 90 } end
    ttymap.notify = function(msg) said[#said + 1] = msg end
    ttymap.world.water = world.water
    ttymap.world.elevation = world.elevation
    ttymap.world.waterway = world.waterway
    package.loaded["plugin.tps"] = nil
    local state = { tps = tps }
    package.loaded["ttymap.pack"] = {
        list = function()
            local plugins = {}
            if state.tps then plugins[1] = { name = "tps", state = state.tps } end
            return { packages = { { id = "github.com/Kohei-Wada/ttymap", state = "ok", plugins = plugins } } }
        end,
    }
    local function tick()
        local now = {}
        for f in pairs(ticks) do
            now[#now + 1] = f
        end
        for _, f in ipairs(now) do
            f()
        end
        return #now
    end
    local function arrive(flight)
        package.loaded["plugin.tps"] = flight
        state.tps = "loaded"
    end
    local ok, err = pcall(function()
        require("plugin.boats").setup()
        fn({ commands = commands, ids = ids, said = said, tick = tick, arrive = arrive, list = list })
    end)
    for k, v in pairs({
        on_tick = saved.on_tick,
        register_palette_command = saved.register_palette_command,
        notify = saved.notify,
        palette = saved.palette,
    }) do
        ttymap[k] = v
    end
    ttymap.map.camera = saved.camera
    ttymap.world.water = saved.water
    ttymap.world.elevation = saved.elevation
    ttymap.world.waterway = saved.waterway
    package.loaded["plugin.tps"] = saved.tps
    package.loaded["ttymap.pack"] = saved.pack
    assert(ok, err)
end

-- A loaded flight that records what it brings and flies; `now` is what flies.
local function flight(now)
    local f = { brought = {}, flown = {}, changes = {} }
    f.bring = function(m) f.brought[#f.brought + 1] = m end
    f.current = function() return now end
    f.fly = function(id, at) f.flown[#f.flown + 1] = { id = id, at = at } end
    f.on_change = function(fn) f.changes[#f.changes + 1] = fn end
    return f
end

local function choose(c, name)
    c.commands["Drive a boat"]()
    c.list.open.filter("")
    for i, row in ipairs(c.list.open.items()) do
        if row.label == name then return c.list.open.execute(i) end
    end
    error("no row " .. name)
end

describe("boats", function()
    it("brings the three boats to the flight loaded after them, behind one Drive a boat", function()
        local f = flight()
        with("waiting", h.world(), function(c)
            c.tick()
            assert(#f.brought == 0, "nothing before the flight")
            c.arrive(f)
            c.tick()
            assert(
                table.concat(f.brought, ",")
                    == "plugin.boats.aircraft.speedboat,plugin.boats.aircraft.jet_ski,plugin.boats.aircraft.ferry",
                table.concat(f.brought, ",")
            )
            assert(c.ids["Drive a boat"] == "boats", "the id boats")
            c.commands["Drive a boat"]()
            c.list.open.filter("JET")
            local rows = c.list.open.items()
            assert(#rows == 1 and rows[1].label == "Jet ski", "filtered")
        end)
    end)

    it("says so when the flight is off", function()
        with(nil, h.world(), function(c)
            c.tick()
            c.commands["Drive a boat"]()
            assert(c.said[1]:find("tps", 1, true), c.said[1])
        end)
    end)

    it("starts the boat on the water nearest the map's centre", function()
        local f = flight()
        local w = h.world({ land = function(x) return x < 300 end })
        with("loaded", w, function(c)
            c.arrive(f)
            c.tick()
            choose(c, "Speedboat")
            assert(#f.flown == 1 and f.flown[1].id == "speedboat", "flown")
            local x = h.xy(f.flown[1].at.lon, f.flown[1].at.lat)
            assert(x > 300 and x < 400, "on the water: " .. x)
        end)
    end)

    it("waits for the water's tiles, then starts", function()
        local f = flight()
        local loaded = false
        local w = h.world({ unknown = function() return not loaded end })
        with("loaded", w, function(c)
            c.arrive(f)
            c.tick()
            choose(c, "Ferry")
            assert(#f.flown == 0, "waiting")
            loaded = true
            c.tick()
            assert(#f.flown == 1 and f.flown[1].id == "ferry", "started")
        end)
    end)

    it("says in one notice that there is no water, and starts nothing", function()
        local f = flight()
        local w = h.world({ land = function() return true end })
        with("loaded", w, function(c)
            c.arrive(f)
            c.tick()
            choose(c, "Jet ski")
            assert(#f.flown == 0 and #c.said == 1 and c.said[1] == "Drive a boat: no water within 3 km", c.said[1])
        end)
    end)

    it("stops the boat driven when it is chosen again", function()
        local vehicle = require("plugin.boats.vehicle")
        local f = flight({ id = "speedboat", lon = h.LON, lat = h.LAT, heading = 0 })
        vehicle.driven = { speed = 0 }
        with("loaded", h.world(), function(c)
            c.arrive(f)
            c.tick()
            choose(c, "Speedboat")
            assert(vehicle.driven.ended == "off" and #f.flown == 0)
        end)
    end)

    it("drives in ttymap on the map's pan keys", function()
        t.ground(0)
        local boat = require("plugin.boats.aircraft.speedboat")
        assert(boat.flies == false and boat.height == false and boat.title == "Boat")
        local ids = {}
        for _, k in ipairs(boat.keys) do
            ids[#ids + 1] = k.map[1]
        end
        assert(table.concat(ids, ",") == "pan_up,pan_down,pan_left,pan_right", table.concat(ids, ","))
        for _, id in ipairs({ "speedboat", "jet_ski", "ferry" }) do
            local b = require("plugin.boats.aircraft." .. id)
            assert(#b.faces == #b.face_colors and #b.shape > 0, id)
        end
    end)
end)
