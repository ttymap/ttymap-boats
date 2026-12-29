-- Made-up worlds for the specs, in metres east and north of LON, LAT.
local M = {}

M.LON, M.LAT = 139.76, 35.63
local M_LAT = 111320
local M_LON = M_LAT * math.cos(math.rad(M.LAT))

function M.xy(lon, lat) return (lon - M.LON) * M_LON, (lat - M.LAT) * M_LAT end
function M.at(x, y) return M.LON + x / M_LON, M.LAT + y / M_LAT end

--- `opts.land(x, y)`: true on land; `opts.unknown(x, y)`: true where no tile
--- is loaded; `opts.ground(x, y)`: the terrain, `opts.surface` (0) where nil;
--- `opts.wall(x, y, heading, distance, width)`: as `ttymap.world.wall`;
--- `opts.band(x, y)`: width, surface and bearing of a waterway's band, or
--- false; `opts.deck(x, y)`: as `ttymap.world.deck`.
function M.world(opts)
    opts = opts or {}
    local w = {}
    function w.water(lon, lat)
        local x, y = M.xy(lon, lat)
        if opts.unknown and opts.unknown(x, y) then return nil end
        return not (opts.land and opts.land(x, y))
    end
    function w.elevation(lon, lat)
        local x, y = M.xy(lon, lat)
        return opts.ground and opts.ground(x, y) or opts.surface or 0
    end
    function w.wall(lon, lat, _, heading, distance, o)
        if not opts.wall then return false end
        local x, y = M.xy(lon, lat)
        return opts.wall(x, y, heading, distance, o and o.width or 0)
    end
    function w.waterway(lon, lat)
        local x, y = M.xy(lon, lat)
        if opts.unknown and opts.unknown(x, y) then return nil end
        if not opts.band then return false end
        return opts.band(x, y)
    end
    function w.deck(lon, lat)
        if not opts.deck then return false end
        return opts.deck(M.xy(lon, lat))
    end
    return w
end

-- Runs boat `c` `seconds` at 60 Hz in `world`, holding `keys` ({ axis = sign })
-- where the terminal sends releases; `each(c)` after every step.
function M.run(sail, c, world, seconds, keys, each)
    c.input = sail.new_input()
    for axis, sign in pairs(keys or {}) do
        sail.press(c.input, axis, sign, 0, true)
    end
    c.t = c.t or 0
    for _ = 1, math.floor(seconds * 60 + 0.5) do
        c.t = c.t + 1 / 60
        sail.step(c, 1 / 60, world, c.t)
        if each then each(c) end
    end
end

return M
