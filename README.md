# ttymap-boats

Boats for the 3D view of [ttymap](https://github.com/Kohei-Wada/ttymap):
drive one on the sea, a bay, a wide river or a lake, under the bridges,
with the flight's chase camera and dials.

![The speedboat turning on Tokyo bay, the Rainbow Bridge behind it](assets/cover.png)

## Install

Declare this repository in your `init.lua`:

```lua
require("ttymap.pack").setup({
    "ttymap/ttymap-boats",
})
```

It needs ttymap 0.20.0 or later. The boats ride on ttymap's flight
plugin, `tps`, which ttymap loads by default.

## Use

Open the palette with `:`, run **Drive a boat** and choose a boat. It
starts on the water nearest where the map is centred: there, if it is
water with room for the boat, else the nearest such water within 3 km,
facing as the map faces if the water is open ahead, else where it is.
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
Buildings in its way stop it too, as walls stop a car; it passes under
bridges. It stands on the water's surface, in the sea and on a lake above
it. Behind it the water foams, wider and longer the faster it goes.

ttymap knows water in cells about 40 m across, and only water drawn as an
area: a river drawn as a line is land to a boat, and a narrow canal may
be too. Where the cells reach over a quay, the terrain tells the quay
from the water. Where the map's water is not loaded yet, the boat waits.

## The boats

| Boat | Top speed | |
|---|---|---|
| **Speedboat** | 90 km/h | A runabout with an outboard: quick to plane, it heels into turns. |
| **Jet ski** | 79 km/h | Small and quick: it turns sharpest, leans hardest and slides most. |
| **Ferry** | 32 km/h | 40 m long: slow to gather way and to turn, but it answers. |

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
