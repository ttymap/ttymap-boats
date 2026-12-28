-- plugin.boats.launch — where a boat starts: the water nearest a point
-- with room for it, and the way from there with the most water ahead.
-- `world.water(lon, lat)` and, where there is terrain, `world.elevation(lon,
-- lat)` answer as `ttymap.world` does.

local sail = require("plugin.boats.sail")

local M = {}

-- Metres between the points looked at, as the water's cells are wide.
local STEP = 40
M.REACH = 3000

local rings = {}

-- Offsets { east, north } within `reach` metres, nearest first.
local function offsets(reach)
    if rings[reach] then return rings[reach] end
    local out, n = {}, math.floor(reach / STEP)
    for i = -n, n do
        for j = -n, n do
            local d = math.sqrt(i * i + j * j) * STEP
            if d <= reach then out[#out + 1] = { i * STEP, j * STEP, d } end
        end
    end
    table.sort(out, function(a, b) return a[3] < b[3] end)
    rings[reach] = out
    return out
end

local function at(lon, lat, east, north)
    local lon2 = sail.move(lon, lat, 90, east)
    return sail.move(lon2, lat, 0, north)
end

-- Is there water all round `lon, lat` for `room` metres? nil where a tile
-- is missing. Where the terrain is known, the boat's water lies no higher
-- than the lowest water out to OPEN metres, as a quay the cells cover does.
local OPEN = 80
local function roomy(world, lon, lat, room)
    local low, high = math.huge, -math.huge
    local function ground(plon, plat) return world.elevation and world.elevation(plon, plat) end
    for b = 0, 315, 45 do
        local plon, plat = sail.move(lon, lat, b, room)
        local w = world.water(plon, plat)
        if w ~= true then return w end
        for _, p in ipairs({ { plon, plat }, { sail.move(lon, lat, b, room / 2) } }) do
            local e = ground(p[1], p[2])
            if e then high = math.max(high, e) end
        end
        local olon, olat = sail.move(lon, lat, b, OPEN)
        local e = world.water(olon, olat) == true and ground(olon, olat)
        if e then low = math.min(low, e) end
    end
    local e = ground(lon, lat)
    if e then high = math.max(high, e) end
    return high - math.max(low, 0) <= sail.BANK
end

-- Metres of water ahead along `bearing`, up to `far`.
local function ahead(world, lon, lat, bearing, far)
    local d = 0
    while d < far do
        if world.water(sail.move(lon, lat, bearing, d + 20)) ~= true then return d end
        d = d + 20
    end
    return far
end

-- The way from `lon, lat` with the most water ahead, `heading` if it has
-- enough; of ways alike, the nearest to `heading`.
local FAR, ENOUGH = 400, 200
function M.aim(world, lon, lat, heading)
    if ahead(world, lon, lat, heading, ENOUGH) >= ENOUGH then return heading end
    local best, most = heading, -1
    for k = 0, 23 do
        local off = (k % 2 == 0 and 1 or -1) * math.floor((k + 1) / 2) * 15
        local b = (heading + off) % 360
        local run = ahead(world, lon, lat, b, FAR)
        if run > most then
            best, most = b, run
        end
    end
    return best
end

--- The water nearest `lon, lat` within `reach` metres with `room` metres
--- of it all round, as { lon, lat, heading }, the heading aimed from
--- `heading`. Also whether any point nearer than it, or than `reach` when
--- there is none, has no tile loaded: then a nearer one may come.
function M.find(world, lon, lat, heading, room, reach)
    local unknown = false
    for _, o in ipairs(offsets(reach or M.REACH)) do
        local plon, plat = at(lon, lat, o[1], o[2])
        local w = world.water(plon, plat)
        if w == nil then
            unknown = true
        elseif w then
            local r = roomy(world, plon, plat, room)
            if r == nil then
                unknown = true
            elseif r then
                return { lon = plon, lat = plat, heading = M.aim(world, plon, plat, heading or 0) }, unknown
            end
        end
    end
    return nil, unknown
end

return M
