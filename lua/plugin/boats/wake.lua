-- plugin.boats.wake — the foam a boat leaves: a white band from its stern
-- that widens and fades, and the two arms of a V spreading from it, on
-- water only. One unlit model, made again each step.

local M = {}

local M_PER_DEG = 6378137 * math.pi / 180
local LIFE = 3.5
local CAP = 160
local MIN_SPEED = 1.5
-- From white where it is new over into the water's color.
local AGES = { "#f2f8ff", "#cfe2f7", "#9fc0e8", "#7aa3d8" }
local KELVIN = math.tan(math.rad(19.5))
local LIFT = 0.05

local live = {}

local function hash(i)
    local x = math.sin(i * 12.9898) * 43758.5453
    return x - math.floor(x)
end

--- A wake `width` metres across at the stern.
function M.new(width)
    local w = { width = width, marks = {}, i = 0, n = 0 }
    live[w] = true
    return w
end

function M.clear(w)
    if w.model then w.model:remove() end
    w.model, w.marks, w.i, w.last = nil, {}, 0, nil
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
            -- Where the sea's terrain lies above the surface, the foam rides on it as the hull does.
            w.marks[w.i] = { x = sx, y = sy, z = (c.water or 0), h = h, t = w.clock, v = speed, n = w.n, len = gap }
            w.last = { sx, sy }
        end
    else
        w.last = nil
    end
    local faces, colors = {}, {}
    local base = c.surface or 0
    local cos = math.cos(math.rad(c.lat))
    local function wet(px, py)
        return ttymap.world.water(c.lon + (px - x) / (M_PER_DEG * cos), c.lat + (py - y) / M_PER_DEG) == true
    end
    for k = 0, #w.marks - 1 do
        local m = w.marks[(w.i - 1 - k) % #w.marks + 1]
        local age = w.clock - m.t
        if age >= LIFE then break end
        local life = age / LIFE
        local mfx, mfy = math.sin(m.h), math.cos(m.h)
        local rx, ry = mfy, -mfx
        local strong = math.min(1, m.v / 12)
        -- The band: wider and broken up as it ages.
        local half = w.width * (0.25 + 0.1 * strong) + age * (0.5 + 0.6 * strong)
        if hash(m.n) > 0.25 + life * 0.75 then
            local color = AGES[math.min(#AGES, 1 + math.floor(life * #AGES))]
            quad(
                faces,
                colors,
                color,
                m.x - x,
                m.y - y,
                m.z - base,
                mfx * m.len * 0.55,
                mfy * m.len * 0.55,
                rx * half,
                ry * half
            )
        end
        -- The V's arms, once it is moving.
        if m.v > 3 then
            local out = w.width * 0.5 + m.v * age * KELVIN
            for side = -1, 1, 2 do
                if hash(m.n * 3 + side) < 0.85 * (1 - life) then
                    local px, py = m.x + rx * side * out, m.y + ry * side * out
                    if wet(px, py) then
                        local len = m.len * 0.6
                        local ax, ay = (-mfx + rx * side * KELVIN) * len, (-mfy + ry * side * KELVIN) * len
                        local color = AGES[math.min(#AGES, 2 + math.floor(life * (#AGES - 1)))]
                        quad(
                            faces,
                            colors,
                            color,
                            px - x,
                            py - y,
                            m.z - base,
                            ax,
                            ay,
                            rx * 0.25 * w.width,
                            ry * 0.25 * w.width
                        )
                    end
                end
            end
        end
    end
    if w.model then w.model:remove() end
    w.model = nil
    if #faces > 0 then
        local ok, model = pcall(ttymap.map.add_model, {
            segments = {},
            faces = faces,
            face_colors = colors,
            unlit = true,
            color = AGES[1],
            lon = c.lon,
            lat = c.lat,
            alt = base + LIFT,
            sea = true,
        })
        if ok then w.model = model end
    end
end

return M
