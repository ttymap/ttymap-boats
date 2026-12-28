-- boats — drive a boat on the water of the 3D map. The boats are aircraft
-- of the flight plugin (`tps`), which carries them with its chase camera,
-- dials and keys; they stay out of its *Fly* list where it knows `flies`.
-- *Drive a boat* in the palette lists them: Enter starts one on the water
-- nearest where the map is centred, switches to it from where the car,
-- boat or aircraft flying is, or stops the one driven.

local launch = require("plugin.boats.launch")
local sail = require("plugin.boats.sail")
local vehicle = require("plugin.boats.vehicle")
local wake = require("plugin.boats.wake")

local M = {}

-- `room`: metres of water it needs all round to start.
local BOATS = {
    { id = "speedboat", name = "Speedboat", room = 30 },
    { id = "jet_ski", name = "Jet ski", room = 30 },
    { id = "ferry", name = "Ferry", room = 60 },
}
local IDS = {}
for _, b in ipairs(BOATS) do
    IDS[b.id] = true
end

-- Seconds it waits for the water's tiles round the start.
M.WAIT = 4

-- Metres from the start within which water with room is taken on the
-- flat map, which knows no bands, without a look for a nearer one in 3D.
local NEAR = 40

local function flight() return package.loaded["plugin.tps"] end

-- Is the flight on but not loaded yet? On a first start ttymap.pack
-- fetches it in the background, maybe after this plugin; off, it is not
-- among the plugins pack lists.
local function coming()
    for _, p in ipairs(require("ttymap.pack").list().packages) do
        for _, plugin in ipairs(p.plugins) do
            if plugin.name == "tps" and plugin.state == "waiting" and p.state ~= "failed" then return true end
        end
    end
    return false
end

local function say(text, level) ttymap.notify("Drive a boat: " .. text, level and { level = level } or nil) end

local looking

-- The camera as it is, to set it back.
local function view()
    local cam = ttymap.map.camera()
    cam.driver = nil
    return cam
end

-- Looks for water round `from` each tick until it is found with every
-- nearer tile loaded, or WAIT seconds are up; then starts `boat` there.
-- On the flat map, unless water with room is NEAR, it tilts into 3D
-- about the same centre to look for bands too, and tilts back if none.
local function launch_at(tps, boat, from)
    if looking then looking.tick:remove() end
    local l = { since = ttymap.now() }
    looking = l
    local function try()
        local world = {
            water = ttymap.world.water,
            elevation = ttymap.world.elevation,
            waterway = ttymap.world.waterway,
        }
        local h = require("plugin.boats.aircraft." .. boat.id).sail
        local late = ttymap.now() - l.since >= M.WAIT
        local spot, unknown, unseen
        if not l.back and ttymap.map.camera().mode ~= "3d" then
            spot, unknown = launch.find(world, from.lon, from.lat, from.heading, boat.room)
            local near = spot and sail.distance(from, spot) <= NEAR
            if near and unknown and not late then return end
            if not near then
                l.back, l.since = view(), ttymap.now()
                ttymap.map.set_camera({ mode = "3d" })
                return
            end
        else
            spot, unknown, unseen = launch.spot(world, from.lon, from.lat, from.heading, boat.room, h, nil, late)
            if not late and unknown then return end
        end
        l.tick:remove()
        looking = nil
        if not spot then
            if l.back then ttymap.map.set_camera(l.back) end
            say("no water for the " .. boat.name:lower() .. (unseen and " loaded near here" or " within 2 km"))
            return
        end
        local ok, err = pcall(tps.fly, boat.id, { lon = spot.lon, lat = spot.lat, heading = spot.heading })
        if not ok then say("the " .. boat.name:lower() .. " is not in the flight (" .. tostring(err) .. ")", "warn") end
    end
    l.tick = ttymap.on_tick(try)
    try()
end

-- As *Fly*'s Enter: stop the boat if it is driven, switch to it from
-- where the car, boat or aircraft flying is, or start it.
local function choose(tps, boat)
    local now = tps.current()
    if now and now.id == boat.id and vehicle.driven then
        vehicle.driven.ended = "off"
        return
    end
    local from
    if now then
        from = { lon = now.lon, lat = now.lat, heading = now.heading }
    else
        local cam = ttymap.map.camera()
        from = { lon = cam.lon, lat = cam.lat, heading = cam.heading }
    end
    launch_at(tps, boat, from)
end

local function open()
    local tps = flight()
    if not tps and coming() then
        return say("the flight plugin, tps, is still being fetched")
    elseif not tps then
        return say("it needs ttymap's flight plugin, tps, which is off", "warn")
    end
    local rows = BOATS
    ttymap.palette.open({
        prompt = "boat> ",
        filter = function(query)
            query = query:lower()
            rows = {}
            for _, boat in ipairs(BOATS) do
                if boat.name:lower():find(query, 1, true) then rows[#rows + 1] = boat end
            end
        end,
        items = function()
            local now = tps.current()
            local out = {}
            for i, boat in ipairs(rows) do
                out[i] = { label = boat.name, hint = now and now.id == boat.id and "driving" or "" }
            end
            return out
        end,
        execute = function(idx)
            if rows[idx] then choose(tps, rows[idx]) end
        end,
    })
end

function M.setup()
    local wait
    wait = ttymap.on_tick(function()
        local tps = flight()
        if not tps and coming() then return end
        wait:remove()
        if not tps then return end
        for _, boat in ipairs(BOATS) do
            tps.bring("plugin.boats.aircraft." .. boat.id)
        end
        tps.on_change(function(f) wake.clear_all(f and IDS[f.id] and vehicle.driven and vehicle.driven.wake) end)
    end)
    ttymap.register_palette_command({ id = "boats", label = "Drive a boat", invoke = open })
end

return M
