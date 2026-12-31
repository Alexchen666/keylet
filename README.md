# Keylet

A small macOS app that stays out of sight, with no Dock or menu bar icon: one search palette, clipboard history, and hotkeys for apps and windows.
Written in Swift with Apple frameworks only. No dependencies, no telemetry.

## What it does

**Palette** (`cmd+space`)

| Type | Get |
|---|---|
| `saf`, `備忘錄` | Matching apps, by English or Chinese name. Return opens one. |
| `ubiquitous` | A definition from your enabled macOS dictionaries, offline |
| `5 mi`, `5 kg to lb`, `10 坪` | Unit conversion |
| `11:00 edinburgh`, `9am sf to taipei` | Time zone conversion |
| `100 usd`, `50 eur gbp` | Currency conversion, to TWD unless you name another |
| `(1200 + 350) * 1.05`, `200 + 10%`, `sqrt(16)`, `sin(30°)` | A calculator. Angles are in radians unless you add `°`. |
| `edit config`, `reload config`, `quit keylet` | Keylet's own commands |

**Clipboard history** (`ctrl+cmd+v`): the latest 100 text items from the last 7 days, both adjustable. Type to filter; Return pastes; `ctrl+x` deletes the selected item, and `ctrl+shift+x` clears everything.

**Window hotkeys** (`fn+ctrl+` arrows, `1`-`4`, `f`, `c`, `r`): halves, corners, fill, centre, and a reasonable size.

**Mouse scrolling**: reverses a mouse wheel while the trackpad keeps its direction, and can set a minimum distance for slow wheel notches. Both are off by default; type `mouse scrolling` to see its state.

**App hotkeys**: press to show an app, press again to hide it.

All hotkeys can be changed in the config.

## Install

You need Apple's Command Line Tools (`xcode-select --install`). Built and tested on macOS 27 only.

```
./build.sh
```

This builds `~/Applications/Keylet.app`, creates a config if you have none, and starts the app. Press `cmd+space` to use it.
If the palette's hotkey ever stops working, open Keylet again from Finder to show the palette.

If Spotlight uses `cmd+space`, turn that shortcut off in System Settings > Keyboard > Keyboard Shortcuts, or choose another key in the config.

### Permissions

- **Accessibility**: to move windows, paste and change mouse scrolling. Without it, choosing a clipboard item only copies it.
- **Pasting from other apps**: macOS may ask about this. Clipboard history needs it to be always allowed.

### Keep permissions after a rebuild

By default the app is signed ad hoc, so macOS may forget its permissions at each rebuild. To avoid that, create a certificate once:
Keychain Access > Certificate Assistant > Create a Certificate, named `Keylet Signing`, type Self-Signed Root, for Code Signing.
`build.sh` then uses it automatically.

## Config

Edit `~/.config/keylet/config`, then type `reload config` in the palette. See [config.example](config.example) for every option.

```
convert cmd+space
clipboard ctrl+cmd+v
app cmd+e = Finder
alias t = Terminal
history items = 100
history days = 7
scroll reverse = on
scroll horizontal = off
scroll minimum = 1
window fn+ctrl+left = left
city leeds = Europe/London
```

`convert` is the palette's hotkey. An `alias` puts an app first when you type exactly that.
Without the `history` lines, Keylet keeps 200 items for 30 days.

## Privacy

- The only network request fetches exchange rates from [Frankfurter](https://frankfurter.dev), at most once a day. Nothing you type is sent.
- Clipboard history is stored **unencrypted** in `~/Library/Application Support/Keylet/`, readable only by your user account and excluded from Time Machine.
- Items that password managers mark as concealed or transient are never saved.
- `ctrl+shift+x` in clipboard history deletes the history and its file.
- To change mouse scrolling, Keylet receives scroll events only, never keys or clicks, and keeps nothing.
- What you type in the palette, and which apps you open, is never stored.

## Tests

```
./test.sh
```

This covers parsing, search ranking, clipboard history, currency, the calculator, window geometry and the mouse scrolling rules. The interface is tested by hand.

## Licence

[MIT](LICENSE)
