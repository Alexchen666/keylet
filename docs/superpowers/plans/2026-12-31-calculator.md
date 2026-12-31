# Calculator Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Typing a sum such as `sqrt(16) + 10%` in the palette shows its answer, and Return copies it.

**Architecture:** A pure recursive-descent parser in `Calculator.swift` evaluates to a `Double`. `Search.items` asks it only after the unit, time and currency converters find nothing.

**Tech Stack:** Swift 5 mode, Foundation only. Tests use the `check(name, got, want)` helper in `tests/main.swift`.

**Spec:** `docs/superpowers/specs/2026-12-31-calculator-design.md`

## Global Constraints

- Apple frameworks only; no dependencies. No `NSExpression`.
- `Calculator.swift` has no UI, disk or network code.
- Existing conversions and app searches keep their results.
- No input may crash the app. Nesting deeper than 100 levels gives no answer.
- Work on a branch named `calculator`, not `main`. Include the spec and this plan in the first commit.

## Review Focus

- Full-width input from a Chinese keyboard, `（1＋2）×3`: 9. (Task 1)
- A trailing equals sign, `5+3=`: 8. (Task 1)
- Subtraction noise, `1234.1 - 1234`: 0.1, not 0.0999999999999091. (Task 1)
- Misplaced commas, `1,5 + 1`: no answer rather than a wrong one. (Task 1)
- App names holding operators or constants, `7-zip`, `pi`, `log`: still search apps. (Task 2)

---

### Task 1: The calculator

**Files:**
- Create: `Calculator.swift`
- Modify: `test.sh` (add `Calculator.swift` to the `swiftc` line)
- Test: `tests/main.swift` (new `// MARK: calculator` section before the final `print`)

**Interfaces:**
- Produces: `enum Calculator` with `static func value(_ query: String) -> Double?` and `static func format(_ v: Double) -> String`

- [ ] **Step 1: Write the failing tests**

```swift
// MARK: calculator
func calc(_ q: String) -> String? { Calculator.value(q).map(Calculator.format) }
for (q, want) in [
    ("(1200 + 350) * 1.05", "1627.5"), ("1,200+1", "1201"), ("6 × 7 ÷ 2", "21"), ("5/2", "2.5"), (".5+1", "1.5"),
    ("2+3*4", "14"), ("10-3-2", "5"), ("-2^2", "-4"), ("2^3^2", "512"), ("2^-1", "0.5"), ("3--2", "5"),
    ("15% * 80", "12"), ("200 + 10%", "220"), ("200 - 10%", "180"), ("100 + 10% * 2", "100.2"),
    ("sqrt(16)", "4"), ("SQRT(16)+1", "5"), ("cbrt(27)", "3"), ("log(1000)", "3"), ("log2(8)", "3"), ("ln(e)", "1"), ("exp(0)", "1"),
    ("sin(30°)", "0.5"), ("cos(60°)", "0.5"), ("tan(45°)", "1"), ("sin(pi)", "0"), ("sin(180°)", "0"), ("cos(90°)", "0"),
    ("asin(1)*2", "3.14159265358979"), ("acos(1)", "0"), ("atan(0)", "0"), ("2*π", "6.28318530717959"),
    ("abs(-3)", "3"), ("round(2.5)", "3"), ("floor(-1.5)", "-2"), ("ceil(1.2)", "2"),
    ("0.1+0.2", "0.3"), ("123456.78 + 1", "123457.78"), ("1234.1 - 1234", "0.1"), ("1/100000", "0.00001"), ("0*-1", "0"),
    ("2^100", "1.26765060022823e+30"), ("（1＋2）×3", "9"), ("5 − 3", "2"), ("5+3=", "8"),
] { check("calculate \(q)", calc(q), want) }
for q in ["", "5", "-5", "15%", "pi", "log", "(5)", "5+", "(1+2", "1+2)", "sqrt 16", "sqrt()", "2pi", "1/0", "sqrt(-1)", "log(0)",
          "tan(90°)", "asin(2)", "10^999", "1.2.3+1", "1,5 + 1", "foo(2)", "5 % 3", "7-zip"] {
    check("no answer for '\(q)'", calc(q), nil)
}
check("deep brackets don't crash", calc(String(repeating: "(", count: 100_000) + "1+1"), nil)
check("nor do many minus signs", calc(String(repeating: "-", count: 100_000) + "1"), nil)
check("a long sum still works", calc(Array(repeating: "1", count: 5000).joined(separator: "+")), "5000")
```

- [ ] **Step 2: Add `Calculator.swift` to `test.sh`, create it with stubs returning `nil` and `""`, and run `./test.sh`**

Expected: the `calculate …` and `a long sum still works` checks FAIL; earlier checks pass.

- [ ] **Step 3: Implement `value(_:)`**

Normalise first: apply the `.fullwidthToHalfwidth` transform, lowercase, turn `×` into `*`, `÷` into `/` and `−` into `-`, and drop one trailing `=`. Parse over an array of characters, not `String` indices.

Grammar, loosest first. `+ -` and `* /` are loops; the rest recurse and count towards the 100-level limit:

```
sum     = product (("+" | "-") product)*
product = unary (("*" | "/") unary)*
unary   = ("-" | "+") unary | power
power   = postfix ("^" unary)?
postfix = primary ("%" | "°")*
primary = number | constant | function "(" sum ")" | "(" sum ")"
```

Rules the grammar doesn't show:
- **Numbers:** either plain digits or correct thousands groups (`\d{1,3}(,\d{3})+`), with an optional decimal part; `.5` is allowed.
- **Percent:** divides by 100. If the whole right side of `+` or `-` is a single percent, the result is `left * (1 ± p)`.
- **`°`:** multiplies by `.pi / 180`.
- **Needs work to do:** return `nil` unless a binary operator or function was used. A leading sign, `%` and `°` don't count.
- **Subtraction noise:** round each `+` or `-` result to 15 significant digits of its larger operand. With `m = max(|a|, |b|)`, the last kept decimal place is `14 - floor(log10(m))`. Skip this if `m` is 0.
- **Trig noise:** for `sin`, `cos` and `tan` of `x`, a result below `1e-15 * max(1, |x|)` becomes 0 if `|x| >= 1`. `tan` is `nil` where `cos` becomes 0 this way.
- **Finite only:** any non-finite value gives `nil`. All input must be consumed.

- [ ] **Step 4: Implement `format(_:)`**

15 significant digits without trailing zeros. Use plain decimals for magnitudes from `1e-10` up to `1e15`, and `%.15g` outside that. Negative zero is `0`.

- [ ] **Step 5: Run `./test.sh`**

Expected: no `FAIL` lines, and the last line shows equal counts, `N/N passed`.

- [ ] **Step 6: Commit**

```bash
git add Calculator.swift test.sh tests/main.swift docs/superpowers
git commit -m "Add calculator logic"
```

### Task 2: Show it in the palette

**Files:**
- Modify: `Convert.swift` (`Answer.Kind`), `Calculator.swift`, `Search.swift` (`Search.items`), `Icons.swift`, `README.md`
- Test: `tests/main.swift`

**Interfaces:**
- Consumes: `Calculator.value(_:)`, `Calculator.format(_:)`
- Produces: `Answer.Kind.sum`; `static func answer(_ query: String) -> Answer?` on `Calculator`

- [ ] **Step 1: Write the failing tests**

```swift
check("palette shows a sum", Search.items("2+3", apps: sample, rates: rates), [.answer(Answer(text: "= 5", copy: "5", kind: .sum))])
check("a sum wants no definition", Search.wantsDefinition("2+3", items: Search.items("2+3", apps: sample)), false)
check("units come before sums", Search.items("5 mi", apps: sample).first, .answer(Answer(text: "8.04672 km", copy: "8.04672")))
let named = [entry("7-Zip"), entry("Pi"), entry("Logger")]
for (q, i) in [("7-zip", 0), ("pi", 1), ("log", 2)] { check("\(q) still finds its app", typed(q, named).first, .app(named[i])) }
```

- [ ] **Step 2: Run `./test.sh`**

Expected: it fails to compile because `Answer.Kind` has no `sum`.

- [ ] **Step 3: Implement**

- Add `sum` to `Answer.Kind`.
- `Calculator.answer` returns text `= <result>`, copy `<result>`, kind `.sum`.
- In `Search.items`, call it only if `answers` is still empty after the currency step.
- In `Icons.show`, `.sum` uses the SF Symbol `equal.circle`.

- [ ] **Step 4: Update `README.md`**

Add this row after the currency row, and add "calculator" to the list of what the tests cover:

```
| `(1200 + 350) * 1.05`, `200 + 10%`, `sqrt(16)`, `sin(30°)` | A calculator. Angles are in radians unless you add `°`. |
```

- [ ] **Step 5: Run `./test.sh`, then compile the whole app without installing it**

Run: `./test.sh && swiftc -swift-version 5 *.swift -o "$(mktemp -d)/Keylet"`
Expected: `N/N passed`, and the compile exits 0.

- [ ] **Step 6: Commit**

```bash
git add Convert.swift Calculator.swift Search.swift Icons.swift README.md tests/main.swift
git commit -m "Show calculator answers in the palette"
```

- [ ] **Step 7: Try it in the real app**

Ask Alex before running `./build.sh`: it replaces and restarts the installed Keylet, and may reset its permissions if there's no signing certificate. Then check that `sqrt(16)+1` shows `= 5` with its icon, and that Return copies `5`.
