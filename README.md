# 打字机 · Typewriter

An iPhone writing app that behaves like a manual typewriter. Every key strikes with a thunk, the
margin bell rings a few spaces before the end of the line, the carriage races home on return and
the paper rolls up around the platen. Finished pages print to a PDF that looks typed.

## How it works

- **Paper and carriage** (`UI/TypewriterViewController.swift`): the type guide stays put; the paper,
  platen and scale ride on the carriage, jumping left one space per key and sliding home on return.
  A full page ejects and a fresh sheet winds in.
- **Layout** (`Model/TypeLayout.swift`): replays the keystrokes onto a grid of cells (pica 10/inch or
  elite 12/inch, A4 or Letter, single/1½/double spacing). Words carry to the next line at the margin;
  Chinese takes two cells per character; punctuation may hang in the margin.
- **Ink** (`Render/InkRenderer.swift`, `Render/PaperTexture.swift`): Courier for Latin type, Songti for
  Chinese (an on-demand system font), every typebar on the machine slightly out of true, uneven
  impressions, ink missing in the paper's tooth. The screen and the PDF use the same renderer.
- **PDF** (`Render/PDFExporter.swift`): each page is the inked sheet as an image, with the words laid
  invisibly on top so the PDF is searchable and copyable.
- **Sound** (`Audio/Synth.swift`): every sound is synthesized at launch, no recordings: key strike,
  space bar, backspace, shift, the bell, carriage return (one rack tick per column travelled),
  paper feed and eject.
- **Keys**: round vintage keys (fire on touch-down), or the phone's own keyboard for Chinese and other
  languages (the 中 / globe key switches). Backspace is correction tape by default, or strict
  strike-over in Settings.

## Tools

| Command | What it does |
| --- | --- |
| `Tools/run.sh [args]` | Build, install and launch on the test simulator, always with `-sound NO` |
| `Tools/render-sample.sh` | Render the demo letters on the Mac (page PNGs, close-ups, PDFs) into `Tools/out` |
| `Tools/check-sounds.sh` | Synthesize every sound on the Mac, write WAVs to `Tools/out/sounds`, print levels |
| `Tools/make-icon.sh` | Redraw the app icon with the app's own ink renderer |

## Launch arguments (testing)

- `-sound NO` silence (always used by `run.sh`)
- `-reset YES` wipe manuscripts and settings · `-demo YES` load the sample letter
- `-type "Hello|world"` type a script through the keys (`|` return, `<` backspace, `~` pause), `-typeRate 9`
- `-prefill "..."` type a script instantly first (same symbols)
- `-panel drawer|settings|print` open a panel at launch
- `-keyboard vintage|system`, `-machine seafoam|black|cherry|ivory|navy`, `-paper white|cream|aged`,
  `-backspace erase|overstrike`, `-zoom 1.3`, `-lang zh|en`

## Made with

Built with [Claude Code](https://claude.com/claude-code), an AI coding tool, from my ideas and direction.

## License

The code is under the [GNU GPL v3](LICENSE). The app's name and icon aren't part of that license, so please use your own if you publish a version.
