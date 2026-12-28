-- plugin.boats.sail — how a boat moves on the water of the 3D map:
-- throttle, reverse and steering that answer at once; it heels into a
-- turn, lifts its bow with speed, slides a little sideways and slows when
-- the throttle is let go. The shore and buildings stop it: it slides along
-- them, and can always back or turn away.
--
-- `step` asks the world through `world.water(lon, lat)`,
-- `world.elevation(lon, lat)` and `world.wall(lon, lat, alt, heading,
-- distance, opts)`, as `ttymap.world` answers them, so a test can hand it
-- a made-up world.

local held = require("ttymap.held")

local M = {}

local R = 6378137

local function clamp(x, lo, hi) return math.max(lo, math.min(hi, x)) end
local function ease(x, to, dt, tau) return x + (to - x) * (1 - math.exp(-dt / tau)) end
local function angle(a) return (a + 180) % 360 - 180 end

function M.move(lon, lat, bearing, m)
    local b = math.rad(bearing)
    return lon + math.deg(m * math.sin(b) / (R * math.cos(math.rad(lat)))), lat + math.deg(m * math.cos(b) / R)
end

function M.distance(a, b)
    local dx = (b.lon - a.lon) * math.cos(math.rad(a.lat)) * math.rad(R)
    return math.sqrt(dx * dx + ((b.lat - a.lat) * math.rad(R)) ^ 2)
end

-- Keys, as `ttymap.held` tells them: a tapped steer is short, so a tap
-- aims, and the throttle and reverse rule each other out.
local STEER_TAP = 0.15
local LEVER = { throttle = "reverse", reverse = "throttle" }

function M.new_input() return held.new({ tap = { steer = STEER_TAP }, carry = { steer = 0 } }) end

-- A press of `axis` (`sign` +1, or -1 for steering left) at time `t`.
function M.press(input, axis, sign, t, releases)
    if releases then
        input:down(axis, sign)
        return
    end
    input:press(axis, sign, t)
    if LEVER[axis] then input:forget(LEVER[axis]) end
end

function M.release(input, axis, sign) input:up(axis, sign) end

function M.value(input, axis, t) return input:value(axis, t) end

-- Handling, overridden by each boat: m/s², m/s, degrees, seconds, metres.
M.DEFAULTS = {
    accel = 5, -- at a standstill; falls off towards `top`
    top = 25,
    reverse_accel = 2.5,
    reverse_top = 5,
    stop = 6, -- the reverse's pull against headway
    coast = 2.5, -- seconds the speed takes to fall by two thirds, throttle let go
    turn = 45, -- degrees a second at full rudder, at `turn_speed` and over
    turn_speed = 8,
    pivot = 0.35, -- the share of `turn` at a standstill
    grip = 9, -- the most sideways acceleration a turn asks for
    yaw_tau = 0.12,
    slip_tau = 0.3, -- how long its course takes to follow its heading
    heel = 14, -- degrees it heels at `grip`
    lift = 5, -- degrees its bow lifts when it is up to speed
    plane_speed = 9, -- where the bow is highest; it settles a little past it
    length = 7.5,
    width = 2.5,
}

function M.handling(h)
    local out = {}
    for k, v in pairs(M.DEFAULTS) do
        out[k] = v
    end
    for k, v in pairs(h or {}) do
        out[k] = v
    end
    return out
end

-- `hull`: the points of its drawing, { x, y, z } in metres, for how high
-- it stands so its lowest point is at the surface; nil keeps its origin there.
function M.new(at, handling, hull)
    local c = {
        lon = at.lon,
        lat = at.lat,
        heading = at.heading or 0,
        speed = 0,
        course = at.heading or 0,
        yaw = 0,
        pitch = 0,
        roll = 0,
        h = M.handling(handling),
        hull = hull or {},
        input = M.new_input(),
    }
    -- Not known until the ground under it is: a lake may stand high.
    c.alt = at.ground and math.max(at.ground, 0) or 0
    return c
end

-- Points round the hull, as { ahead, right } in metres: the bow, its
-- shoulders, the beam and the stern's corners.
-- Metres kept off the shore, past the hull: the water's edge is drawn finer than it is known.
local MARGIN = 1.5
local function footprint(h)
    local l, w = h.length / 2 + MARGIN, h.width / 2 + MARGIN
    return { { 0, 0 }, { l, 0 }, { l / 2, w }, { l / 2, -w }, { 0, w }, { 0, -w }, { -l, w }, { -l, -w } }
end

local function point(lon, lat, heading, ahead, right)
    if ahead == 0 and right == 0 then return lon, lat end
    local d = math.sqrt(ahead * ahead + right * right)
    return M.move(lon, lat, heading + math.deg(math.atan(right, ahead)), d)
end

-- How much of the hull at `lon, lat` facing `heading` is not known to be on
-- water: the points on land or where no tile is loaded, and whether its
-- middle is one of them.
-- Metres over the water's surface where the ground is a quay or a bank:
-- the water's cells reach over them, the terrain does not.
local BANK = 1.5
M.BANK = BANK

local function land(world, c, lon, lat)
    if world.water(lon, lat) ~= true then return true end
    local e = c.surface and world.elevation(lon, lat)
    return e ~= nil and e > c.surface + BANK
end

local function dry(world, c, lon, lat, heading)
    local n, mid = 0, false
    for i, p in ipairs(c.foot) do
        if land(world, c, point(lon, lat, heading, p[1], p[2])) then
            n = n + 1
            if i == 1 then mid = true end
        end
    end
    return n, mid
end

M.dry = dry

-- Metres over the surface walls are met at: a pier or a building standing
-- in the water stops it, a bridge's deck over it does not.
local WALL_AT = 1

-- The bearing the wall it meets faces, or nil where none is in the way.
local function walled(world, c, bearing, m)
    local reach = m + c.h.length / 2
    local d, _, facing = world.wall(c.lon, c.lat, c.alt + WALL_AT, bearing, reach, { width = c.h.width + 0.4 })
    if not d then return nil end
    -- Touching a wall it leaves.
    if d < 0.01 and math.cos(math.rad(bearing - facing)) >= 0 then return nil end
    return d < reach and facing or nil
end

-- The bearing from the boat to the land round it: the mean of the ways
-- that meet land at its bow's reach, or nil where none does.
local function shore(world, c)
    local r = c.h.length / 2 + MARGIN + 3
    local x, y = 0, 0
    for b = 0, 337.5, 22.5 do
        if land(world, c, M.move(c.lon, c.lat, b, r)) then
            x, y = x + math.sin(math.rad(b)), y + math.cos(math.rad(b))
        end
    end
    if x * x + y * y < 1e-6 then return nil end
    return math.deg(math.atan(x, y)) % 360
end

-- Ways tried round the line along what stops it, each this many degrees further.
local FAN, TURNS = 10, 3

-- Moves `c` `m` metres along `bearing` where water lets it, sliding along
-- the shore and walls: only as far as the way runs along them, so met
-- head on, it stops. Returns the metres it went along `bearing` and the
-- bearing it slid along, or nil.
local function slide(world, c, bearing, m)
    local was = dry(world, c, c.lon, c.lat, c.heading)
    local wall
    local function fits(b, d)
        local lon, lat = M.move(c.lon, c.lat, b, d)
        local n, mid = dry(world, c, lon, lat, c.heading)
        if mid or n > was then return false end
        wall = walled(world, c, b, d)
        return wall == nil
    end
    if fits(bearing, m) then
        c.lon, c.lat = M.move(c.lon, c.lat, bearing, m)
        return m, nil
    end
    local into = wall and (wall + 180) % 360 or shore(world, c) or bearing
    local off = angle(bearing - into)
    local d = m * math.abs(math.sin(math.rad(off)))
    if d < 1e-4 then return 0, nil end
    local along = (into + (off >= 0 and 90 or -90)) % 360
    for k = 0, TURNS do
        for _, side in ipairs(k == 0 and { 0 } or { 1, -1 }) do
            local b = (along + side * k * FAN) % 360
            local dd = d * math.cos(math.rad(k * FAN))
            if fits(b, dd) then
                c.lon, c.lat = M.move(c.lon, c.lat, b, dd)
                return dd * math.cos(math.rad(angle(b - bearing))), b
            end
        end
    end
    return 0, nil
end

-- The water's surface under it: the lowest ground on water round it, out
-- to where open water is, so a quay or a lake's shore does not lift it;
-- the sea where the terrain is under it.
local AROUND = { 0, 40, 80 }
local function surface(world, c)
    local low
    for _, d in ipairs(AROUND) do
        for b = 0, d == 0 and 0 or 315, 45 do
            local lon, lat = M.move(c.lon, c.lat, b, d)
            if world.water(lon, lat) == true then
                local e = world.elevation(lon, lat)
                if e and (not low or e < low) then low = e end
            end
        end
    end
    return low and math.max(low, 0)
end

-- The water as the 3D view draws it under the hull: the terrain, a little
-- over the surface near a shore, so the hull is not drawn under it.
local function drawn(world, c)
    local top = c.surface
    for _, p in ipairs({ { 0, 0 }, { c.h.length / 2, 0 }, { -c.h.length / 2, 0 } }) do
        local e = world.elevation(point(c.lon, c.lat, c.heading, p[1], p[2]))
        if e then top = math.max(top, math.min(e, c.surface + BANK)) end
    end
    return top
end

-- The lowest point of its hull posed `pitch` and `roll`, under its origin.
local function lowest(hull, pitch, roll)
    local sp, cp = math.sin(math.rad(pitch)), math.cos(math.rad(pitch))
    local sr, cr = math.sin(math.rad(roll)), math.cos(math.rad(roll))
    local least = 0
    for _, q in ipairs(hull) do
        least = math.min(least, q[2] * sp + (q[3] * cr - q[1] * sr) * cp)
    end
    return least
end

local MAX_DT = 0.1
-- The most its course lags its heading.
local MAX_SLIP = 25

-- Moves boat `c` `dt` seconds on. Returns a notice or nil.
function M.step(c, dt, world, t)
    dt = math.min(dt, MAX_DT)
    if dt <= 0 then return end
    local h = c.h
    c.foot = c.foot or footprint(h)
    local throttle, back, steer =
        M.value(c.input, "throttle", t), M.value(c.input, "reverse", t), M.value(c.input, "steer", t)
    local v = c.speed

    local a = 0
    if throttle ~= 0 then
        a = v < 0 and h.stop or h.accel * math.max(0, 1 - (math.max(0, v) / h.top) ^ 2)
    elseif back ~= 0 then
        a = v > 0.3 and -h.stop or -h.reverse_accel * math.max(0, 1 - (math.max(0, -v) / h.reverse_top) ^ 2)
    end
    local nv = v + a * dt
    if throttle == 0 then
        -- Let go, the water takes its way off: soon, and to a stop.
        nv = nv * math.exp(-dt / h.coast)
        if back == 0 then nv = nv - clamp(nv, -0.3 * dt, 0.3 * dt) end
    end
    if v > 0 and nv < 0 and back ~= 0 and throttle == 0 and v > 0.3 then nv = 0 end
    c.speed = clamp(nv, -h.reverse_top, h.top)

    -- Rudder: full at `turn_speed`, some at a standstill, no more than grip allows fast.
    local s = math.abs(c.speed)
    local rate = h.turn * math.min(1, h.pivot + (1 - h.pivot) * s / h.turn_speed)
    if s > 1 then rate = math.min(rate, math.deg(h.grip / s)) end
    local want = steer * rate * (c.speed < -0.3 and -1 or 1)
    c.yaw = ease(c.yaw, want, dt, h.yaw_tau)
    c.heading = (c.heading + c.yaw * dt) % 360

    -- Its way lags its heading: it slides out of a turn, more the faster.
    local lag = clamp(angle(c.heading - c.course), -MAX_SLIP, MAX_SLIP)
    c.course = (c.heading - lag * math.exp(-dt / h.slip_tau)) % 360
    local skid = math.abs(math.sin(math.rad(angle(c.heading - c.course))))
    c.speed = c.speed * (1 - 0.6 * skid * dt)

    local g = c.speed * math.rad(c.yaw)
    c.roll = ease(c.roll, clamp(g / h.grip, -1.2, 1.2) * h.heel, dt, 0.25)
    local up = math.min(1, math.max(0, c.speed) / h.plane_speed)
    local past = clamp((c.speed - h.plane_speed) / math.max(1, h.top - h.plane_speed), 0, 1)
    c.pitch = ease(c.pitch, h.lift * up * (1 - 0.4 * past) + (a > 0 and 0.15 * h.lift or 0), dt, 0.5)

    local m = c.speed * dt
    local notice
    c.blind = world.water(c.lon, c.lat) == nil
    local way = m >= 0 and c.course or (c.course + 180) % 360
    if m ~= 0 and not c.blind then
        local gone, along = slide(world, c, way, math.abs(m))
        local kept = gone / math.abs(m)
        if kept < 0.999 then
            if kept < 0.5 and math.abs(c.speed) > 6 then notice = along and "ran along the shore" or "hit the shore" end
            c.speed = c.speed * clamp(kept, 0, 1)
            if along then
                local face = m > 0 and along or along + 180
                c.heading = (c.heading + angle(face - c.heading) * (1 - math.exp(-dt / 0.2))) % 360
                c.course = face % 360
            end
        end
    elseif c.blind then
        c.speed = 0
    end

    local top = surface(world, c)
    if top then c.surface = c.surface and ease(c.surface, top, dt, 2) or top end
    local w = world.water(c.lon, c.lat)
    c.aground = w == false or w == true and land(world, c, c.lon, c.lat)
    c.water = c.surface and ease(c.water or c.surface, drawn(world, c), dt, 0.3)
    c.alt = (c.water or 0) - lowest(c.hull, c.pitch, c.roll)
    c.wet = c.surface ~= nil and world.water(c.lon, c.lat) == true
    return notice
end

function M.pose(c) return { lon = c.lon, lat = c.lat, alt = c.alt, heading = c.heading, pitch = c.pitch, roll = c.roll } end

return M
