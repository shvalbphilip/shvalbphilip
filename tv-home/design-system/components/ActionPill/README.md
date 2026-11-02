# ActionPill

A one-press shortcut in the row under the dock: an icon, a label, sometimes a second word, and the colour key that opens it.

**You provide:** an icon, a label in `action-label`, an optional second word in `caption` (`sub`), an optional colour key (`red`, `green`, `yellow`, `blue`) and, for an HDMI device, whether it is on (`live`).

**Variants**
| Variant | Use for |
|---|---|
| Default (glass) | Mirror Mac, Voice, Play Store, Inputs, Settings. |
| Console | The PlayStation on HDMI 1 only: `console-fill`, `console-edge`, label in `ink`. |

**States**
| State | Looks like |
|---|---|
| Rest | `glass` with `glass-edge`; label `ink-soft`, second word `ink-faint`. |
| Focused | Scales to `action-scale`; solid `ink` fill, `on-ink` label, `on-ink-soft` second word. |
| Live | `signal-live` dot before the icon while the console is powered. |

**Rules**
- Height `action-height`, side padding `space-7`, gap between pills `space-5`. Pills never wrap to two lines; the row stays one line.
- The colour-key bar sits after the label and appears only when that key really opens this action.
- Opening an action always shows a `Toast` with what is happening.
