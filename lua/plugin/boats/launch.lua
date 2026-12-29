-- plugin.boats.launch — where a boat starts: the water nearest a point
-- with room for it, and the way from there with the most water ahead; or
-- the middle of the nearest band of a waterway wide enough for it, along it.
-- `world.water(lon, lat)`, `world.waterway(lon, lat)` and, where there is
-- terrain, `world.elevation(lon, lat)` answer as `ttymap.world` does.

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

-- Metres between the lines a band is looked for along, and how far; nearer
-- than `SURE`, a point with no tile loaded means a band may yet come there.
local LINES = 40
M.LINE_REACH = 2000
local SURE = 300

local function wide(world, lon, lat, channel)
    local w, top, bearing = world.waterway(lon, lat)
    if w == nil then return nil end
    if w and w >= channel then return w, top, bearing end
    return false
end

-- The middle of the band at `lon, lat`, `width` metres across a line
-- running along `bearing`.
local function middle(world, lon, lat, bearing, width, channel)
    local step = math.max(0.2, width / 40)
    local function edge(side)
        local d = 0
        while d < width do
            local plon, plat = sail.move(lon, lat, bearing + side * 90, d + step)
            if not wide(world, plon, plat, channel) then return d end
            d = d + step
        end
        return d
    end
    local right, left = edge(1), edge(-1)
    return sail.move(lon, lat, bearing + 90, (right - left) / 2)
end

-- Is there band or water `length` metres along `bearing` both ways?
local function fits(world, lon, lat, bearing, length, channel)
    for _, d in ipairs({ length / 2 + 1, -(length / 2 + 1) }) do
        local plon, plat = sail.move(lon, lat, bearing, d)
        if not wide(world, plon, plat, channel) and world.water(plon, plat) ~= true then return false end
    end
    return true
end

-- Metres the band runs on from `lon, lat` along `bearing`, following its
-- line, up to `far`.
local function run(world, lon, lat, bearing, channel, far)
    local d = 0
    while d < far do
        local w, _, b = wide(world, lon, lat, channel)
        if not w then return d end
        if math.cos(math.rad(b - bearing)) < 0 then b = (b + 180) % 360 end
        bearing = b
        lon, lat = sail.move(lon, lat, bearing, 5)
        d = d + 5
    end
    return far
end

-- The way along a band's line from `lon, lat` that is nearest `heading`,
-- unless the band runs on less that way.
local ROOM = 150
local function along(world, lon, lat, bearing, heading, channel)
    local ways = { bearing, (bearing + 180) % 360 }
    if math.cos(math.rad(ways[2] - heading)) > 0 then ways = { ways[2], ways[1] } end
    local first = run(world, lon, lat, ways[1], channel, ROOM)
    if first >= ROOM then return ways[1] end
    return run(world, lon, lat, ways[2], channel, ROOM) > first and ways[2] or ways[1]
end

--- The middle of the nearest band of a waterway at least `channel` metres
--- wide within `reach` metres where a hull `length` metres long fits along
--- it, as { lon, lat, heading, distance }, facing the way along it nearest
--- `heading` unless it ends sooner that way. It looks along lines east
--- and north `LINES` apart, so a band shorter than that may be missed.
--- Also whether a nearer one may come with its tiles within `SURE` metres,
--- and whether any nearer point has no tile loaded at all.
function M.find_line(world, lon, lat, heading, channel, length, reach)
    if not world.waterway then return nil, false, false end
    reach = reach or M.LINE_REACH
    local step = math.max(1.5, channel * 0.6)
    local east1 = sail.move(lon, lat, 90, 1) - lon
    local _, north1 = sail.move(lon, lat, 0, 1)
    north1 = north1 - lat
    local n = math.floor(reach / LINES)
    local order = {}
    for k = -n, n do
        order[#order + 1] = k
    end
    table.sort(order, function(a, b) return math.abs(a) < math.abs(b) end)
    local best, found, unknown, unseen = reach, nil, false, false
    for _, k in ipairs(order) do
        local o = k * LINES
        if math.abs(o) >= best then break end
        local span = math.sqrt(math.max(0, best * best - o * o))
        for _, across in ipairs({ true, false }) do
            for t = -span, span, step do
                local east, north = t, o
                if not across then
                    east, north = o, t
                end
                local d = math.sqrt(east * east + north * north)
                if d < best then
                    local plon, plat = lon + east * east1, lat + north * north1
                    local w, _, bearing = wide(world, plon, plat, channel)
                    if w == nil then
                        unseen = true
                        if d < SURE then unknown = true end
                    elseif w then
                        local mlon, mlat = middle(world, plon, plat, bearing, w, channel)
                        if fits(world, mlon, mlat, bearing, length, channel) then
                            local way = along(world, mlon, mlat, bearing, heading or 0, channel)
                            best, found = d, { lon = mlon, lat = mlat, heading = way, distance = d }
                        end
                    end
                end
            end
        end
    end
    return found, unknown, unseen
end

--- The nearest of the water with `room` metres all round and the band
--- of a waterway as `find_line` finds it, for a boat of `boat.channel`
--- and `boat.length`; whether a nearer one may come; and whether any
--- point nearer has no tile loaded. While nearer water may come, it is
--- a band nearer than any water still coming, or nothing until `settle`.
function M.spot(world, lon, lat, heading, room, boat, reach, settle)
    local area, unknown = M.find(world, lon, lat, heading, room, reach)
    local far = area and sail.distance({ lon = lon, lat = lat }, area) or math.huge
    local line, missing, unseen =
        M.find_line(world, lon, lat, heading, boat.channel, boat.length, math.min(far, reach or M.LINE_REACH))
    if unknown and not settle then
        if line and not missing and not select(2, M.find(world, lon, lat, heading, room, line.distance)) then
            return line, false, false
        end
        return area, true, true
    end
    return line or area, unknown or missing, unknown or unseen
end

return M
