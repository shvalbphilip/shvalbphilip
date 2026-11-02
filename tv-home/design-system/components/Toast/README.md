# Toast

A short line at the top centre that says what a press is doing, for the moment before the next screen appears.

**You provide:** one sentence in the present tense ("Opening Netflix", "Switching to HDMI 1", "Pick this TV in Screen Mirroring on your Mac") and, optionally, the icon of the action.

**Rules**
- `scrim` with `glass-edge` and `glass-blur`, `radius-pill`, padding `space-4` by `space-9`, text in `toast-text` and `ink`.
- Drops in from just above with the focus spring, stays 1.7 seconds, fades out. One at a time; a new one replaces the old.
- Never use it for errors that need a decision. If something failed, say what and what to do: "HDMI 1 has no signal. Turn on the PlayStation."
