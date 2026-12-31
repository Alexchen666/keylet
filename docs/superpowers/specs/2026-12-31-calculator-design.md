# Calculator in the palette

Status: approved in conversation on 2026-12-31, with functions added at Alex's request.
Items marked (call) are details Claude settled while writing this up.

## Intent

Type a sum into the `cmd+space` palette and see the answer, as unit, time and currency conversions already work. Return copies the result.

## Behaviour

- **Operators:** `+ - * /`, `×`, `÷`, `^`, brackets, decimals, negatives, and commas as in `1,200`.
- **Precedence (call):** `^` is right-associative and binds tighter than a leading minus, so `-2^2` is -4 and `2^3^2` is 512.
- **Percent:** `15% * 80` is 12. After `+` or `-`, a percent is of the left side: `200 + 10%` is 220.
- **Functions (call: the list):** `sqrt cbrt ln log log2 exp sin cos tan asin acos atan abs round floor ceil`. `log` is base 10. Names ignore case and need brackets: `sqrt(16)`.
- **Constants (call):** `pi`, `π` and `e`.
- **Angles (call):** radians, with `°` for degrees: `sin(30°)` is 0.5. Inverse functions return radians.
- **When it appears:** only for a complete expression with at least one operator or function call. A lone number, `pi` or `log` still searches as before. Conversions are tried first, so `5 mi` and `100 usd` don't change.
- **No answer:** unfinished input, dividing by zero, `sqrt(-1)`, `log(0)`, `tan(90°)`, or any other result that isn't a finite number.
- **Precision:** up to 15 significant digits, without trailing zeros. Trigonometric results that are only rounding noise become 0, so `sin(pi)` is 0 (call).
- **Display:** the row shows `= 1627.5`; Return copies `1627.5`.

## Approaches

1. **A small parser in `Calculator.swift`, called from `Search.items`. Picked:** it is pure logic, testable like the converters, and adds no dependency.
2. `NSExpression`: less code, but it can crash on half-typed input and does whole-number division.
3. A separate calculator mode: needs another hotkey for something the palette can already show.

## What it touches

- New `Calculator.swift`; `Answer.Kind` gains a case; `Search.items` calls it after the converters.
- `Icons.swift`, `test.sh`, `tests/main.swift`, and the README's palette table.

## Non-goals

Variables, calculation history, a separate window, implied multiplication such as `2pi` (call), and mixes such as `5 mi + 3 km`.

## Anti-goals

It must not get in the way of app search, change an existing conversion, or crash on any input, including very deeply nested brackets.
