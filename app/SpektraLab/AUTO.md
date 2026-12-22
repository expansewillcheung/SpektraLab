# AUTO.md — Auto: an exposure, a white balance, a film and a crop, suggested

Will, 2026-12-22: 自动滤镜, 曝光调整, 白平衡优化, 自动构图优化, on Core ML and Apple's own frameworks. At the head of
冲洗 › 胶片与相纸 (`AutoSection`), above the controls it sets.

**It suggests.** Nothing runs until *Suggest* is pressed and nothing changes until a suggestion is ticked. A tick moves
one of the page's own controls, so it is adjusted there (Film Exposure's slider, the Temperature and Tint rulers, the film
cards, Crop), taken back by a second press, and undone by ⌘Z as any step. *Apply All* is one step. The original is only read.

| file | what |
|---|---|
| `Sources/Mac/Auto/AutoRules.swift` | the arithmetic: a measured photograph in, suggestions out. Foundation alone: `tools/auto_selftest.swift` runs on Linux too |
| `Sources/Mac/Auto/AutoAnalyzer.swift` | the measuring: Core ML, Vision, Core Image; a RAW's kelvin and tint solved on its own decode |
| `Sources/Mac/Auto/AutoSuggestion.swift` | a suggestion as a change of `FrameEdit`: applied, seen to be, taken back, and where it stands down |
| `Sources/Mac/Auto/AutoDesk.swift`, `AutoSection.swift` | the page's state and its section |
| `Resources/AutoTone.mlpackage` | the model; made by `tools/autotone_fetch.py` and `tools/autotone_train.py` |

## What decides

- **Always the camera's own rendition**: As Shot, Film Exposure 0, no film, no crop. The answer belongs to the photograph,
  so applying one suggestion does not move the next, and asking again gives the same.
- **Exposure and white balance: `AutoTone`**, a small network of this repository's own (0.1 M weights). It was trained
  without labels: CC0 photographs were spoiled (exposure, cast, contrast) and it learnt to say how. It gives each
  correction *and how sure it is*; an unsure one is damped to nothing (`AutoRules.trust`). Then:
  - a face outside a wide band is brought to the band's edge. The band is some three stops **on purpose**: a rule that
    put every face at one level would lighten dark skin and darken light skin;
  - no lift past what the film holds over mid grey, 4.5 stops on a negative and 2.6 on a slide.
- **Film**: Vision's words for the scene, the faces, the camera's kelvin, the range and chroma of the light and the ISO,
  against a table of fifteen stocks (`AutoFilm.shelf`). Two in colour, then one black-and-white, with a reason each: colour is
  taken out only by choice.
- **Crop**: the horizon (`VNDetectHorizonRequest`) gives the straighten, where the picture's own edges agree
  (`AutoEdges`: Vision also names a horizon in a wood or a church); saliency and faces score over a thousand
  rectangles; Vision's aesthetics score (macOS 15) orders the best six. A face is never cut, no side goes under 60 %, and a
  picture that is well framed is told so.

### How good the model is

1,500 photographs held out of the training, spoiled at random (`tools/autotone_train.py` prints this; 15,760 trained on):

| mean error left | as spoiled | classical | AutoTone |
|---|---|---|---|
| colour cast | 11.5° | grey world 10.3°, shades of grey 7.2° | 4.1° (its surer half 2.9°) |
| exposure | 0.95 EV | log-mean meter on 18 % 0.56 EV | 0.27 EV |

It is measured on spoiled copies of the same kind of photograph it learnt from, not against a retoucher's own choices. Left alone,
a finished picture was asked for −0.29 EV on average; that is taken off (`AutoCorrection.restingEV`). With the thresholds
as they are, a quarter of finished photographs still get an exposure suggestion and a third a white balance one.

## Where it stands down

Film Emulation off: no exposure, no film. A black-and-white film: no white balance. A film edge, a quarter turn, a
keystone: no crop. A half-frame pair or a double exposure: no section.

## Known limits

- The film table and the crop's weights are **judgements**, not calibrated on photographs people chose from.
- White balance on a JPEG or HEIC is Edit's Temperature and Tint, after the film, and is near rather than exact. On a RAW it
  is solved on the decode, to 0.05 stops.
- "Well exposed" is what published photographs look like. A night or a high key that is meant is sometimes "corrected":
  it is a suggestion.
- One photograph at a time. Applying it over a selection is not there yet.
