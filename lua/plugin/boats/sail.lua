-- plugin.boats.sail — how a boat moves on the water of the 3D map:
-- throttle, reverse and steering that answer at once; it heels into a
-- turn, lifts its bow with speed, slides a little sideways and slows when
-- the throttle is let go. The shore and buildings stop it: it slides along
-- them, and can always back or turn away.
--
-- It floats on the water areas and on the bands of water the 3D view
-- draws a river, canal or stream mapped as a line as, where one is wide
-- enough for it: down a valley it stands on the band and follows its slope.
--
-- `step` asks the world through `world.water(lon, lat)`,
-- `world.elevation(lon, lat)`, `world.wall(lon, lat, alt, heading,
-- distance, opts)`, `world.waterway(lon, lat)` and `world.deck(lon, lat)`,
-- as `ttymap.world` answers them, so a test can hand it a made-up world.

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
    channel = 12, -- the narrowest waterway drawn as a line it takes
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
-- shoulders, the beam and the stern's corners, `margin` metres out.
-- Metres kept off the shore, past the hull: the water's edge is drawn finer than it is known.
local MARGIN = 1.5
local function footprint(h, margin)
    local l, w = h.length / 2 + margin, h.width / 2 + margin
    return { { 0, 0 }, { l, 0 }, { l / 2, w }, { l / 2, -w }, { 0, w }, { 0, -w }, { -l, w }, { -l, -w } }
end

-- The margin on a band `width` metres across: a band's banks are known
-- exactly, and a narrow one leaves little room.
local function margin(h, width)
    if not width then return MARGIN end
    return clamp((width - h.width) / 4, 0.1, MARGIN)
end

-- Metres a band's fill is drawn at most over its ground: the terrain
-- higher than that hides it, and there it is a bank.
local BAND_LIFT = 3

-- Metres along its line either side of the gap two lines meeting end to end leave between their bands.
local SEAM = 1

-- The band of a waterway wide enough for it at a point: its width, its
-- surface and its line's bearing; nil off one or where none is known.
local function band(world, c, lon, lat)
    if not world.waterway then return nil end
    local w, top, bearing = world.waterway(lon, lat)
    if w == false and c.line then
        local w1, top1, bearing1 = world.waterway(M.move(lon, lat, c.line, SEAM))
        if w1 and world.waterway(M.move(lon, lat, c.line + 180, SEAM)) then
            w, top, bearing = w1, top1, bearing1
        end
    end
    if not w or w < c.h.channel then return nil end
    local e = world.elevation and world.elevation(lon, lat)
    if e and e > top + BAND_LIFT then return nil end
    return w, top, bearing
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
    if band(world, c, lon, lat) then return false end
    if world.water(lon, lat) ~= true then return true end
    local e = c.area and world.elevation(lon, lat)
    return e ~= nil and e > c.area + BANK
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

-- Whether what `wall` met at `top`, `d` metres along `bearing` from
-- `lon, lat`, is a deck: a boat passes under every bridge.
local function deck(world, lon, lat, bearing, d, top, r)
    if not world.deck then return false end
    for _, p in ipairs({ { d + r, 0 }, { d + r, r }, { d + r, -r }, { d, 0 } }) do
        local plon, plat = point(lon, lat, bearing, p[1], p[2])
        local on = world.deck(plon, plat, top + 0.01)
        if on and math.abs(on - top) < 0.05 then return true end
    end
    return false
end

-- Times a path is followed on past a deck it met.
local DECKS = 8

-- The bearing the wall it meets faces, or nil where none is in the way.
local function walled(world, c, bearing, m)
    local reach = m + c.h.length / 2
    local width = c.h.width + 0.4
    local lon, lat, from = c.lon, c.lat, 0
    for _ = 1, DECKS do
        local d, top, facing = world.wall(lon, lat, c.alt + WALL_AT, bearing, reach - from, { width = width })
        if not d then return nil end
        if not deck(world, lon, lat, bearing, d, top, width / 2) then
            -- Touching a wall it leaves.
            if from + d < 0.01 and math.cos(math.rad(bearing - facing)) >= 0 then return nil end
            return from + d < reach and facing or nil
        end
        local on = d + math.max(0.5, width / 2)
        from = from + on
        if from >= reach then return nil end
        lon, lat = M.move(lon, lat, bearing, on)
    end
    return nil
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
    local function try(along, d, banked)
        if d < 1e-4 then return nil end
        for k = 0, TURNS do
            for _, side in ipairs(k == 0 and { 0 } or { 1, -1 }) do
                local b = (along + side * k * FAN) % 360
                local dd = d * math.cos(math.rad(k * FAN))
                if fits(b, dd) then
                    c.lon, c.lat = M.move(c.lon, c.lat, b, dd)
                    if banked then return dd, b end
                    return dd * math.cos(math.rad(angle(b - bearing))), b
                end
            end
        end
    end
    if c.line ~= nil and not wall then
        -- Between a band's banks: along its line, the way it was going,
        -- keeping the way it makes along it, so it goes on round a bend.
        local along = c.line
        if math.cos(math.rad(bearing - along)) < 0 then along = (along + 180) % 360 end
        local gone, b = try(along, m * math.cos(math.rad(bearing - along)), true)
        if gone then return gone, b end
    end
    local into = wall and (wall + 180) % 360 or shore(world, c) or bearing
    local off = angle(bearing - into)
    local gone, b = try((into + (off >= 0 and 90 or -90)) % 360, m * math.abs(math.sin(math.rad(off))))
    if gone then return gone, b end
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

-- A band as drawn under the hull `ahead` metres along it: its surface, or
-- the terrain where that is higher, by `BAND_LIFT` at most; nil off it.
local function on_band(world, c, ahead)
    local lon, lat = point(c.lon, c.lat, c.heading, ahead, 0)
    local _, top = band(world, c, lon, lat)
    if not top then return nil end
    local e = world.elevation(lon, lat)
    return e and math.max(top, math.min(e, top + BAND_LIFT)) or top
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
-- Seconds its height takes to follow a band's surface.
local LINE_TAU, LINE_SETTLE = 0.05, 0.3
-- The most its course lags its heading.
local MAX_SLIP = 25

-- Moves boat `c` `dt` seconds on. Returns a notice or nil.
function M.step(c, dt, world, t)
    dt = math.min(dt, MAX_DT)
    if dt <= 0 then return end
    local h = c.h
    c.foot = c.foot or footprint(h, c.margin or MARGIN)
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
    c.blind = world.water(c.lon, c.lat) == nil or c.line ~= nil and world.waterway(c.lon, c.lat) == nil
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

    local w = world.water(c.lon, c.lat)
    -- On a band, in a water area too: there the cells may cover a steep valley.
    local width, line_top, line = band(world, c, c.lon, c.lat)
    c.line, c.width = line, width
    local keep = margin(h, width)
    if keep ~= c.margin then
        c.margin, c.foot = keep, footprint(h, keep)
    end
    -- The water area's surface, on a band too, so a band only adds water to what the area allows.
    local area = surface(world, c)
    if area then c.area = c.area and ease(c.area, area, dt, 2) or area end
    local slope = 0
    if line then
        -- On a band: its surface, down a valley too, and its slope.
        local half = h.length / 2
        local mid, bow, stern = on_band(world, c, 0), on_band(world, c, half), on_band(world, c, -half)
        c.surface = c.surface and ease(c.surface, line_top, dt, LINE_TAU) or line_top
        if bow and stern then slope = math.deg(math.atan(bow - stern, h.length)) end
        -- Coming onto it from a water area at another height, it rises or sinks to it.
        if not c.line_was and c.water and math.abs(mid - c.water) > 0.5 then c.settling = true end
        if c.settling and c.water and math.abs(mid - c.water) < 0.2 then c.settling = false end
        c.water = ease(c.water or mid, mid, dt, c.settling and LINE_SETTLE or LINE_TAU)
    else
        c.surface = c.area
        c.water = c.surface and ease(c.water or c.surface, drawn(world, c), dt, 0.3)
    end
    c.slope = ease(c.slope or slope, slope, dt, 0.25)
    c.line_was = line ~= nil
    c.aground = w ~= nil and not line and land(world, c, c.lon, c.lat)
    local pitch = c.pitch + c.slope
    c.alt = (c.water or 0) - lowest(c.hull, pitch, c.roll)
    c.wet = c.surface ~= nil and (w == true or line ~= nil)
    return notice
end

function M.pose(c)
    return {
        lon = c.lon,
        lat = c.lat,
        alt = c.alt,
        heading = c.heading,
        pitch = c.pitch + (c.slope or 0),
        roll = c.roll,
    }
end

return M
