# Changelog

All notable changes to Squint are recorded here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the project uses [Semantic Versioning](https://semver.org/).

## [Unreleased]

### Added

- **Careful Mode** (experimental, off by default): a vision-language model running on your Mac through Ollama (`qwen3-vl:4b-instruct`) reads each Code Mode capture too, and its lines take Squint's indentation. About 10–17 s per capture. Squint talks only to 127.0.0.1, and falls back to its own reading when the model isn't available. Also `squint --careful <image>`. On a real VS Code screenshot it did worse than Squint alone, so check what it pastes.
- **Report Last Capture:** after a capture, the menu can save it to a folder you pick: the screenshot, what Squint read, a copy to correct, and a README with your Squint and macOS versions, ready to attach to a new "Bad capture" issue. Nothing is sent anywhere. To make this possible, the last capture's image stays in memory (never on disk) until the next capture or until Squint quits.

### Changed

- **Screen Recording after an update:** the menu, Settings and the VoiceOver message now explain what to do when Squint is still switched on in the Screen Recording list but can't capture: remove it with −, then add it again. Ad-hoc signed builds lose the permission on every update. Only signing with a Developer ID fixes this, which needs a paid account.

### Fixed

- **Line numbers kept from VS Code:** when Vision read only the current line's number (the others are drawn dimly), or a short snippet sat close to the numbers, the gutter was kept and every line's indentation shifted. On real VS Code screenshots in the development set, exact snippets went from 2 to 6 of 40.
- **VS Code's lightbulb read as a letter:** the code-action lightbulb at the start of a line came back glued to the code (`Qif (`) and cost that line its indentation. It's now dropped.
- **A `{` alone on its line** (GNU-style C, shell functions) was never restored when Vision skipped it.

## [0.3.0] - 2026-10-25

### Added

- **Custom words** in Settings: names and terms Squint spells exactly, correcting words one letter off (`Flaxmers` → `Flaxmere`). Vision's own custom-word option made no difference in testing, so Squint applies the list itself.
- **Hindi and English:** with automatic detection, Squint also reads in your other preferred language (such as Hindi) when detection is unsure. On a new Hindi–English benchmark, errors on Devanagari mixed with English words fell from 10% to 3%, with Devanagari and Hinglish still exact.
- **Command line:** `--language` and `--also` options for Plain Mode.
- **Capture history** (off by default): the last 20 captures, kept only on this Mac and readable only by you, to copy again from the menu. Turning it off deletes them.
- **Capture Table** (macOS 26 or later): copies a table as Markdown or tab-separated values, using Vision's document recognition, which read ruled, unruled and spreadsheet-style tables correctly in testing. Also `squint://table`.
- **Scroll capture:** capture, scroll and capture again; the parts are joined by the lines they share, for code longer than the screen.
- **Copy as Markdown:** optionally copies code in a fenced block tagged with its language.
- **Open links:** optionally opens the first web address in the copied text.
- **Hide the menu bar icon:** opening Squint again shows Settings, to bring it back.

- **Emoji.** Vision can't read emoji, and it could drop the text after one: `console.log("done ✅")` came back as `console.log("done`. Squint now recognizes emoji by comparing them with Apple Color Emoji, and reads the text around them in full. On 300 rendered test lines, 76% of emoji are found and none are wrong or invented; small emoji are found less often. See [Evaluation](docs/04-evaluation.md#emoji).

## [0.2.0] - 2026-10-24

### Added

- **Settings window** (⌘, from the menu): record your own global shortcut, open at login, choose the Plain Mode recognition language, and play a sound when text is copied. All settings, including Code Mode, persist across launches.
- **Spotlight, Siri and Shortcuts actions:** Capture Text, Capture Code, Capture Plain Text and Read Clipboard Image. Type "Squint" in Spotlight. In Shortcuts, each action returns the captured text. macOS only runs them for apps signed with an Apple Team ID: `SQUINT_SIGN_IDENTITY="Apple Development" ./bundle.sh` signs with a free Apple ID; Homebrew builds are ad-hoc and don't get them.
- **Editor line numbers are removed** in Code Mode, even when Vision reads only two of them, and lone docstring `"""` lines Vision skips are restored.
- More code-only misreads repaired: `{` read as `f` or `t`, a lone `}` read as `8`, `)` or `]`, template-literal backticks read as quotes, and `||` read as `|l`.
- **VoiceOver announces** when text is copied and when a capture fails.
- **Benchmark** ([`bench/`](bench/README.md)): development, test, renamed-identifier and fresh held-out sets of real-code screenshots, comparing Squint with Apple Vision, Live Text, TRex and an AI chat assistant. Results in [Evaluation](docs/04-evaluation.md).
- **End-to-end tests** of the capture and clipboard journeys through the real recognition pipeline (37 tests in 7 suites).
- **Continuous integration:** every push is built, tested and bundled on GitHub Actions.
- App icon in Apple's layered format, so macOS 26 and later show it in the native shape rather than inside a grey container.
- Menu bar icon based on the logo, drawn as a template image that follows light and dark menu bars.
- Product README with a demo and a before/after comparison generated from real output.
- [Roadmap](docs/06-roadmap.md) with status, a phased plan and success metrics.
- [Website](https://dhruv-sharma29.github.io/Squint/), deployed to GitHub Pages.

### Changed

- Character error rate on the benchmark's test set fell from **7.1% to 3.2%** (renamed identifiers: 7.4% to 3.4%; fresh held-out set: 2.4%).
- Code Mode's menu tick now lines up with the menu's icons.
- Builds are signed with the hardened runtime.
- The Screen Recording message says to reopen Squint, which macOS requires before a new permission takes effect.

### Fixed

- Settings opened behind other apps. Squint now opens its own Settings window in front, with keyboard focus; Esc or ⌘W closes it. `squint://settings` opens it too.
- Long messages, such as the Screen Recording one, stretched the menu across the screen. Missing permission now shows a short message and an **Open Screen Recording Settings…** button.
- A missing image file is reported as missing, not as being in the wrong format.
- Recognizing as many images at once as the Mac has CPU cores hung forever. The app only recognizes one capture at a time, so this showed up as the test suite hanging on CI's three-core machines. Recognition now runs one image at a time on its own queue.
- **Read Clipboard Image** read the *icon* of an image file copied in Finder instead of the image.
- Pressing the shortcut twice quickly opened two selection overlays.
- The Code Mode setting was forgotten on every launch.
- `]` misread as `l` (for example `item[keyl;`) is repaired, and a misread bracket no longer turns restored `}` lines into `]`.

## [0.1.0] - 2026-10-24

### Added

- Menu bar app with a global **⌘⇧2** shortcut and the system region-selection UI.
- **Code Mode**: indentation, blank lines and column spacing are preserved; autocorrect is off; closing brackets that Vision skips are restored; `{` misread as `1`, `I`, `l` or `|` is repaired.
- **Plain Mode** with autocorrect and automatic language detection.
- QR code and barcode reading.
- **Read Clipboard Image**.
- `squint://capture` and `squint://clipboard` links, with an optional `?mode=code|plain`.
- `squint` command-line tool and the `squint eval` benchmark harness.
- Homebrew formula that builds from source, with `brew services` support for starting at login.
