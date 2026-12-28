<div align="center">

<img src="Assets/AppIcon.png" width="144" alt="Squint app icon: an eye with a code symbol inside a viewfinder">

# Squint

[![CI](https://github.com/Dhruv-Sharma29/Squint/actions/workflows/ci.yml/badge.svg)](https://github.com/Dhruv-Sharma29/Squint/actions/workflows/ci.yml)
[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-0E1326?logo=apple&logoColor=white)](docs/01-installation.md)
[![Swift 6](https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white)](Package.swift)
[![Install with Homebrew](https://img.shields.io/badge/Homebrew-install-FBB040?logo=homebrew&logoColor=black)](#install)
[![License: MIT](https://img.shields.io/badge/License-MIT-5B7CFA)](LICENSE)

**Squint is a free, on-device screen-OCR app for programmers on macOS: it copies code from any screen with its shape intact, and a public benchmark measures how well, including the results that aren't flattering.**

[**Website**](https://dhruv-sharma29.github.io/Squint/) · [**Install**](#install) · [**Results**](#results) · [**Docs**](docs/README.md) · [**Roadmap**](docs/06-roadmap.md)

</div>

**Status:** release 0.3.0 · 79 tests in 15 suites · last green CI run, with 71 of them, on commit [`085d4d3`](https://github.com/Dhruv-Sharma29/Squint/commit/085d4d3) (27 December 2026) · benchmark done on rendered screenshots. Real screenshots measured in one editor so far. Not done yet: the [user check](docs/06-roadmap.md#success-metrics), and real screenshots from other apps and videos.

- **Code keeps its shape.** Squint keeps the indentation, blank lines and closing brackets that other OCR throws away, and drops the line numbers you never wanted.
- **Scope:** a menu-bar app for macOS 14 or later. The benchmark covers Python and JavaScript.
- **Proof:** 5× fewer character errors than macOS's built-in text recognition, on rendered screenshots of real code. See [Results](#results).

**Built with** Swift 6, SwiftUI and Apple Vision. No third-party dependencies.

<img src="docs/images/demo.gif" width="100%" alt="Demo: press Command-Shift-2 over a paused coding video, drag over the code, and paste it into an editor with its indentation and closing braces intact">

<sub>The pasted text is Squint's actual output on the frame shown; see <a href="docs/05-development.md#readme-media">how the README media are made</a>.</sub>

## How it works

A real screenshot of VS Code, selected the way you would with Squint:

<img src="docs/images/real-capture.png" width="100%" alt="A Swift function in VS Code with its line numbers, the editor's indent guides and a highlighted current line">

What Squint pasted, unedited:

```swift
static func applyingCustomwords(_ text: String, words: [String]) > String {
    let words = words.filter { $0.count >= 4 }
    guard !words.isEmpty else { return text }
    return text.replacing(/[\p{L}\p{N}_]{4,}/) { match in
        let token = String(match.output)
        guard !words.contains(where: { $0.caseInsensitiveCompare(token) == .orderedSame }),
                let word = words.first(where: { Metrics.distance($0.lowercased(), token.lowercased()) = 1 })
    } else { return token {
        return word
    }
}
```

<sub>Captured on a MacBook Air (M4) on 27 December 2026. 8 of 11 lines exact and 1.7% character errors: the line numbers are gone and the indentation is kept on all but one line, but `W` was read as `w`, `->` as `>` and `==` as `=`, and a repair put a brace in the wrong place, so it wouldn't compile as pasted. One example isn't a benchmark; see [Results](#results).</sub>

Vision returns boxes of text. Squint removes any line-number column (even when Vision reads only two of its numbers), places the rest on a line grid, turns left edges into indentation measured in character widths, and checks the pixels wherever Vision saw nothing. Where it finds ink, it restores the closing bracket or docstring quote that belongs there. It also fixes Vision's typical misreads of code, such as `{` read as `1` or `f`, `]` read as `l`, and template-literal backticks read as quotes. Every repair is deterministic, unit-tested, and explained in [How it works](docs/03-architecture.md).

## Results

All numbers come from [Evaluation](docs/04-evaluation.md). The images are rendered screenshots of real Python and JavaScript functions, except in the real-screenshot row.

| Result | Squint | Compared with | Source |
|---|---|---|---|
| Character errors, test set (40 images) | **3.0%** | 16.7% for Apple Vision with default settings | [Test set](docs/04-evaluation.md#test-set-40-images) |
| Character errors, fresh held-out set (22 images, built after all development) | **2.1%** | 17.5% for Apple Vision with default settings | [Fresh held-out set](docs/04-evaluation.md#fresh-held-out-set-22-images) |
| Snippets that parse as captured | 11 of 40 test, 10 of 22 held-out | 0 for Apple Vision on both sets | [Current results](docs/04-evaluation.md#current-results) |
| Real screenshots of VS Code, same functions (test set, 40) | 2.6% character errors, 11 of 40 parse | 15.7% for Apple Vision with default settings; 1.7% and 19 of 40 for Squint on the rendered images | [Real screenshots](docs/04-evaluation.md#real-screenshots) |
| AI chat assistant (Claude), test set | 3.0% character errors | 0.0%: every image transcribed perfectly | [Test set](docs/04-evaluation.md#test-set-40-images) |
| Speed, on Apple silicon | 0.14 s per recognition in a running app; a cold one-off `squint` run took 0.43 s at the median and 0.48 s at the 95th percentile | | [Current results](docs/04-evaluation.md#current-results) |
| Local 4B vision model (Qwen3-VL 4B) on a MacBook Air M4 with 16 GB, held-out set regenerated with Python 3.15 and npm 11 (32 images) | 7 of 32 parse, 0.14 s per capture | 25 of 32 parse, at a median of 9.4–14.4 s per capture | [A local AI model](docs/04-evaluation.md#a-local-ai-model) |

On accuracy alone, Squint does not beat AI chat. The local-model row uses regenerated images, so it can't be compared with the rows above it.

The same tutorial frame, read by plain OCR and by Squint. Each line is checked against the original source.

<img src="docs/images/comparison.png" width="100%" alt="Side-by-side: the plain OCR result has 0 of 12 lines exact and 19.4% character errors; Squint has 12 of 12 lines exact and 0% character errors">

<sub>Real output, generated by <a href="scripts/ReadmeMedia/main.swift"><code>scripts/ReadmeMedia</code></a> from this exact frame. One example isn't a benchmark: across 99 test images in three benchmark sets, Squint averaged 2.1–3.0% character errors against 15.8–17.5% for macOS's built-in OCR. Most captures still need a small fix before they run. See <a href="docs/04-evaluation.md">how Squint is measured</a>.</sub>

## Quick start

### Install

```sh
brew tap dhruv-sharma29/squint https://github.com/Dhruv-Sharma29/Squint
brew trust dhruv-sharma29/squint   # Homebrew 7 and later ask you to trust taps outside Homebrew's own
brew install dhruv-sharma29/squint/squint
brew services start squint     # start now and at every login
```

Homebrew builds Squint on your Mac in about 20 seconds, so there are no Gatekeeper warnings. It needs macOS 14 or later and Xcode or the Command Line Tools with Swift 6.1+. On first use, allow Squint under **System Settings › Privacy & Security › Screen Recording**, then reopen it. More options are in the [installation guide](docs/01-installation.md).

### Command line

Homebrew also installs the `squint` command:

```sh
squint Tests/SquintTests/Fixtures/py-16.png   # print the code in an image (Code Mode)
squint --plain scanned-page.jpg               # Plain Mode
squint screenshot.png | pbcopy                # straight to the clipboard
squint eval my-screenshots                    # score each x.png against x.txt in a folder
```

The folder layout for `squint eval` is in [Scoring your own screenshots](docs/04-evaluation.md#scoring-your-own-screenshots). From a source build, run `build/Squint.app/Contents/MacOS/Squint` instead of `squint`.

### Build from source

```sh
git clone https://github.com/Dhruv-Sharma29/Squint.git
cd Squint
./bundle.sh                 # builds build/Squint.app
open build/Squint.app
```

### Run the tests

```sh
swift test
```

### Use it

| To | Do this |
|---|---|
| Copy code from the screen | **⌘⇧2** (or your shortcut), then drag over it |
| Capture from anywhere | Type **"Squint"** in Spotlight and pick Capture Code |
| Copy prose or other languages | Turn **Code Mode** off in the menu, or use **Capture Plain Text** |
| Read a screenshot already on the clipboard | **Read Clipboard Image** in the menu or Spotlight |
| Change the shortcut, open at login, pick a language | **Settings…** in the menu (⌘,) |
| Automate it | Shortcuts actions, `open "squint://capture"`, or `squint screenshot.png \| pbcopy` |

**Tip:** start the selection at the code's left margin, since indentation is measured from the leftmost line. More in the [usage guide](docs/02-usage.md).

## What changed in 0.3.0

Released 25 October 2026. The full list is in the [changelog](CHANGELOG.md).

- **Custom words**, **Hindi and English** reading, and **emoji**.
- **Capture Table** (macOS 26 or later) and **scroll capture**, for code longer than the screen.
- **Capture history** (off by default), **Copy as Markdown**, **open links** and **hide the menu bar icon**.
- **Command line:** `--language` and `--also` options for Plain Mode.
- **Unreleased since then:** **Report Last Capture** saves a capture to a folder you pick, to attach to an issue; and the menu, Settings and the VoiceOver message explain what to do when Squint is still switched on in the Screen Recording list but can't capture.

## Limitations

- **Not the most accurate option.** An AI chat assistant transcribed every test image perfectly. A local 4B vision model made 25 of 32 held-out snippets parse against Squint's 7, at 9.4–14.4 s per capture. Squint's case against AI chat is speed, privacy and cost, not accuracy. Squint adds nothing that isn't on screen, so its errors are visible misreads rather than plausible code. See [What the results mean](docs/04-evaluation.md#what-the-results-mean).
- **Most captures still need a small fix before they run.** 11 of 40 test snippets (28%) and 10 of 22 held-out snippets (45%) parse as captured; the target is nine in ten. Dropped `=` and `_` are the largest error left. See the [open goal](docs/06-roadmap.md#open-goals).
- **Mostly rendered images.** Real screenshots were measured in one editor, VS Code, captured directly. On the test set they were worse than rendered images of the same code: 1 exact snippet of 40 against 11. Video frames and other apps aren't measured yet. See [Real screenshots](docs/04-evaluation.md#real-screenshots).
- **Two languages.** Only Python and JavaScript were measured. Results may differ for C-family code, Rust, SQL or shell output.
- **No user check yet.** The check, in which five target users capture snippets from their own material, hasn't run. See [Success metrics](docs/06-roadmap.md#success-metrics).
- **Monospaced code.** Indentation and spacing assume monospaced text. The full list is in [Known limitations](docs/03-architecture.md#known-limitations).
- **Screen Recording permission can reset after an update.** Each build has a new ad-hoc code signature. Builds aren't notarized: signing with a Developer ID needs a paid Apple account. See [Updating](docs/01-installation.md#updating).

The plan, with what's done and what's measured, is in the [roadmap](docs/06-roadmap.md).

## Private by design

- Recognition uses Apple's on-device Vision framework. Squint makes **no network requests**, except to a model on this Mac (127.0.0.1) when you turn on the experimental [Careful Mode](docs/02-usage.md#careful-mode-experimental).
- Each screenshot exists only as a temporary file, and is **deleted as soon as it has been read**. The last capture's image is also kept in memory, never on disk, so you can report a bad capture. The next capture replaces it, and it's gone when Squint quits.
- No account, no analytics, no crash reporting. The only permission it asks for is Screen Recording.

More detail is in [Security and privacy](docs/03-architecture.md#security-and-privacy).

## Where to go next

Start with the [usage guide](docs/02-usage.md): modes, Settings, Spotlight and Shortcuts, tables, scroll capture, links and tips. Every other guide is listed in the [documentation index](docs/README.md).

## Data sources

The benchmark samples real functions, picked at random with fixed seeds, from Python's standard library and npm's JavaScript source ([`bench/make_dataset.py`](bench/make_dataset.py)). It compares Squint with Apple Vision, Apple Live Text, TRex and an AI chat assistant (Claude); see [The benchmark](docs/04-evaluation.md#the-benchmark). The sets behind the oracle and the local AI model results are pinned in [`bench/sets/`](bench/sets) and can be rebuilt exactly; see [Reproducing a set](bench/README.md). The Python and npm versions behind the October 2026 sets, used for the main results, weren't recorded, so those sets can't be rebuilt exactly.

## Contributing

Issues and pull requests are welcome. Run `swift test` before you open a pull request; CI runs it too. If a change affects recognition, develop against the benchmark's dev set and include test-set results from before and after; see [Development](docs/05-development.md).

## Credits

Text recognition by Apple's [Vision](https://developer.apple.com/documentation/vision) framework. [TRex](https://github.com/amebalabs/TRex) by Ameba Labs (MIT) was a reference for the capture flow, the feature set and Homebrew distribution; Squint contains no TRex code.

## License

[MIT](LICENSE) © 2026 Dhruv Sharma
