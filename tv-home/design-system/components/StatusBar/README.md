# StatusBar

The top line of the screen: a greeting on the left, the weather pill and the clock on the right.

**You provide:** the time, the part of day for the greeting, and the weather for Philip's city: current temperature, today's high and low, and day or night for the icon.

**Rules**
- Greeting in `greeting` and `ink-soft`, the name in weight 600 and `ink`: "Good morning", "Good afternoon", "Good evening", "Good night".
- Weather in a glass pill: icon in `sun` by day or `moon` by night, temperature in `ink` weight 600, the rest in `meta` and `ink-soft`. Whole degrees Celsius.
- Clock in `clock`, 24-hour, tabular figures. It updates on the minute.
- If weather cannot be fetched, hide the pill; never show a stale or made-up number.
- Not focusable. It sits inside `safe-top` and `safe-x`.
