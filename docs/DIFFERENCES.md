# What the engines do differently

Where Gyre's and libwgf's timed runs do different amounts of work, so that their times are read fairly. Gyre is at
a4678d52 and its suite at c6facc9, libwgf at 6a605f06. The tables' entries were read from the code, and the counts and the
fight's figures are from timed rows. A time is here only where that one thing alone was changed.

## At every level

| | Gyre | libwgf | Does more |
| --- | --- | --- | --- |
| Lights that light one place | those in the list of the part of the view a pixel is in, 24 by 14 by 24 parts, made each frame | the 8 that reach a model most, for the whole model | Gyre |
| Posing | a model inside a view being drawn, a light's or the camera's | every model that plays a clip, each update, its skin matrices worked out too, in view or not | libwgf |
| A point light's shadow views | all six drawn again when a caster in one moves or has a skin | each kept by itself, and drawn again when the light or a caster in it moves, or one in it has a skin or is cut out | Gyre |
| Draws | models of one mesh and one material are one draw | as Gyre, and only with the same lights, shadows and decals | libwgf |
| Particles out of view | moved, not drawn | moved and drawn | libwgf |
| Lit particles | the same lists as the models | up to 16 lights an emitter | differs |
| Stains on 2 m of floor | the oldest fades past 7 | the oldest fades past 6 and goes past 8 | small |
| Zombies' shadows | one low mesh a body, from 829129b | one low mesh a body | neither |
| A pass for depth first | doesn't have one | doesn't have one; opaque groups are drawn nearest first | differs |

"Does more" says which does more work, not how much time it costs.

Gyre's rows of M5 in gyre/results.jsonl are from before 829129b and c6facc9, so they are timed with each zombie's whole outfit in the shadow maps, and with every torch's smoke.

## By level

| | Level | Gyre | libwgf | Does more |
| --- | --- | --- | --- | --- |
| Lights that light one place | high | the 8 brightest in a part of the view | 8 a model | Gyre |
| | ultra | every one that reaches the pixel | 8 a model | Gyre |
| Lights on a floor item | low, medium | 8 in a part of the view | 3 an item, as `item_lights` states | Gyre |
| | ultra | every one that reaches the pixel | 8 an item | Gyre |
| `max_shadows` | ultra | the 8 strongest at a pixel, the engine's own limit | 8 a model | differs |
| Lookups for a point light's shadow | high, ultra | 9 | 4, as every point light's | Gyre |

## Draws and triangles

M5 on the desk, a frame:

| | Level | Draws | Triangles | Version |
| --- | --- | --- | --- | --- |
| Gyre | high | 348 | 1.26 million | 829129b |
| | high | 499 | 1.99 million | before it |
| | ultra | 664 | 2.91 million | a trial of the same change, before it |
| | ultra | 1310 | 6.15 million | cd334ba0 |
| libwgf | high | 1125 | 1.37 million | 4c934135 |
| | ultra | 1473 | 3.64 million | 6a605f06 |

## The fight

M5's monsters find their own ways, so the fights differ: on the desk at high 2.7 attack on average in Gyre and 3.8 in libwgf, with 9
stains on the floor and 13. On the laptop at medium it is closer: 3.2 to 3.4 and 3.9 to 4.0, with 18 to 20 stains and about 19.
M4's still test doesn't have this difference, as every character stands in its set place.
