-- plugin.boats.model — the boats' drawings, in metres: x right, y ahead,
-- z up, the origin on the waterline in the middle of the hull.
--
-- A hull is lofted through cross-sections along its length; each section
-- is a ring from the right gunwale down over the keel to the left gunwale.

local M = {}

local function seg(out, a, b) out[#out + 1] = { a[1], a[2], a[3], b[1], b[2], b[3] } end

local function face(faces, colors, color, pts)
    local f = {}
    for _, p in ipairs(pts) do
        f[#f + 1] = p[1]
        f[#f + 1] = p[2]
        f[#f + 1] = p[3]
    end
    faces[#faces + 1] = f
    colors[#colors + 1] = color
end

-- A flat rectangle across the boat at y from (x0, z0) to (x1, z1).
local function across(faces, colors, color, y, x0, z0, x1, z1)
    face(faces, colors, color, { { x0, y, z0 }, { x1, y, z0 }, { x1, y, z1 }, { x0, y, z1 } })
end

-- A flat rectangle at side x from (y0, z0) to (y1, z1).
local function side(faces, colors, color, x, y0, z0, y1, z1)
    face(faces, colors, color, { { x, y0, z0 }, { x, y1, z0 }, { x, y1, z1 }, { x, y0, z1 } })
end

-- A box from (x0, y0, z0) to (x1, y1, z1): its four sides and its top,
-- `top` coloring the top if given.
local function box(faces, colors, color, x0, y0, z0, x1, y1, z1, top)
    across(faces, colors, color, y1, x0, z0, x1, z1)
    across(faces, colors, color, y0, x0, z0, x1, z1)
    side(faces, colors, color, x0, y0, z0, y1, z1)
    side(faces, colors, color, x1, y0, z0, y1, z1)
    face(faces, colors, top or color, { { x0, y0, z1 }, { x1, y0, z1 }, { x1, y1, z1 }, { x0, y1, z1 } })
end

-- The ring of section { y, gunwale half-beam, gunwale z, chine half-beam,
-- chine z, keel z }.
local function ring(s)
    local y, bw, zg, cw, zc, zk = s[1], s[2], s[3], s[4], s[5], s[6]
    return { { bw, y, zg }, { cw, y, zc }, { 0, y, zk }, { -cw, y, zc }, { -bw, y, zg } }
end

-- The hull through `sections`, stern first; `paint(i, k)` colors the band
-- between ring points k and k+1 of the stretch after section i (1, 4 the
-- topsides, 2, 3 the bottom). Returns the rings.
local function hull(sections, paint, faces, colors, segs)
    local rings = {}
    for i, s in ipairs(sections) do
        rings[i] = ring(s)
    end
    for i = 1, #rings - 1 do
        local a, b = rings[i], rings[i + 1]
        for k = 1, 4 do
            face(faces, colors, paint(i, k), { a[k], b[k], b[k + 1], a[k + 1] })
        end
        seg(segs, a[1], b[1])
        seg(segs, a[5], b[5])
        seg(segs, a[2], b[2])
        seg(segs, a[4], b[4])
    end
    return rings
end

-- A deck over the rings from `i` to `j`, flat at each ring's gunwales.
local function deck(faces, colors, color, rings, i, j)
    for k = i, j - 1 do
        local a, b = rings[k], rings[k + 1]
        face(faces, colors, color, { a[1], b[1], b[5], a[5] })
    end
end

local function circle(x, y, z, r, n, plane)
    local pts = {}
    for i = 0, n - 1 do
        local t = i * 2 * math.pi / n
        if plane == "y" then
            pts[#pts + 1] = { x + r * math.cos(t), y, z + r * math.sin(t) }
        else
            pts[#pts + 1] = { x, y + r * math.cos(t), z + r * math.sin(t) }
        end
    end
    return pts
end

local GLASS = "#1d2733"

-- A white runabout with a deep-V hull and a blue stripe: a raked
-- windscreen over the cockpit, two seats, a sun deck on the bow and a
-- black outboard on the transom.
function M.speedboat()
    local faces, colors, segs = {}, {}, {}
    local WHITE, BLUE, BOTTOM = "#f2f3f0", "#1f4fa8", "#c8ccd0"
    local S = {
        { -3.55, 1.22, 1.05, 1.05, 0.25, 0.00 },
        { -1.50, 1.25, 1.10, 1.08, 0.25, 0.00 },
        { 0.80, 1.22, 1.18, 1.00, 0.30, 0.02 },
        { 2.40, 0.95, 1.25, 0.65, 0.45, 0.12 },
        { 3.45, 0.40, 1.32, 0.18, 0.80, 0.55 },
        { 3.85, 0.05, 1.36, 0.03, 1.20, 1.10 },
    }
    local rings = hull(S, function(_, k)
        if k == 2 or k == 3 then return BOTTOM end
        return WHITE
    end, faces, colors, segs)
    -- The stripe along both sides under the gunwale.
    for _, sx in ipairs({ -1, 1 }) do
        for i = 1, #rings - 2 do
            local a, b = rings[i][sx > 0 and 1 or 5], rings[i + 1][sx > 0 and 1 or 5]
            local function at(p, k) return { p[1] + sx * 0.02, p[2], p[3] - k } end
            face(faces, colors, BLUE, { at(a, 0.25), at(b, 0.25), at(b, 0.42), at(a, 0.42) })
        end
    end
    -- The transom, the cockpit sole and the sun deck forward.
    local t = rings[1]
    face(faces, colors, WHITE, { t[1], t[2], t[3], t[4], t[5] })
    face(
        faces,
        colors,
        BLUE,
        { { 1.22, -3.56, 0.80 }, { -1.22, -3.56, 0.80 }, { -1.18, -3.56, 0.62 }, { 1.18, -3.56, 0.62 } }
    )
    face(
        faces,
        colors,
        "#3a3f45",
        { { 1.05, -3.2, 0.62 }, { 1.05, 0.9, 0.62 }, { -1.05, 0.9, 0.62 }, { -1.05, -3.2, 0.62 } }
    )
    deck(faces, colors, WHITE, rings, 3, 6)
    deck(faces, colors, WHITE, rings, 1, 2)
    -- The windscreen, raked back over the cockpit's fore end.
    face(
        faces,
        colors,
        GLASS,
        { { 1.10, 0.85, 1.18 }, { -1.10, 0.85, 1.18 }, { -0.95, 0.35, 1.62 }, { 0.95, 0.35, 1.62 } }
    )
    seg(segs, { 1.10, 0.85, 1.18 }, { 0.95, 0.35, 1.62 })
    seg(segs, { -1.10, 0.85, 1.18 }, { -0.95, 0.35, 1.62 })
    seg(segs, { 0.95, 0.35, 1.62 }, { -0.95, 0.35, 1.62 })
    -- Two seats and a bench across the stern.
    for _, x in ipairs({ -0.55, 0.55 }) do
        box(faces, colors, "#e9e4d8", x - 0.3, -0.6, 0.62, x + 0.3, -0.05, 1.05)
        across(faces, colors, "#e9e4d8", -0.62, x - 0.3, 1.05, x + 0.3, 1.55)
    end
    box(faces, colors, "#e9e4d8", -1.05, -3.2, 0.62, 1.05, -2.5, 1.00)
    -- The outboard: a black cowl on the transom, its leg down to the water.
    box(faces, colors, "#16181a", -0.32, -4.25, 0.85, 0.32, -3.60, 1.55, "#2a2d31")
    box(faces, colors, "#16181a", -0.12, -4.05, -0.05, 0.12, -3.75, 0.85)
    seg(segs, { -0.32, -4.25, 1.55 }, { 0.32, -4.25, 1.55 })
    face(
        faces,
        colors,
        "#c8161d",
        { { -0.33, -4.26, 1.30 }, { 0.33, -4.26, 1.30 }, { 0.33, -4.26, 1.40 }, { -0.33, -4.26, 1.40 } }
    )
    -- A rail round the bow.
    for _, sx in ipairs({ -1, 1 }) do
        seg(segs, { sx * 0.9, 2.5, 1.55 }, { sx * 0.15, 3.7, 1.62 })
        seg(segs, { sx * 0.9, 2.5, 1.25 }, { sx * 0.9, 2.5, 1.55 })
    end
    return segs, faces, colors
end

-- A yellow and black jet ski with its rider: a short planing hull, a
-- saddle, handlebars and the rider in a red jacket and white helmet.
function M.jet_ski()
    local faces, colors, segs = {}, {}, {}
    local YEL, BLACK, BOTTOM = "#f2c200", "#151515", "#2a2d31"
    local S = {
        { -1.55, 0.55, 0.55, 0.52, 0.12, 0.00 },
        { -0.40, 0.60, 0.60, 0.56, 0.12, 0.00 },
        { 0.80, 0.55, 0.65, 0.45, 0.18, 0.05 },
        { 1.45, 0.30, 0.72, 0.18, 0.35, 0.30 },
        { 1.75, 0.04, 0.78, 0.02, 0.65, 0.60 },
    }
    local rings = hull(S, function(i, k)
        if k == 2 or k == 3 then return BOTTOM end
        return i >= 3 and YEL or BLACK
    end, faces, colors, segs)
    local t = rings[1]
    face(faces, colors, BLACK, { t[1], t[2], t[3], t[4], t[5] })
    deck(faces, colors, YEL, rings, 1, 5)
    -- The nose cover rising to the handlebars, and the saddle behind.
    face(
        faces,
        colors,
        YEL,
        { { 0.48, 0.30, 0.60 }, { -0.48, 0.30, 0.60 }, { -0.25, 0.75, 0.95 }, { 0.25, 0.75, 0.95 } }
    )
    face(
        faces,
        colors,
        YEL,
        { { 0.25, 0.75, 0.95 }, { -0.25, 0.75, 0.95 }, { -0.05, 1.55, 0.75 }, { 0.05, 1.55, 0.75 } }
    )
    box(faces, colors, BLACK, -0.22, -1.20, 0.55, 0.22, 0.30, 0.82)
    -- The handlebars.
    seg(segs, { -0.38, 0.55, 1.05 }, { 0.38, 0.55, 1.05 })
    seg(segs, { 0, 0.62, 0.92 }, { 0, 0.55, 1.05 })
    -- The jet's nozzle under the stern.
    face(faces, colors, "#55595d", circle(0, -1.57, 0.12, 0.09, 8, "y"))
    -- The rider: legs astride, a red jacket, arms to the bars, a white helmet.
    local RED, SKIN = "#c8161d", "#22252a"
    for _, sx in ipairs({ -1, 1 }) do
        box(faces, colors, SKIN, sx * 0.30 - 0.08, -0.55, 0.60, sx * 0.30 + 0.08, 0.15, 0.80)
        seg(segs, { sx * 0.20, -0.05, 1.45 }, { sx * 0.36, 0.55, 1.05 })
    end
    box(faces, colors, RED, -0.20, -0.45, 0.82, 0.20, -0.10, 1.10)
    face(
        faces,
        colors,
        RED,
        { { 0.21, -0.45, 1.10 }, { -0.21, -0.45, 1.10 }, { -0.19, -0.20, 1.55 }, { 0.19, -0.20, 1.55 } }
    )
    face(
        faces,
        colors,
        RED,
        { { 0.21, -0.10, 1.10 }, { -0.21, -0.10, 1.10 }, { -0.19, 0.05, 1.50 }, { 0.19, 0.05, 1.50 } }
    )
    across(faces, colors, RED, -0.22, -0.20, 1.10, 0.20, 1.55)
    for _, plane in ipairs({ "x", "y" }) do
        face(faces, colors, "#f2f2f2", circle(0, -0.10, 1.70, 0.15, 8, plane))
    end
    across(faces, colors, GLASS, 0.06, -0.10, 1.66, 0.10, 1.76)
    return segs, faces, colors
end

-- A car ferry: a dark blue hull, white decks with rows of windows, the
-- bridge forward with its wings, a red funnel aft and a ramp at the stern.
function M.ferry()
    local faces, colors, segs = {}, {}, {}
    local HULL, WHITE, RED = "#1d3f7a", "#f0f0ec", "#c8161d"
    local S = {
        { -20.0, 5.6, 4.0, 5.4, 0.6, 0.00 },
        { -8.0, 5.7, 4.0, 5.6, 0.5, 0.00 },
        { 10.0, 5.6, 4.1, 5.2, 0.6, 0.00 },
        { 16.0, 4.4, 4.4, 3.2, 1.0, 0.20 },
        { 20.0, 0.6, 4.8, 0.3, 2.2, 1.40 },
    }
    local rings = hull(S, function(_, k)
        if k == 2 or k == 3 then return "#7a2a2a" end
        return HULL
    end, faces, colors, segs)
    -- A white band along the hull's top.
    for _, sx in ipairs({ -1, 1 }) do
        for i = 1, #rings - 1 do
            local a, b = rings[i][sx > 0 and 1 or 5], rings[i + 1][sx > 0 and 1 or 5]
            local o = sx * 0.02
            face(faces, colors, WHITE, {
                { a[1] + o, a[2], a[3] },
                { b[1] + o, b[2], b[3] },
                { b[1] + o, b[2], b[3] - 0.7 },
                { a[1] + o, a[2], a[3] - 0.7 },
            })
        end
    end
    local t = rings[1]
    face(faces, colors, HULL, { t[1], t[2], t[3], t[4], t[5] })
    deck(faces, colors, "#8a9096", rings, 1, 5)
    -- Two decks of cabins, the upper shorter, and the bridge over them.
    local decks = { { -17.0, 13.0, 4.0, 7.0, 5.2 }, { -12.0, 10.5, 7.0, 9.8, 4.9 } }
    for _, d in ipairs(decks) do
        local y0, y1, z0, z1, w = d[1], d[2], d[3], d[4], d[5]
        box(faces, colors, WHITE, -w, y0, z0, w, y1, z1, "#dcdcd6")
        for _, sx in ipairs({ -1, 1 }) do
            local x = sx * (w + 0.03)
            local y = y0 + 1.2
            while y + 1.6 < y1 - 0.8 do
                side(faces, colors, GLASS, x, y, z0 + 1.1, y + 1.6, z0 + 2.2)
                y = y + 2.2
            end
            seg(segs, { x, y0, z1 }, { x, y1, z1 })
        end
        across(faces, colors, GLASS, y1 + 0.03, -w + 0.8, z0 + 1.1, w - 0.8, z0 + 2.2)
        across(faces, colors, GLASS, y0 - 0.03, -w + 0.8, z0 + 1.1, w - 0.8, z0 + 2.2)
    end
    -- The bridge, its windows looking ahead, and its wings.
    box(faces, colors, WHITE, -4.0, 6.0, 9.8, 4.0, 10.0, 12.4)
    across(faces, colors, GLASS, 10.03, -3.6, 10.8, 3.6, 11.9)
    box(faces, colors, WHITE, -5.6, 8.6, 10.6, 5.6, 9.8, 11.0)
    -- The funnel: red with a black top.
    box(faces, colors, RED, -1.4, -9.0, 9.8, 1.4, -5.6, 14.2)
    box(faces, colors, "#151515", -1.45, -9.05, 14.2, 1.45, -5.55, 15.0)
    -- The stern ramp, raised, and the mast over the bridge.
    across(faces, colors, "#55595d", -20.05, -4.0, 1.2, 4.0, 4.4)
    seg(segs, { 0, 8.0, 12.4 }, { 0, 8.0, 17.0 })
    seg(segs, { -1.5, 8.0, 16.0 }, { 1.5, 8.0, 16.0 })
    -- Lifeboats in orange along both sides of the upper deck.
    for _, sx in ipairs({ -1, 1 }) do
        for _, y in ipairs({ -4.0, 2.0 }) do
            box(faces, colors, "#f57c00", sx * 5.0 - 0.6, y, 7.4, sx * 5.0 + 0.6, y + 3.6, 8.4)
        end
    end
    return segs, faces, colors
end

return M
