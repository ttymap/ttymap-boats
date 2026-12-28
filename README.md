# ttymap-boats

Boats for the 3D view of [ttymap](https://github.com/Kohei-Wada/ttymap):
drive one on the sea, a bay, a lake, a river or a canal, down a stream
in the hills, under the bridges, with the flight's chase camera and dials.

![The speedboat turning on Tokyo bay, the Rainbow Bridge behind it](assets/cover.png)

## Install

Declare this repository in your `init.lua`:

```lua
require("ttymap.pack").setup({
    "ttymap/ttymap-boats",
})
```

It needs the ttymap release after 0.20.0, which answers where the rivers
drawn as lines are. The boats ride on ttymap's flight
plugin, `tps`, which ttymap loads by default.

## Use

Open the palette with `:`, run **Drive a boat** and choose a boat. It
starts on the water nearest where the map is centred: there, if it is
water with room for the boat, else the nearest such water within 3 km,
facing as the map faces if the water is open ahead, else where it is.
A river, canal or stream wide enough for the boat counts too, within
2 km: it starts in its middle, along it. From the flat map, unless water
with room is right there, the map tilts into 3D about its centre to
find these, and back if there is none.
Where there is none, it says so and starts nothing; where the map's
tiles round the centre are still coming, it waits a few seconds for them.
Chosen while a car, a boat or an aircraft flies, it starts on the water
nearest it; the boat driven, marked `driving`, stops. To give *Drive a
boat* a key, use its id in your `init.lua`: `ttymap.keymap.set("boats", "B")`.

| Key | What it does |
|---|---|
| `↑` | Throttle |
| `↓` | Astern; under way, it takes the way off first |
| `←` `→` | Steer; at a standstill too, slowly |
| `+` `-` | Camera closer and farther; past the nearest, the helm |
| `f` | Stop |

Holding two keys at once, as throttle and steer, works best in a terminal
with the kitty keyboard protocol, such as kitty, Ghostty or Alacritty. In
others a throttle held first goes on for a second after the second key is
let go; a steer held first stops with it.

A boat heels into a turn, lifts its bow with speed, slides a little out
of a turn and slows soon when the throttle is let go. The shore stops it:
it slides along it, or, met head on, stops, and backs or turns away.
Buildings and piers in its way stop it too, as walls stop a car; it
passes under every bridge, a low one over a small river too. It stands on the water's surface, in the sea and on a lake above
it. Behind it the water foams, wider and longer the faster it goes, and
between a band's banks.

ttymap knows water areas in cells about 40 m across; where the cells
reach over a quay, the terrain tells the quay from the water. A river,
canal or stream mapped only as a line is drawn in 3D as a band of water,
20, 12 or 4 m wide, and ttymap tells exactly where that band is: a boat
floats on one that is wide enough for it, stands on its surface, and
follows it down a valley, its bow down the slope. Its banks stop it as
the shore does; running along a bend, it keeps its way and turns with
the bank. It goes from a band into a lake or the sea and back without a
stop. Where the map's water is not loaded yet, the boat waits.

## The boats

| Boat | Top speed | |
|---|---|---|
| **Speedboat** | 90 km/h | A runabout with an outboard: quick to plane, it heels into turns. Rivers and canals too. |
| **Jet ski** | 79 km/h | Small and quick: it turns sharpest, leans hardest and slides most. Streams too. |
| **Ferry** | 32 km/h | 40 m long: slow to gather way and to turn, but it answers. Water areas only. |

## Leave some out

List the ids of the boats you do not want in the flight's `leave_out`:

```lua
require("ttymap.pack").setup({
    "ttymap/ttymap-boats",
    { "Kohei-Wada/ttymap", opts = { tps = { leave_out = { "ferry" } } } },
})
```

The ids are `speedboat`, `jet_ski` and `ferry`. They stay in the *Drive a
boat* list and say that the boat is not in the flight.

## License

Dual-licensed under either of

- Apache License, Version 2.0 ([LICENSE-APACHE](LICENSE-APACHE) or <http://www.apache.org/licenses/LICENSE-2.0>)
- MIT license ([LICENSE-MIT](LICENSE-MIT) or <https://opensource.org/licenses/MIT>)

at your option.
