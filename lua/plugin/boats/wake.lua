-- plugin.boats.wake — the foam a boat leaves: specks of white from its
-- stern that spread, thin out and fade into the water, and the two thin arms
-- of a V spreading from it, on water only. Each stretch of it is one unlit
-- model, made again only as it ages a step or comes into view, so a frame
-- sends few faces; each speck is a dot or two across where the camera stands.

local M = {}

local M_PER_DEG = 6378137 * math.pi / 180
local LIFE = 3.5
local CAP = 160
local MIN_SPEED = 1.5
-- From white where it is new over into the water's own blue.
local FOAM = { "#ffffff", "#eef4ff", "#d6e3ff", "#b7cbff", "#97b2ff", "#7a9cff" }
local KELVIN = math.tan(math.rad(19.5))
local LIFT = 0.05
-- Specks of one mark at the stern, at most, and how much of the band they cover.
local SPECKS = 140
local COVER = 0.5
-- Dots across a screen of the 3D view, as ttymap draws one 240 cells wide.
local DOTS = 480
-- Steps a stretch ages in over its life.
local STEPS = 7
-- Faces made again in one frame, at most; the rest wait for the next.
local BUDGET = 40
-- Halves of a stretch, each its own model, so that no one frame makes a whole one.
local PARTS = 2

local live = {}

-- Fixed noise, so a speck keeps its place each time its stretch is made again.
local NOISE = {}
for i = 1, 4096 do
    local x = math.sin(i * 12.9898) * 43758.5453
    NOISE[i] = x - math.floor(x)
end

local function hash(i) return NOISE[i % 4096 + 1] end

--- A wake `width` metres across at the stern.
function M.new(width)
    local w = { width = width, marks = {}, i = 0, n = 0 }
    live[w] = true
    return w
end

local function drop(m)
    for _, part in ipairs(m.parts) do
        if part.model then part.model:remove() end
        part.model, part.step, part.seen = nil, nil, nil
    end
end

function M.clear(w)
    for _, m in pairs(w.marks) do
        drop(m)
    end
    w.marks, w.i, w.last = {}, 0, nil
end

-- Takes every wake but `keep` off the map, as when the boat stops or another flies.
function M.clear_all(keep)
    for w in pairs(live) do
        if w ~= keep then
            M.clear(w)
            live[w] = nil
        end
    end
end

local function xy(w, lon, lat) return (lon - w.lon) * M_PER_DEG * math.cos(math.rad(w.lat)), (lat - w.lat) * M_PER_DEG end

-- A small square, `a` and `b` its half sides, at `cx, cy` and height `z`.
local function quad(faces, colors, color, cx, cy, z, ax, ay, bx, by)
    faces[#faces + 1] = {
        cx - ax - bx,
        cy - ay - by,
        z,
        cx + ax - bx,
        cy + ay - by,
        z,
        cx + ax + bx,
        cy + ay + by,
        z,
        cx - ax + bx,
        cy - ay + by,
        z,
    }
    colors[#colors + 1] = color
end

-- Where the camera stands in the wake's metres, which way it looks, and a dot's angle.
local function eye(w, c)
    local ok, cam = pcall(ttymap.map.camera)
    if not ok or type(cam) ~= "table" or not cam.eye then
        local x, y = xy(w, c.lon, c.lat)
        return { x = x, y = y, z = 10, fx = 0, fy = 0, dot = math.rad(45) / DOTS }
    end
    local x, y = xy(w, cam.lon, cam.lat)
    local h = math.rad(cam.heading or 0)
    return {
        x = x,
        y = y,
        z = (cam.alt or 10) - (c.surface or 0),
        fx = math.sin(h),
        fy = math.cos(h),
        dot = math.rad(cam.fov or 45) / DOTS,
    }
end

-- Half a speck's side at a point, or nil where the camera cannot see it.
local function half(cam, px, py, z)
    local dx, dy = px - cam.x, py - cam.y
    if dx * cam.fx + dy * cam.fy < 0 then return nil end
    return 0.5 * cam.dot * math.sqrt(dx * dx + dy * dy + (z - cam.z) ^ 2)
end

-- The model of half `p` of mark `m`, `age` seconds old, or nil where none of it shows; and its faces.
local function build(w, m, p, age, cam, base)
    local faces, colors = {}, {}
    local life = age / LIFE
    local z = m.z - base
    local mfx, mfy = math.sin(m.h), math.cos(m.h)
    local rx, ry = mfy, -mfx
    local strong = math.min(1, m.v / 12)
    local band = w.width * (0.3 + 0.12 * strong) + age * (0.45 + 0.55 * strong)
    if m.room then band = math.min(band, m.room) end
    local near = half(cam, m.x, m.y, z)
    if near then
        -- Fewer specks as it ages, so it breaks up as well as fading.
        local fill = (1 - life) ^ 1.6 * (0.45 + 0.55 * strong)
        local specks = (2 * band * m.len * COVER * fill) / (4 * near * near * 2.25)
        specks = math.floor(math.min(SPECKS * fill, specks) + 0.5)
        for j = p, specks, PARTS do
            local u, r = hash(m.n * 131 + j), hash(m.n * 29 + j * 13)
            -- Two draws make the middle of the band the densest.
            local v = (hash(m.n * 71 + j * 7) + hash(m.n * 53 + j * 11)) / 2
            local along, across = (u - 0.5) * m.len, (2 * v - 1) * band * (0.55 + 0.45 * life)
            local px, py = mfx * along + rx * across, mfy * along + ry * across
            local s = half(cam, m.x + px, m.y + py, z)
            if s then
                s = s * (1 + r)
                local shade = math.min(#FOAM, 1 + math.floor((life * 0.85 + r * 0.3) * #FOAM))
                quad(faces, colors, FOAM[shade], px, py, z, mfx * s, mfy * s, rx * s, ry * s)
            end
        end
    end
    -- The V's arms, once it is moving: thin broken lines.
    if m.v > 3 and p == 1 then
        local out = w.width * 0.5 + m.v * age * KELVIN
        if m.room then out = math.min(out, m.room) end
        local cos = math.cos(math.rad(w.lat))
        for side = -1, 1, 2 do
            if hash(m.n * 3 + side) < 0.9 * (1 - life) then
                local px, py = rx * side * out, ry * side * out
                local s = half(cam, m.x + px, m.y + py, z)
                local lon, lat = w.lon + (m.x + px) / (M_PER_DEG * cos), w.lat + (m.y + py) / M_PER_DEG
                if s and (m.room or ttymap.world.water(lon, lat) == true) then
                    local ax, ay = -mfx + rx * side * KELVIN, -mfy + ry * side * KELVIN
                    local norm = math.sqrt(ax * ax + ay * ay)
                    ax, ay = ax / norm, ay / norm
                    local len = math.max(s, m.len * 0.3 * (1 - life))
                    local shade = math.min(#FOAM, 2 + math.floor(life * (#FOAM - 1)))
                    quad(faces, colors, FOAM[shade], px, py, z, ax * len, ay * len, ay * s, -ax * s)
                end
            end
        end
    end
    if #faces == 0 then return nil, 0 end
    local cos = math.cos(math.rad(w.lat))
    local ok, model = pcall(ttymap.map.add_model, {
        segments = {},
        faces = faces,
        face_colors = colors,
        unlit = true,
        color = FOAM[1],
        lon = w.lon + m.x / (M_PER_DEG * cos),
        lat = w.lat + m.y / M_PER_DEG,
        alt = base + LIFT,
        sea = true,
    })
    return ok and model or nil, #faces
end

-- `c` is the boat as plugin.boats.sail moves it.
function M.step(w, c, dt)
    w.clock = (w.clock or 0) + dt
    if not w.lon then
        w.lon, w.lat = c.lon, c.lat
    end
    local h = math.rad(c.heading)
    local fx, fy = math.sin(h), math.cos(h)
    local x, y = xy(w, c.lon, c.lat)
    local stern = c.h.length / 2
    local sx, sy = x - fx * stern, y - fy * stern
    local gap = math.max(1.5, w.width * 0.5)
    local speed = math.abs(c.speed)
    if c.wet and speed >= MIN_SPEED then
        if not w.last or math.sqrt((sx - w.last[1]) ^ 2 + (sy - w.last[2]) ^ 2) >= gap then
            w.i = w.i % CAP + 1
            w.n = w.n + 1
            if w.marks[w.i] then drop(w.marks[w.i]) end
            -- Where the sea's terrain lies above the surface, the foam rides on it as the hull does.
            w.marks[w.i] = {
                x = sx,
                y = sy,
                z = (c.water or 0),
                h = h,
                t = w.clock,
                v = speed,
                n = w.n,
                len = gap,
                -- On a band, the foam stays between its banks.
                room = c.width and math.max(0.2, c.width / 2 - 0.5),
                parts = { {}, {} },
            }
            w.last = { sx, sy }
        end
    else
        w.last = nil
    end
    local base = c.surface or 0
    local cam = eye(w, c)
    local budget = BUDGET
    for k = 0, #w.marks - 1 do
        local m = w.marks[(w.i - 1 - k) % #w.marks + 1]
        local age = w.clock - m.t
        if age >= LIFE then
            if not m.parts[1].step and not m.parts[2].step then break end
            drop(m)
        else
            local step = math.floor(age / LIFE * STEPS)
            local reach = w.width + m.v * age * KELVIN
            local seen = (m.x - cam.x) * cam.fx + (m.y - cam.y) * cam.fy > -reach
            for p, part in ipairs(m.parts) do
                if (step ~= part.step or seen ~= part.seen) and budget > 0 then
                    part.step, part.seen = step, seen
                    if part.model then part.model:remove() end
                    part.model = nil
                    if seen then
                        local made
                        part.model, made = build(w, m, p, age, cam, base)
                        budget = budget - made
                    end
                end
            end
        end
    end
end

return M
