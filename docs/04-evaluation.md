# Evaluation

To show Squint is better than other tools, you have to measure it. This page covers the metrics, the benchmark, the current results (including where Squint loses), and what the results can't tell you.

- [Headline](#headline)
- [Metrics](#metrics)
- [The benchmark](#the-benchmark)
- [Current results](#current-results)
- [Real screenshots](#real-screenshots)
- [A local AI model](#a-local-ai-model)
- [How Squint got here](#how-squint-got-here)
- [What the results mean](#what-the-results-mean)
- [Threats to validity](#threats-to-validity)
- [Scoring your own screenshots](#scoring-your-own-screenshots)

## Headline

On screenshots of real-world code that Squint was never tuned on, **Squint made 2.1–3.0% character errors, against 15.8–19.2% for the OCR built into macOS, Apple Live Text and TRex**: at least 5.4× fewer. It beat each of them on 98 of 99 images, at about 0.14 s per capture, offline.

**An AI chat assistant (Claude) transcribed every image perfectly**, including a set with renamed identifiers it couldn't have memorized. On accuracy alone, Squint does not beat AI chat. Squint gets most lines exactly right (57–75%), but only 16–45% of captures parse as pasted, depending on the set. Usually one or two misread characters are the problem.

## Metrics

| Metric | Definition | Better |
|---|---|---|
| **Character error rate** | Levenshtein edit distance between output and ground truth, divided by the number of ground-truth characters. Whitespace counts. | Lower |
| **Lines exact** | Share of lines identical to the ground truth at the same position, including indentation | Higher |
| **Snippet exact** | The whole capture is identical to the source: paste it and nothing needs fixing | Higher |
| **Parses** | Python compiles it, or `node --check` accepts it | Higher |

Trailing whitespace, trailing blank lines and a Markdown fence around a whole answer are ignored for every system, since none of them is visible on screen.

Blind spots: character error rate weighs a missing space the same as a wrong symbol, though only one may break the code. *Lines exact* is positional, so one dropped line shifts everything after it. That's intended, because a dropped `}` breaks the code.

## The benchmark

Everything is in [`bench/`](../bench/README.md) and can be re-run.

- **Real functions**, picked at random with fixed seeds from Python's standard library and npm's JavaScript source, 6–22 lines each.
- **Realistic rendering:** 6 editor themes, 6 monospaced fonts at 12–20 pt, line numbers on about 40% of images, and three conditions: a Retina screenshot, or a paused 1080p or 720p video.
- **Four sets, kept apart:**

| Set | Images | Used for |
|---|---|---|
| Development | 40 (20 Python, 20 JavaScript) | Finding failures and tuning. Never reported as evidence. |
| Test | 40 (20 Python, 20 JavaScript) | Reporting. Run after each round of development. |
| Renamed identifiers | 37 (the test snippets, renamed) | Ruling out memorization by AI models |
| Fresh held-out | 22 (20 Python, 2 JavaScript) | Final numbers: created after all development was done and never looked at during it |

- **Five systems:** Squint, Apple Vision with default settings, Apple Live Text, TRex's own engine, and an AI chat assistant (Claude) that could open only the images; its file access was checked afterwards. TextSniper isn't included: it's paid and can't be scripted. The AI baseline was run on the test and renamed sets.

## Current results

Squint after the Phase 2 accuracy work (October 2026). Version 0.2.0's results are in the history below.

### Test set (40 images)

| System | Character error rate | Lines exact | Snippet exact | Parses |
|---|---|---|---|---|
| **Squint** (Code Mode) | **3.0%** | **65%** | 6/40 | 11/40 |
| Apple Vision, default settings | 16.7% | 2% | 0/40 | 0/40 |
| TRex | 18.6% | 2% | 0/40 | 0/40 |
| Apple Live Text | 18.8% | 4% | 0/40 | 0/40 |
| Claude (AI chat) | 0.0% | 100% | 40/40 | 40/40 |

Per image, Squint had fewer errors than Apple Vision, TRex and Live Text on all 40 images (sign test, p ≈ 2 × 10⁻¹²), and more errors than Claude on 37 (3 ties).

### Renamed identifiers (37 images)

| System | Character error rate | Lines exact | Snippet exact | Parses |
|---|---|---|---|---|
| **Squint** (Code Mode) | **2.9%** | **57%** | 4/37 | 6/37 |
| Apple Vision, default settings | 15.8% | 2% | 0/37 | 0/37 |
| TRex | 17.7% | 1% | 0/37 | 0/37 |
| Apple Live Text | 17.9% | 2% | 0/37 | 0/37 |
| Claude (AI chat) | 0.0% | 100% | 37/37 | 37/37 |

### Fresh held-out set (22 images)

| System | Character error rate | Lines exact | Snippet exact | Parses |
|---|---|---|---|---|
| **Squint** (Code Mode) | **2.1%** | **75%** | 4/22 | 10/22 |
| Apple Vision, default settings | 17.5% | 6% | 0/22 | 0/22 |
| Apple Live Text | 19.0% | 2% | 0/22 | 0/22 |
| TRex | 19.2% | 5% | 0/22 | 0/22 |

Squint beat Apple Vision, Live Text and TRex on all 22 images (p = 4.8 × 10⁻⁷).

### Conditions (test set, Squint)

| Condition | Character error rate |
|---|---|
| Retina screenshot | 2.7% |
| Paused 1080p video | 3.0% |
| Paused 720p video | 3.3% |
| No line numbers / with line numbers | 2.5% / 3.8% |

**Speed:** 0.14 s per recognition in a running app, on Apple silicon. A cold one-off `squint` run, including start-up, took 0.43 s at the median and 0.48 s at the 95th percentile.

Per-image scores: [`bench/results-data.csv`](../bench/results-data.csv), [`results-data-novel.csv`](../bench/results-data-novel.csv), [`results-data-holdout.csv`](../bench/results-data-holdout.csv) and [`results-data-dev.csv`](../bench/results-data-dev.csv).

## Real screenshots

*December 2026.* Every result above comes from rendered images. These come from screenshots of a real editor. Each snippet of the regenerated sets (the ones in [A local AI model](#a-local-ai-model)) was opened in VS Code 1.151 on a MacBook Air M4, captured as that window alone, and cropped to the code with a small margin, like a loose drag over it ([`bench/capture_real.py`](../bench/capture_real.py)). Each set has its own editor setups, so no setup appears in two sets, and the held-out set was captured last. Squint was the same build for real and rendered images.

| Set | Editor setups | Squint CER | Lines exact | Snippet exact | Parses | Apple Vision CER | Live Text CER |
|---|---|---|---|---|---|---|---|
| Development (40) | Dark Modern, Menlo 12; Light Modern, Monaco 14 | 5.5% | 56% | 2/40 | 5/40 | 17.3% | 22.1% |
| Test (40) | Solarized Dark, Menlo 15; Quiet Light, Courier New 14, no line numbers | 2.8% | 63% | 1/40 | 11/40 | 15.7% | 20.6% |
| Held-out (32) | Monokai, Andale Mono 16; Light+, Monaco 13, no line numbers | 2.1% | 74% | 3/32 | 10/32 | 16.9% | 19.8% |

Squint beat Apple Vision and Live Text on 108 of the 112 real screenshots.

**The same snippets, real against rendered** (Squint):

| Set | Character errors | Snippet exact | Parses | Real worse / better per image |
|---|---|---|---|---|
| Development | 5.5% vs 2.3% | 2 vs 6 | 5 vs 12 | 25 / 11 (p = 0.03) |
| Test | 2.8% vs 2.1% | 1 vs 10 | 11 vs 18 | 28 / 11 (p = 0.01) |
| Held-out | 2.1% vs 2.4% | 3 vs 2 | 10 vs 7 | 10 / 18 (p = 0.18) |

- **On the test set, real screenshots were clearly worse.** Exact snippets fell from 10 to 1. On the held-out set there was no difference beyond chance.
- **The editor setup mattered more than real against rendered.** Squint's character errors ranged from 1.9% (Quiet Light) to 5.5% (Light Modern) by setup.
- **What a real editor adds,** found on the development set only, so test and held-out stay untouched:
  - **Line numbers that stayed.** On 5 of the 40 development screenshots, Squint kept the line number "1", which shifted every line's indentation. There were two causes. VS Code draws every number except the current line's dimly, so Vision often read only the "1", and Squint needed two numbers to find a gutter. And in a short snippet, VS Code's narrow gap between numbers and code made the unindented first line look as if it started in the number column.
  - **The lightbulb.** On 10 of the 20 JavaScript development screenshots, VS Code's yellow code-action lightbulb at the start of a line was read as a letter glued to the code, as in `Qif(value == null` for `if (value === null`. An earlier version of this page blamed indent guides; magnifying the screenshots showed the lightbulb.
  - **The editor's own text rendering,** with misreads such as `const` read as `fonst`.
- **Limits:** one editor, one Mac and display, and windows captured directly. There was no video compression or scaling, and the crops were computed, not dragged by a person.

**After fixing both** (December 2026): the gutter now counts with one number when the others show as ink in its column, the number column is judged in characters rather than line heights, and a saturated yellow shape wider than a character at the start of a line is dropped. The fixes were developed on the development set, then measured once on test and held-out. Both builds include the fix for lines holding only `{`.

| Real set | Character errors | Snippet exact | Parses |
|---|---|---|---|
| Development | 5.5% → 4.0% | 2 → 6 | 5 → 10 |
| Test | 2.8% → 2.6% | 1 → 1 | 11 → 11 |
| Held-out | 2.1% → 1.9% | 3 → 5 | 10 → 12 |

- **On test and held-out, few screenshots changed:** 1 and 3 got better, none worse. That's not statistically significant.
- **No regressions on rendered images:** across all eight rendered sets, no image got worse, and 1–9 per set got better, mostly where a gutter used to be kept. The rendered test set went from 2.1% to 1.7%.
- **Real is still worse than rendered:** on the test set, with the fixes, 2.6% against 1.7% character errors and 1 against 11 exact snippets.

Per-image scores: [`bench/results-data-real.csv`](../bench/results-data-real.csv), [`results-data-real-holdout.csv`](../bench/results-data-real-holdout.csv) and [`results-data-real-dev.csv`](../bench/results-data-real-dev.csv). The screenshots contain the benchmark's code, so they stay out of the repository, like the rendered ones.

## Hindi and English

Plain Mode on 18 sentences rendered at two sizes (36 images; [`bench/hindi`](../bench/README.md#hindi-and-english)), character error rate:

| Plain Mode language | Devanagari | Devanagari with English words | Hinglish (Latin letters) |
|---|---|---|---|
| Detected (the default) | 0% | 10.0% | 0% |
| Hindi | 0% | 0% | 76.7%: written out in Devanagari |
| English | 100%: unreadable | 44.0% | 0% |
| Hindi and English, either order | as the first language | | |
| **Detected, plus Hindi when unsure** | **0%** | **2.9%** | **0%** |

Detection picks English for a line that is mostly English words and drops the Devanagari (`आज का standup cancel है।` came back as `stand cancel`). Squint now reads such a line in Hindi as well and keeps the reading Vision is more confident in, whenever someone has Hindi, or another language Vision reads, in System Settings › General › Language & Region. On a Mac with only English there, nothing changes.

**Limits.** Rendered lines in the system font, black on white; real screenshots, handwriting and other Indian languages weren't measured.

## Emoji

Vision can't read emoji. It skips them or reads `:` or `*`, and it can drop the text after one: `console.log("done ✅")` came back as `console.log("done`. Squint finds glyph-sized, shaded or colourful blobs, compares each with all 1,436 emoji in Apple Color Emoji, and keeps only close matches that no other emoji comes near. It then draws `##` over each emoji, lets Vision read the line again, and swaps the `##` back.

**Method.** 300 lines rendered with random emoji (out of all 1,436), code words in syntax colours and plain text: light and dark themes, monospaced and proportional fonts, 12–36 pt, at 1× and 2×. Scored end to end through the `squint` command. A separate check: the 142 benchmark screenshots, which contain no emoji, must come out unchanged.

| | Before | After |
|---|---|---|
| Emoji found | 0 of 465 | **354 of 465 (76%)** |
| Emoji wrong or invented | — | **0** |
| Lines exactly right | 49 of 300 | **162 of 300** |
| Benchmark screenshots changed | — | **0 of 142** |

By on-screen size: 32 px and larger, 85%; 20–31 px, 78%; under 20 px, 50%. Code at 13 pt on a Retina display is about 26 px.

**Speed.** About 35 ms more per capture (0.08 → 0.12 s on the benchmark), and 0.1 s once, the first time emoji glyphs are needed.

**Limits.** Rendered lines, not real screenshots; Apple's emoji art only (screenshots from Windows, Android or many websites use other art); no skin-tone, multi-person or keycap sequences. The detector was tuned on these rendered lines and the benchmark images, so the numbers are optimistic until it's scored on fresh real screenshots.

## A local AI model

*December 2026.* Can a vision-language model that runs on the user's own Mac do Squint's job? `qwen3-vl:4b-instruct` (4-bit, 3.3 GB, served by Ollama 0.33.2) was given the same transcription prompt as the AI chat baseline ([`bench/vlm.py`](../bench/vlm.py)), on a MacBook Air M4 with 16 GB.

These sets were regenerated with Python 3.15 and npm 11, so they aren't the images in the tables above (see [Threats to validity](#threats-to-validity)). Squint, Apple Vision and Live Text were run again on the same images.

| Set | System | Character error rate | Lines exact | Snippet exact | Parses |
|---|---|---|---|---|---|
| Test (40) | Squint | 2.1% | 73% | 10/40 | 18/40 |
| | Qwen3-VL 4B | 4.4% | 57% | 13/40 | **38/40** |
| | Hybrid | **1.3%** | **75%** | **17/40** | 36/40 |
| Held-out (32) | Squint | 2.4% | 71% | 2/32 | 7/32 |
| | Qwen3-VL 4B | 4.7% | 57% | 10/32 | **25/32** |
| | Hybrid | **1.2%** | **74%** | **14/32** | 24/32 |
| Renamed (37) | Squint | 2.8% | 69% | 6/37 | 13/37 |
| | Qwen3-VL 4B | 4.6% | 57% | 13/37 | **37/37** |
| | Hybrid | **1.7%** | **78%** | **18/37** | **37/37** |

*Hybrid* is the model's text with each line's indentation taken from Squint's output, which Squint measures from the pixels ([`bench/hybrid.py`](../bench/hybrid.py)); see below.

Per image, neither Squint nor the model was reliably better on character errors (held-out: Squint better on 17, worse on 13, p = 0.58). Apple Vision and Live Text scored 14.6–19.4% on these sets, as before.

**Why the two measures disagree:**

- **The model reads characters better.** Ignoring whitespace, its character error rate was 0.2–0.5% against Squint's 1.5–1.8%. It got every non-space character right on 22 of 32 held-out images; Squint did on 2.
- **Squint reproduces indentation better.** The model changed JavaScript's indentation width (to tabs or another width) on 46 of 50 JavaScript images, and flattened Python's aligned continuation lines. That accounts for most of its character errors. The code still parses, but it isn't what was on screen.
- **The model sometimes rewrites code.** Some of its changes still parse but mean something different: a template literal (`` `Missing: ${entry.name}@${entry.version} from lock file` ``) became a plain string, so the values are no longer substituted. `node[_include]` became `node._include`, and `newpassword` became `newPassword`. On the renamed set, the made-up name `spireGrove` became the real word `spineGrove`. Squint adds nothing that isn't on screen, so its errors are visible misreads rather than plausible code. Parse counts therefore overstate how often the model's output is right.
- **No sign of memorization.** Its error rate on renamed identifiers (4.6%) was about the same as on the original code (4.4%).
- **Speed:** a median of **9.4–14.4 s** per capture with the model already loaded, and 16–25 s at the 95th percentile. Squint takes 0.14 s. The slowest set was measured while the laptop was hot. Sustained runs heated the fanless Mac enough that the benchmark had to pause 15–45 s between images.

**The hybrid: the model's characters, Squint's indentation.** Lines are matched by their text, ignoring whitespace, and each of the model's lines takes the indentation of its match in Squint's output. Text processing only: no extra model run, and no tuned settings.

- It **cut Squint's character errors by 40–50%** on every set (held-out 2.4% → 1.2%, test 2.1% → 1.3%). It beat Squint on 25 held-out images and lost on 3 (sign test, p = 3 × 10⁻⁵).
- **Exact snippets** rose to 14 of 32 held-out, against Squint's 2 and the model's 10.
- It parsed 24 of 32 held-out snippets, against the model's 25. The difference is where Squint itself measured one line's indentation wrong, which the hybrid inherits (4 images over all sets).
- It still takes the model's time, about 10 s, and it keeps the model's rewrites, such as the template literal above.
- **Caveat:** the idea came from looking at these sets' outputs, so they're no longer untouched for it. It has no parameters that were tuned on them, but it should be confirmed on fresh images before anything ships.

**What it means:** Squint is no longer clearly the most accurate on-device option. A free 4B model that runs on a 16 GB Mac produces code that parses more than three times as often (25 vs 7 of 32 held-out snippets). Squint is 70–100× faster, needs no 3.3 GB download, keeps indentation exactly, and never rewrites code into something that wasn't there. A model used as an opt-in, slower mode is worth considering, and the hybrid is the strongest form measured so far. It now ships as the experimental Careful Mode, off by default. On one real screenshot of VS Code (`docs/images/real-capture.png`) it did worse than Squint alone: 2.3% against 1.7% character errors, 5 against 8 lines exact, with the function renamed and two lines joined. So it needs measuring on real screenshots before it's recommended; see the [roadmap](06-roadmap.md#open-goals). Not measured: other models, fresh images for the hybrid, and real screenshots.

## C, C++, Java and shell

*December 2026.* Students copy C, C++, Java and shell from lectures, so the benchmark now covers them too ([`make_dataset.py --langs`](../bench/README.md#more-languages)). Squint's code wasn't changed for the first measurement below. A fix for the failure it found came after, and is measured [further down](#the-fix-for-lone-braces).

**Method.**

- **Snippets:** 20 real functions per language in each set, 6–22 lines, picked at random with fixed seeds from sources installed on the Mac. At most 2 come from one file and 5 from one package.
  - C: Homebrew-installed `.c` files. In the test and held-out sets, 16–17 of the 20 come from the C extensions of Ruby gems that Homebrew bundles (prism, rbs, msgpack and others). The rest come from libusb's and pycparser's examples and a Python test file.
  - C++: the headers of Homebrew's C++ libraries (Abseil, Highway, simdjson, fmt, Node, GPGME++) and installed `.cpp` files.
  - Java: the JDK 25.0.1 `src.zip`.
  - Shell: the sh and bash scripts that come with macOS 27.3, with Homebrew, and with Homebrew's packages (gettext, libtool, GnuPG, net-snmp and others).
  - Only snippets that parse are kept. Tabs are shown as 4 spaces, VS Code's default.
- **Three sets from different source files.** Each file goes to the development, test or held-out set by a hash of its name. The development set was used only to check the pipeline and look for failures. The test set came next. The held-out set was built and scored last. Test and held-out outputs were counted, not read.
- **Rendering and systems:** the same rendering as the Python and JavaScript sets. Squint's Code Mode (release build), Apple Vision with default settings and Apple Live Text, run on a MacBook Air M4 (16 GB, macOS 27.3). TRex and the AI chat baseline weren't run.
- **Parse checks:**
  - C and C++: `clang -fsyntax-only` (Apple clang 21) with the standard headers, as C17 and C++20. Only clang's parse and lexical errors count, since the Python and JavaScript checks don't look names up either.
  - Java: `javac` 25 stopped after parsing, with the method inside a class.
  - Shell: `bash -n` (macOS's bash 3.2).

**Test set (80 images, 20 per language), before the fix:**

| Language | Squint CER | Lines exact | Snippet exact | Parses | Apple Vision CER | Live Text CER |
|---|---|---|---|---|---|---|
| C | **6.2%** | 51% | 1/20 | 4/20 | 19.4% | 23.2% |
| C++ | **4.3%** | 55% | 3/20 | 9/20 | 11.3% | 12.6% |
| Java | **3.0%** | 69% | 3/20 | 5/20 | 19.4% | 20.8% |
| Shell | **4.8%** | 58% | 0/20 | 3/20 | 22.1% | 25.2% |
| All | **4.6%** | 58% | 7/80 | 21/80 | 18.1% | 20.4% |

**Held-out set (80 images, 20 per language), before the fix:**

| Language | Squint CER | Lines exact | Snippet exact | Parses | Apple Vision CER | Live Text CER |
|---|---|---|---|---|---|---|
| C | **3.7%** | 57% | 1/20 | 3/20 | 15.0% | 20.7% |
| C++ | **2.1%** | 65% | 2/20 | 5/20 | 10.1% | 10.7% |
| Java | **3.7%** | 66% | 5/20 | 11/20 | 18.8% | 19.7% |
| Shell | **6.9%** | 59% | 0/20 | 3/20 | 21.1% | 25.5% |
| All | **4.1%** | 62% | 8/80 | 22/80 | 16.3% | 19.2% |

- **Squint against the built-in OCR:** Squint made fewer errors than Apple Vision on 73 of 80 test images (p ≈ 10⁻¹⁵) and 77 of 80 held-out images (p ≈ 10⁻¹⁹). Against Live Text it was 74 of 80 and 78 of 80 (two-sided sign test). Apple Vision and Live Text got no snippet exactly right, and at most 5 of 80 parsed.
- **Against Python and JavaScript:** Squint made more character errors here (4.1–4.6% before the fix, 3.6–4.7% with it) than on the Python and JavaScript sets rendered the same way in December (2.1–2.8%, [above](#a-local-ai-model)).
- **Speed:** 0.34 s per image at the median and 0.39 s at the 95th percentile, through the `squint` command including start-up.

**Where Squint fails: a brace alone on its line.** In GNU-style C, a function's `{` sits on the line after its signature, and many shell functions are written the same way. In 24 of 80 test and 25 of 80 held-out snippets, `{` stands alone on a line:

| Snippets | Squint CER | Snippet exact | Parses |
|---|---|---|---|
| With a lone `{` (test / held-out) | 6.2% / 6.7% | 0/24 / 0/25 | 2/24 / 2/25 |
| Without one (test / held-out) | 3.9% / 2.9% | 7/56 / 8/55 | 19/56 / 20/55 |

Vision often skips a line that holds only a brace. Squint fills a skipped line with the closer of the innermost open bracket ([`Recognizer.render`](../Sources/Squint/OCR/Recognizer.swift)). When the skipped line is the opening `{` itself, nothing is open, so Squint leaves that line blank, and the function's last `}` is dropped too. Python has no braces, and the npm JavaScript in the other sets puts `{` at the end of a line, so those sets never showed this. This was found on the development set.

**Caveats:**

- **Rendered images**, as in the other sets. Real screenshots weren't measured.
- **Library code, not lecture code.** The C++ is mostly template-heavy header code, the shell scripts are installers and system tools, and the length limits favour short functions. Lecture code is probably simpler.
- **The parse checks differ in strength.** `bash -n` accepts almost anything with balanced quotes and keywords, so the shell parse rate says little. Code that doesn't parse without its own headers (macro-heavy C, for example) was left out of the sets.
- **Small samples per language.** One image moves a language's exact or parse count by 5 points, and a language's error rate moved by up to 2.5 points between the two sets (C: 6.2% test, 3.7% held-out). The overall rows are steadier than the per-language ones.
- **Indentation weighs differently.** The C++ is indented with 2 spaces, so indentation is 6% of its characters, against 12–16% for the other languages. Apple Vision and Live Text drop indentation, which is part of why they do better on C++.
- **Swift and SQL aren't included.** The Mac has no usable source for them. The SDK's Swift interfaces keep only inlinable function bodies, with comments blanked out, and only 12 modules have usable ones. The 5 SQL files on the Mac are MySQL or PostgreSQL, which `sqlite3` can't check. `score.py` can still parse Swift (`swiftc -parse`).
- **The sets depend on what's installed.** They're pinned in [`bench/sets/`](../bench/sets/) with the Homebrew, macOS and JDK versions. Homebrew's own scripts change with every `brew update`, so the pins name the Homebrew commit.

### The fix for lone braces

Two changes in [`Recognizer`](../Sources/Squint/OCR/Recognizer.swift), developed on the development set:

- **A skipped line after a header is a `{`.** When Vision skips the line right after a signature, control statement or type declaration that has no `{`, or after a shell function's `name()`, and the next line is indented deeper, Squint writes `{` there. That opens a block, so the function's last `}` comes back too. The indent check keeps a closer after a call (`use(x)`, then `})`) a closer. A lone `{` read as `1`, and a shell function's `()` read as `O` or `•`, are repaired the same way. An `else` after a `{` on a line of its own no longer gets a `}` put in front of it.
- **Line spacing.** Where skipped braces and blank lines leave most gaps between rows two lines high, Squint took two lines as the spacing and lost every skipped line in between: 7 of 80 development images, and one Python development image. Now a gap of about half that, between two rows of real text, halves it.

**Results** (Squint only, same images before and after):

| Set | Squint CER | Lines exact | Snippet exact | Parses | Lone-`{` snippets: exact, parses |
|---|---|---|---|---|---|
| Test (80) | 4.6% → **4.1%** | 58% → 64% | 7 → 9 | 21 → 30 | 0 → 2 and 2 → 11, of 24 |
| Held-out (80) | 4.1% → **3.6%** | 62% → 68% | 8 → 12 | 22 → 33 | 0 → 4 and 2 → 13, of 25 |
| Fresh (80) | 5.2% → **4.7%** | 54% → 61% | 7 → 13 | 19 → 34 | 0 → 6 and 2 → 16, of 30 |

- **The test and held-out sets don't confirm the fix.** Their lone-brace counts were known before it was written. On the first run with the fix, one image in each got worse: an underscore read as a `—` on a row of its own, and a line number read as a tall `З`, each faked a half-line gap. The rule now counts only gaps between rows of real text, which changed nothing on the development sets. The table shows the final version: no image in any set made more character errors.
- **The fresh set confirms it.** It has 80 new snippets, picked with a new seed from the test and held-out shares of the source files, none of them already in a set ([`bench/sets/data-langs-fresh.json`](../bench/sets/data-langs-fresh.json)). It was built after the fix was written, and its outputs were counted, not read. Squint did better on 24 of its images and worse on none (two-sided sign test, p ≈ 10⁻⁷). The real-text rule changed none of its outputs.

**Fresh set by language (80 images):**

| Language | Squint CER | Snippet exact | Parses | Apple Vision CER | Live Text CER |
|---|---|---|---|---|---|
| C | 4.1% → **3.0%** | 3 → 5/20 | 4 → 11/20 | 15.5% | 19.6% |
| C++ | 5.8% → **5.5%** | 1 → 2/20 | 8 → 10/20 | 13.4% | 18.3% |
| Java | 3.6% → **3.6%** | 3 → 3/20 | 5 → 5/20 | 19.2% | 20.3% |
| Shell | 7.2% → **6.5%** | 0 → 3/20 | 2 → 8/20 | 22.4% | 26.5% |

- **Python and JavaScript:** on their development, test and held-out sets, rebuilt from the pins, the fix changed 3 of 112 outputs, all for the better. Development 2.3% → 2.0%, test 2.1% → 2.1% (10 → 11 of 40 snippets exact), held-out 2.4% → 2.3% (2 → 3 of 32).
- **Still wrong:** most remaining errors in lone-brace snippets are misread characters (`;` as `:`, `0` as `O`). The `{` stays lost when only two or three rows were read and every gap is two lines, when the header itself was misread beyond recognition, or when the last `}` follows a blank line (the search for closers below the last row stops at the first empty line).

Per-image scores before the fix: [`bench/results-data-langs.csv`](../bench/results-data-langs.csv), [`results-data-langs-holdout.csv`](../bench/results-data-langs-holdout.csv) and the development set's [`results-data-langs-dev.csv`](../bench/results-data-langs-dev.csv). With the fix: the fresh set's [`results-data-langs-fresh.csv`](../bench/results-data-langs-fresh.csv).

## How Squint got here

Test-set character error rate after each change. Every change was developed on the development set.

| Build | Change | Test set | Renamed |
|---|---|---|---|
| 0.1.0 | Code layout pass | 7.1% | 7.4% |
| | Remove line-number gutters (first version) | 4.1% | 3.7% |
| | Code-only misread repairs | 3.4% | 3.9% |
| 0.2.0 | Gutters detected from as few as two readable numbers | 3.2% | 3.4% |
| Phase 2 | Language-aware repairs, parse-guided repair, bracket handling, spacing from pixels | **3.0%** | **2.9%** |

**Being honest about the last row:** the misread repairs made two renamed-set images worse. The cause was a gutter safety check that one merged, misread number could veto. That fix was prompted by looking at test-set results, so the test sets are no longer fully untouched for that rule. That's why the **fresh held-out set** exists: it was built after all development, and is the cleanest estimate (2.4%).

**Phase 2, honestly:** the development set improved far more than the unseen sets (character errors 3.1% → 1.7%, lines exact 68% → 82%, parsing 8 → 28 of 40), the usual sign of rules fitted to the data they were built from. On the unseen sets, character errors fell by 0.2–0.4 points and parsing roughly doubled (test 5 → 11 of 40, held-out 8 → 10 of 22). Five of 102 test images got slightly worse, mostly where Vision missed an opening brace and a repair then lined a `}` up with the wrong one. Looking at those five led to two bug fixes (alignment limited to brace languages, so Python's `)` stays where Vision read it); the numbers above include them, so the test sets are no longer fully untouched for those two rules.

**Measured dead ends in Phase 2:** recovering underscores from the pixels (drawing them again for a second reading) helped some images and hurt as many, net zero on the development set, and was reverted. Taking the smallest gap between rows as the line spacing made five development images worse, so only captures of two or three rows use it.

**A measured dead end:** rebuilding the spaces in each line from Vision's per-word positions raised development-set errors from 4.1% to 12.5%. In accurate mode, Vision's word boxes are too approximate for that. The change was reverted and is documented in the code.

**Vision's alternative readings, measured before building (December 2026):** Vision can return up to 10 readings per line, and Squint uses only the first. Choosing among them would add nothing that isn't on screen, so the most it could gain was measured first ([`bench/oracle.py`](../bench/oracle.py), development set):

- **With Code Mode's settings, there are no alternatives.** With language correction off, Vision returned exactly one reading for all 573 lines, with both the older `VNRecognizeTextRequest` and the newer `RecognizeTextRequest`, and in fast mode too. Alternatives appear only with correction on, which takes a second recognition pass.
- **With correction on,** some alternative was exactly right, ignoring spaces, for 28 of the 97 rows Code Mode read wrong. Squint's repairs already fix 11 of those, which leaves **17 rows in 21 images**. Correction's own first reading fixed only 1 of the 97, and broke 15 of the 324 rows Code Mode read right.
- **Whole snippets:** choosing perfectly among the alternatives would correct every remaining error in only 3 of 40 images, and one of those already parses. The most parsing could gain is **2 snippets (12 → 14 of 40)**. Many of the fixable rows differ only in a letter's case (`dependson` → `dependsOn`, `startswith` → `startsWith`), which parses either way, so a parse check can't choose them. Only a model of code could, and its ceiling is the same 17 rows.

Not built: a second Vision pass on every capture for at most 2 of 40 snippets. The same ceiling also bounds a small code language model that scores the alternatives (plan item 4b), so that wasn't built either. The remaining errors need a better reading of the pixels, not a better choice among Vision's readings.

## What the results mean

1. **Among instant on-device tools, Squint is clearly the most accurate for code**, with 4.6–8× fewer character errors. A local AI model reads characters better but takes 70–100× longer per capture and changes indentation; see [A local AI model](#a-local-ai-model). The code-layout pass is what makes the difference: the same Vision engine without it scores 15.8–17.5%.
2. **AI chat is more accurate.** The renamed-identifier set shows it isn't memorization. Squint's case against AI chat is **speed, privacy and cost**, not accuracy. It's one keystroke and about 0.1 s, works offline, sends nothing anywhere, and is free.
3. **Most captures still need a small fix.** Squint gets 53–71% of lines exactly right, but one wrong character anywhere stops a snippet from parsing. The remaining errors are mostly characters Vision misreads or drops (`=`, `_`, `L` read as `l`), which layout can't recover. That's the next accuracy task in the [roadmap](06-roadmap.md).

## Threats to validity

- **Mostly rendered, not captured.** Most screenshots are realistic renders, not captures of real apps or real videos. Real captures add UI clutter, anti-aliasing quirks, scaling and selection mistakes. A first [real-screenshot benchmark](#real-screenshots) covers one editor, VS Code; screenshots from users and videos are still to come.
- **The held-out set is mostly Python** (20 of 22), because the pool of eligible JavaScript functions had already been used by the other sets.
- **One AI model, careful instructions.** Claude was given precise transcription rules and time to measure spacing. Quick chat use, other models or free tiers may do worse. That wasn't measured.
- **Two languages.** Results may differ for C-family code, Rust, SQL or shell output.
- **The sets depend on the installed Python and npm.** `make_dataset.py` samples functions from the local standard library and npm, so a different version draws mostly different snippets. Regenerated with Python 3.15 and npm 11 (December 2026), the development set scored 2.3% character errors and 12 of 40 parsing, against 1.7% and 28 of 40 for the published one. That fits the overfitting described above: on development snippets it wasn't tuned on, Squint scores like it does on the held-out set. Results are comparable only on the same images. Since December 2026 each set is pinned in [`bench/sets/`](../bench/sets/), and `make_dataset.py --from` rebuilds it exactly or names the versions it needs ([Reproducing a set](../bench/README.md)). The sets behind the earlier tables weren't pinned and can't be rebuilt.
- **TRex settings.** TRex ran with its default settings (English, accurate mode); other settings may score differently.
- **Earlier development samples.** The three synthetic samples used while building Squint (`fib`, `sum`, `groupBy`) are development data and aren't part of the benchmark.

## Scoring your own screenshots

`squint eval` scores a folder of screenshots against ground truth:

```text
my-screenshots/
├── django-view.png              # the screenshot
├── django-view.txt              # ground truth: the exact source, including indentation
├── django-view.textsniper.txt   # optional: another tool's output for the same image
└── ...
```

```sh
squint eval my-screenshots
```

It prints character error rate and exact lines per image and on average, for Squint, plain Vision and any `.textsniper.txt` outputs. For the full benchmark with all five systems, see [`bench/`](../bench/README.md).

**Real screenshots are the most valuable contribution.** Capture at native resolution, copy the ground truth from the original source rather than retyping it, and keep every screenshot from one video or deck together, so test images never leak into tuning.
