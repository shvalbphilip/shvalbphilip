# TopShelf

The upper half of the screen, owned by whatever is focused: an eyebrow, the name in `title`, one line in `tagline`, the key hints, and the item's art tilted toward the text.

**You provide:** the focused item's category (eyebrow), name, one-sentence tagline, art (banner, or the generated layers from `AppTile`) and its eyebrow colour as `--app-text`: the app hue mixed toward `ink`, or `ink-soft` if that would fall under 4.5:1 on `night`.

**Behaviour**
- Changes only when focus moves. The text lines rise into place over 600ms, 40ms apart; the art swings in from a deeper tilt and settles at `hero-tilt`.
- It is never focusable: ▲ from the dock does nothing.
- Columns: text, then the art at `shelf-art-width`, with `space-14` between.

**Words**
- Eyebrow: the kind of thing it is ("Series & films", "HDMI 1", "AirPlay").
- Tagline: what Philip gets, in one sentence ("Opens the receiver, then pick this TV in Screen Mirroring on your Mac.").
- No show titles, ratings or "continue watching": that would need data from inside other apps, and it turns the shelf into an ad.
