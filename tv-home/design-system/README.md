The home screen for the 50" Haier QLED in Philip's room. It sits on top of Google TV: Google's home stays installed underneath so voice search and casting keep working, and this screen owns everything Philip sees when he presses Home.

## Principles

These come from how Apple TV (tvOS) is designed, adapted to a Google TV and this remote.

- **One focus.** Exactly one item is focused at any moment, and it is unmistakable: it grows, lifts and shows its name. Everything else stays still and quiet.
- **The Top Shelf belongs to the focused app.** The upper half of the screen shows the focused item's name, one line about it and its art. Moving focus changes the shelf; nothing else on the screen moves.
- **Depth comes from layers.** App art is three layers (background, pattern, name). On focus the layers shift by different amounts, which reads as 3D. No drop-in 3D models, no reflections.
- **Content, not chrome.** No ads, no suggested shows, no sponsored rows, no account banners. If it was not chosen by Philip, it is not on screen.
- **Ten-foot reading.** Everything is sized to be read from the bed, three metres away. Nothing smaller than `caption` (16px on the canvas).
- **Every press answers.** A press either moves focus, opens something with a `Toast` that says what is happening, or does nothing visible because it was handed to the TV (volume, mute, power).

## Canvas and safe area

- Design on a 1920×1080 canvas (`canvas-width`, `canvas-height`). All lengths in this system are pixels on that canvas; the app converts them with the TV's own density, read once from the set.
- Keep every readable or focusable thing inside the safe area: `safe-x` left and right, `safe-top`, `safe-bottom`. Only the `Backdrop` runs to the edges.
- Screen order, top to bottom: `StatusBar`, `TopShelf`, the dock of nine `AppTile`s (`dock-columns`), the row of `ActionPill`s.

## Colour

- The ground is always `night`, never pure black. The `Backdrop` fades it to `night-deep` under the dock.
- Text is `ink` for what matters, `ink-soft` for supporting text, `ink-faint` only for the small second word in an action pill or a resting tile number. Never go fainter than `ink-faint` for text.
- Glass is the only surface: `glass` fill with `glass-edge` and `glass-blur` behind it. Use it for status pills and resting action pills; use `scrim` for the toast.
- Focus on an action pill turns it solid: `ink` fill, `on-ink` text, `on-ink-soft` for its second word.
- Colour belongs to the apps. The backdrop glow and the Top Shelf eyebrow take the focused app's hue (taken from its banner at runtime). The eyebrow uses the hue mixed toward `ink` and falls back to `ink-soft` if it would fall under 4.5:1 on `night`. With no app hue, the glow is `aurora-idle`.
- `console` and its fill and edge mark the PlayStation action only. `signal-live` is the "device is on" dot and always sits beside a label.
- `key-red`, `key-green`, `key-yellow`, `key-blue` match the four colour keys on the remote. Use them only as the small bar that tells which colour key opens an action.
- `sun` and `moon` are the weather icon inks, day and night.

## Type

- Two families: `display` (Bricolage Grotesque) for the title, the clock and art monograms; `ui` (Manrope) for everything else. Both are open-licence fonts; ship their files inside the app so the TV never waits for them.
- `title` appears once per screen, in the Top Shelf. `clock` is top right with tabular figures.
- `tagline` is one sentence in sentence case that ends with a full stop and fits on one line.
- `eyebrow` is uppercase with its own wide tracking. Nothing else is uppercase.
- `tile-name` shows only under the focused tile; resting tiles show their number in `caption`.

## Space, shape and depth

- Spacing steps: `space-1` 4 · `space-2` 8 · `space-3` 12 · `space-4` 16 · `space-5` 20 · `space-6` 24 · `space-7` 28 · `space-9` 36 · `space-14` 56. Use gaps on a layout, not margins on items.
- Corners: `radius-tile` on tiles, `radius-hero` on the shelf art, `radius-pill` on every pill and the toast, `radius-s` on key caps. Nothing else is rounded.
- Shadows are for lifted things only: `shadow-tile` at rest, `shadow-tile-focus` when focused, `shadow-hero` under the shelf art. Pills never cast shadows.
- Focus movement: `tile-scale` and `tile-lift` for tiles, `action-scale` for pills. The shelf art rests at `hero-tilt`, turned toward the text.

## Motion

- Focus uses one spring: `cubic-bezier(.34, 1.5, .64, 1)`, 450ms for tiles, 380ms for pills. The light sweep (`art-shine`) crosses a tile once as it takes focus.
- The backdrop crossfades to the new app hue over 900ms. Its glows drift on 22–30 second loops, too slow to notice as movement.
- Top Shelf text rises into place over 600ms, the lines 40ms apart. The shelf art swings in from a deeper tilt.
- With reduced motion turned on, nothing drifts or springs: focus changes size instantly and colours cut.

## The remote

Philip's remote is the Haier Google TV remote. This screen uses its buttons like this. The actions marked *to test* depend on whether the TV lets an app see that button before Haier's own software does; each one is checked on the set before it ships.

| Button | On this home screen |
|---|---|
| ◀ ▶ ▲ ▼ | Move focus. Up from the dock does nothing: the shelf is not focusable. |
| OK | Open the focused item. |
| Hold OK, or ≡ | Options for the focused tile: move, replace, remove, app info. |
| 1 – 9 | Open dock tile 1 to 9 directly. Resting tiles show their number. *To test.* |
| Red | PlayStation (switch to HDMI 1). *To test.* |
| Green | Mirror Mac (open the AirPlay receiver). *To test.* |
| Yellow | Play Store. *To test.* |
| Blue | Free; Philip picks. |
| YouTube Music | Opens Spotify instead. *To test.* |
| YouTube, Netflix, Prime Video | Unchanged: open those apps. |
| Home | Back to this screen from anywhere. |
| Back | Nothing on this screen; inside apps it is the app's own. |
| Mic | Google voice search, unchanged. |
| Input, Settings, Live TV, Info, Profile, Volume, Channel, Mute, Power | Unchanged: handled by the TV. |

## Words on screen

- Plain, short, sentence case. Say what is happening: "Opening Netflix", "Switching to HDMI 1", "Pick this TV in Screen Mirroring on your Mac".
- Address Philip by name only in the greeting ("Good evening, Philip").
- Use the names printed on the remote and on the TV: "HDMI 1", "OK", "Settings".
- No exclamation marks, no emoji, no marketing lines.
- English for the interface; app names exactly as the apps write them ("12+", "Kan Box", "Prime Video").

## App art

- On the TV each tile uses the app's own banner. Never redraw or imitate an app's logo.
- When an app has no banner, generate art from its colours: the hue gradient as the back layer, one pattern (`p-rings`, `p-orb`, `p-waves`, `p-grid`, `p-bars`) in `art-line` or `art-glint` as the middle layer, and the app's initial or short name in `monogram` as the front layer.
- Neighbouring tiles never share a pattern.

## Icons

- Line icons on a 24-unit grid, stroke 1.7, round caps and joins, drawn in the current text colour. Sized 32px in pills and 30px in status pills on the canvas.
- One icon per meaning: power for PlayStation, a screen with a triangle for Mirror Mac, a microphone for voice, a play triangle for Play Store, a screen on a stand for inputs, a gear for settings.
- The weather icon is the only filled icon, in `sun` or `moon`.
- No emoji anywhere.
