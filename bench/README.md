# Benchmark

Measures how accurately each tool turns a screenshot of code into code, on screenshots it was never tuned on. Results and their interpretation are in [docs/04-evaluation.md](../docs/04-evaluation.md).

## What's compared

| System | How it's run |
|---|---|
| `squint` | Squint's Code Mode, release build (`bench/run.py`) |
| `plain` | Apple Vision with default settings (`squint --plain`) |
| `livetext` | Apple's Live Text engine, VisionKit's `ImageAnalyzer` ([`LiveText.swift`](LiveText.swift)) |
| `trex` | TRex's own `VisionOCREngine` with TRex's default settings ([`TRexRunner`](TRexRunner)) |
| `claude` | An AI chat assistant given the screenshot and the prompt below, with no access to the answers |

TextSniper isn't included: it's paid, closed-source and has no command-line interface.

## The test set

[`make_dataset.py`](make_dataset.py) picks **real functions** at random (fixed seed): 20 from Python's standard library and 20 from npm's JavaScript source, 6–22 lines each, and only ones that parse. Each gets random rendering settings:

- 6 editor themes (Dark+, Light+, GitHub Light, Monokai, Solarized Dark, One Dark)
- 6 monospaced fonts at 12–20 pt
- line numbers on about 40% of images
- 3 conditions: a Retina **screenshot**, or a paused **1080p** or **720p video** (downscaled, JPEG-compressed, upscaled back)

`--novel` writes a second set with every identifier consistently renamed (`groupBy` → `amberKiln`), so no model can recall the code from training. `--dev` writes the development set used for tuning, and `--holdout` a fresh test set; neither shares a snippet with the test set.

The images are rendered, not captured from real apps. They're realistic, but not a substitute for real screenshots; see [Threats to validity](../docs/04-evaluation.md#threats-to-validity).

## Run it

From the repository root:

```sh
python3 bench/make_dataset.py                 # bench/data/truth/*.txt + manifest.json
python3 bench/make_dataset.py --novel         # bench/data-novel/
swift bench/Render.swift bench/data           # bench/data/images/*.png
swift bench/Render.swift bench/data-novel
swift build -c release
python3 bench/run.py bench/data               # squint, plain, livetext (+ trex, below)
python3 bench/run.py bench/data-novel
python3 bench/score.py bench/data             # tables + results-data.csv
python3 bench/score.py bench/data-novel
```

**Reproducing a set:** the snippets come from the installed Python and npm, so the same seed draws different code on other versions. Each set is pinned in [`sets/`](sets/): every snippet's source file, line range and SHA-256, the render settings, and the Python, npm and node versions. There's no code in the pins, only where to find it. Rebuild a set with `--from`. It stops and names the versions it needs if any snippet doesn't match, and the renamed set is rebuilt from `data`'s pin:

```sh
python3 bench/make_dataset.py --from bench/sets/data-holdout.json   # bench/data-holdout/truth + manifest.json
swift bench/Render.swift bench/data-holdout
python3 bench/make_dataset.py --pin bench/data-holdout               # pin a newly built set
```

The pinned sets (Python 3.15.3, npm 11.20.0, December 2026) are the ones behind the oracle and the local AI model results in [Evaluation](../docs/04-evaluation.md). The sets behind the earlier tables weren't pinned.

**TRex (optional):** clone [TRex](https://github.com/amebalabs/TRex) next to this repository, then build `bench/TRexRunner` with `swift build -c release` and run `bench/run.py` with `TREX_RUNNER=bench/TRexRunner/.build/release/TRexRunner`.

**AI chat:** give each image to the assistant with the prompt below and save the reply as `outputs/<id>.claude.txt`. The published run used Claude agents that could open only the images and their own output files; their file access was checked afterwards.

> Transcribe the code in this image exactly. Do not fix bugs, complete cut-off code, rename anything or reformat. Preserve indentation with spaces exactly as displayed, and preserve blank lines. Do not include the editor's line numbers. Output only the code, with no Markdown fences or explanation.

`SQUINT_BINARY` measures a specific build instead of `.build/release/Squint`.

**A local vision-language model** served by Ollama, with the AI chat prompt. `VLM_PAUSE` waits after each image so a fanless Mac can cool down:

```sh
VLM_PAUSE=15 python3 bench/vlm.py bench/data qwen3-vl:4b-instruct qwen3vl-4b
python3 bench/hybrid.py bench/data   # the model's text with Squint's indentation: outputs/<id>.hybrid.txt
python3 bench/score.py bench/data
```

**Vision's alternative readings** (the most choosing among them could gain; development set only, after `run.py`):

```sh
swift bench/Candidates.swift bench/data-dev/images /tmp/candidates.json
python3 bench/oracle.py bench/data-dev /tmp/candidates.json
```

## Real screenshots

[`capture_real.py`](capture_real.py) opens each snippet of a rendered set in a real editor, VS Code, captures that window alone and crops it to the code. Each set gets its own editor setups (theme, font, size, line numbers). VS Code runs as a separate instance with throwaway settings, so your own setup isn't touched. Capturing needs Screen Recording permission for the terminal running it. Capture the held-out set last:

```sh
python3 bench/capture_real.py bench/data-dev bench/data-real-dev dark-modern light-modern
python3 bench/capture_real.py bench/data bench/data-real solarized-dark quiet-light
python3 bench/capture_real.py bench/data-holdout bench/data-real-holdout monokai light-plus
python3 bench/run.py bench/data-real && python3 bench/score.py bench/data-real
```

Results are in [Evaluation](../docs/04-evaluation.md#real-screenshots).

## More languages

`--langs` builds a set of C, C++, Java and shell functions, 20 per language: C from Homebrew-installed `.c` files, C++ from the headers of Homebrew's C++ libraries, Java from the JDK's `src.zip`, shell from the scripts in macOS and Homebrew. Its development, test and held-out sets take different source files (by a hash of the file name), so build them in that order and keep the held-out set for last:

```sh
python3 bench/make_dataset.py --langs --dev        # bench/data-langs-dev/
python3 bench/make_dataset.py --langs              # bench/data-langs/
python3 bench/make_dataset.py --langs --holdout    # bench/data-langs-holdout/
swift bench/Render.swift bench/data-langs          # then run.py and score.py as above
```

A fourth set, `data-langs-fresh`, checks the lone-brace fix on images nobody had seen: a new seed, the test and held-out shares of the source files, and no snippet from the other three sets. Rebuild it from its pin with `python3 bench/make_dataset.py --from bench/sets/data-langs-fresh.json`.

`score.py` parses C and C++ with `clang -fsyntax-only`, Java with `javac`, shell with `bash -n` and Swift with `swiftc -parse`. If a checker isn't installed, `make_dataset.py` skips that language and `score.py` leaves its parse column blank, and both say so. The pins in [`sets/`](sets/) record the Homebrew, macOS and JDK versions. Swift and SQL have no set yet: there was no usable source on the Mac. Results are in [Evaluation](../docs/04-evaluation.md#c-c-java-and-shell).

## Hindi and English

[`hindi/sentences.tsv`](hindi/sentences.tsv) has 18 everyday sentences, six each in Devanagari, Devanagari mixed with English words, and Hinglish (Hindi in Latin letters). [`hindi/Render.swift`](hindi/Render.swift) draws them at 18 pt on a Retina display and at 14 pt:

```sh
swiftc -O bench/hindi/Render.swift -o /tmp/render-hindi && /tmp/render-hindi bench/hindi/sentences.tsv bench/data-hindi
squint eval bench/data-hindi                   # Plain Mode, detected language
squint eval bench/data-hindi --also hi-IN      # detected, plus Hindi when detection is unsure
squint eval bench/data-hindi --language hi-IN  # Hindi only
```

Results are in [Evaluation](../docs/04-evaluation.md#hindi-and-english).

## Rules

- **Never tune on the test sets.** Develop against `data-dev`, run `data` and `data-novel` to report, and keep `data-holdout` for final numbers.
- Publish per-image results (`results-*.csv`) alongside the summary. They contain scores and settings only, no code.
