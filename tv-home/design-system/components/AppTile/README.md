# AppTile

One app in the dock: a 5:3 card of layered art with the app's number under it at rest and its name when focused.

**You provide:** the app's name, its position 1–9 (the remote's number key), its banner image or, without one, two hues (`--app-a`, `--app-b`), a pattern (`p-rings`, `p-orb`, `p-waves`, `p-grid`, `p-bars`) and a short monogram.

**States**
| State | Looks like |
|---|---|
| Rest | `shadow-tile`, number below in `caption` and `ink-faint`. |
| Focused | Lifts by `tile-lift`, scales to `tile-scale`, `shadow-tile-focus`, `art-shine` sweeps across once, the number gives way to the name in `tile-name` and `ink`. |
| Loading | `night-raised` card, no shadow, number still shown. |
| Moving (after Hold OK → Move) | Focused look; ◀ ▶ slide it, OK drops it. |

**Rules**
- Width is `tile-width`, gap `space-6`, nine across (`dock-columns`). A tenth app scrolls the dock; it does not shrink tiles.
- On the TV, use the app's own banner as the art. Never draw an app's logo.
- Neighbouring generated tiles never share a pattern.
- On focus the art layers shift by different amounts toward the direction focus came from: back layer least, name most.
