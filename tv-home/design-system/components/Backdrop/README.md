# Backdrop

The full-screen ground behind everything: `night`, two slow blurred glows in the focused app's hues, and a vignette that darkens toward `night-deep` under the dock.

**You provide:** the focused item's two hues as `--app-a` (bright) and `--app-b` (deep). With none, the glow falls back to `aurora-idle`.

**Behaviour**
- Crossfade both hues over 900ms when focus moves; never jump.
- The glows drift on 22–30 second loops. With reduced motion they stay still.
- The vignette is fixed: it keeps tile numbers, names and pills legible whatever hue is behind them.

| Do | Don't |
|---|---|
| Let the app's colour fill the room. | Put photos or video behind the dock. |
| Keep the glow in the upper half. | Brighten the glow to make a dark app "pop". |
