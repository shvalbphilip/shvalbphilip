# KeyHint

A remote button and what it does here, shown as a solid key cap followed by a few words.

**You provide:** the button exactly as printed on the remote ("OK", "≡", "1", a colour key) and a verb phrase ("Open", "Move or remove", "Jump here").

**Rules**
- Key cap: `ink` fill, `on-ink` text in `key-cap`, `radius-s`, padding `space-1` by `space-2`. Words after it in `hint` and `ink-soft`.
- At most three hints together, `space-4` apart, and only for the focused item.
- Only name buttons that do what the hint says on this screen.
