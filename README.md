# SpektraLab

**English** · [简体中文](README.zh-CN.md) · [spektralab.app](https://spektralab.app)

> **This is an unofficial fork** of [JamesQiu2005/SpektraLab](https://github.com/JamesQiu2005/SpektraLab), not affiliated
> with it or endorsed by it. Its own builds are called **Silverbath** and carry their own icon ([Trademark](#trademark)).
>
> **What the fork adds**
> - **A native macOS app**: SwiftUI and AppKit in place of Mac Catalyst ([rules](app/SpektraLab/NATIVE-MACOS.md)), from
>   0.1.0 beta 2; it passes every self-test on an M4 Mac, and has not been used at length.
> - **Liquid Glass** on the controls that float, on macOS 26 and later. The panels around the picture stay opaque and
>   neutral, so that colour is judged against grey.
> - **Apple's RAW 9 decoder** on macOS 27, on a Mac with a Neural Engine, for the cameras it supports. Others are decoded as before.
> - **Culling**: focus, closed eyes, gaze and exposure are looked at on this Mac, similar frames are grouped and the best is
>   suggested. It never deletes a picture.
> - **Culling by hand**: `Z`, Space or a click for 100 %, `C` for two side by side, `⇧P` keeps one of a burst, stars and colour labels, undo.
> - **Previous settings and quick export**: `⌥⌘P` gives the selected photographs the last one's settings; `⌥⇧⌘D` exports with the last recipe.
> - **Auto**: an exposure, a white balance, a film and a crop suggested on this Mac; nothing changes until you tick it ([how](app/SpektraLab/AUTO.md)).
> - **People**: faces grouped on this Mac, to name, merge, hide and filter by.
> - **Performance**: Apple's vImage and more cores in the repair finder, watermarks and tiles; a shorter GPU blur.
>
> **Download.** DMGs are on the [Releases](https://github.com/expansewillcheung/SpektraLab/releases) page: test versions so far,
> each with its known limits in its notes. They are not signed with an Apple developer certificate: after the first double-click, go to **System
> Settings › Privacy & Security** and click **Open Anyway**.

A film-emulation darkroom for the Mac. Open a RAW, pick a film and a paper, and get a physically
modelled print: light traced through the film's dye layers and the paper's, with grain, halation,
DIR couplers and the enlarger's filter pack, at full resolution in about a second.

**The SpektraLab engine is a C++/Metal implementation derived from
[spektrafilm](https://github.com/andreavolpato/spektrafilm) by Andrea Volpato (GPL-3.0-or-later).**
The film simulation, its 28 measured film and paper profiles and the print and scan model are
spektrafilm's; SpektraLab is the engine's implementation on Metal and the Mac app built around it.

![SpektraLab 2's Develop page: an elk on Kodak Portra 400, printed on Kodak Portra Endura](screenshots/Screenshot_v2.png)

## What it does

- **Spectral, not a LUT.** Light is traced through 81 wavelengths, the film's dye layers and the
  paper's, the way a darkroom does it. Colour negative, slide, cine negative and print film, colour
  and black-and-white papers.
- **Physical units.** Tell it the negative is 135 or 120 and grain, halation and coupler diffusion
  scale with the frame in micrometres.
- **Develop and Edit.** Develop is the darkroom: the film and the paper; the decode (film
  exposure, white balance, and a curve on the scene before it reaches the film); the format; and
  the effects (grain, halation, scatter, glare, couplers). Edit works on the finished print:
  brightness, contrast, tone, curves, HSL, channels, colour wheels, vibrance, saturation,
  temperature and vignette.
- **The film itself.** Film Edge prints the frame on its own strip (rebate, perforations, each
  stock's edge print and frame numbers) in 135, half frame, XPan, 645 to 6×9, 6×12 and 6×17. Date
  Back exposes a date onto the negative.
- **Half-frame pairs.** Two frames on one frame's worth of 135, each with its own exposure, white
  balance and print.
- **A library.** SpektraLab catalogs and sessions, with albums, variants, ratings and colour tags;
  an import page fed by Finder or by pictures dragged onto the window; settings copied from one
  picture and pasted onto many.
- **Capture One catalogs and sessions, read-only.** SpektraLab reads a Capture One catalog through a
  snapshot copy and a session as its folders, and never writes to either: no rating, no edit, no
  file goes back. Edits stay SpektraLab's. There is no Lightroom catalog support.
- **The Light Table.** Developed frames lie on a light pad at their true size, measured in
  millimetres, to be moved and turned.
- **Export.** JPEG, HEIF and PNG at 8 bits, TIFF at 16, in sRGB, Adobe RGB, Display P3 or ProPhoto
  RGB, with saved recipes. A batch develops each picture again from its original, one at a time.
- **English, 简体中文, 繁體中文 and 日本語.**

| RAW decode ⟷ film and paper | grain at 1:1 |
|---|---|
| ![Before and after](screenshots/natural_halation.png) | ![Grain at 1:1](screenshots/physically_accurate_grain.png) |

## Build

macOS 14 or later on Apple silicon (the app runs on macOS 14 or later from 2.4.2), and **Xcode 27 or later** with its Metal toolchain. Xcode 26.6
builds it too, without what only the macOS 27 SDK has (the system's face grouping). Since Xcode 26 the Metal compiler is a separate component:
`xcodebuild -downloadComponent MetalToolchain`. The app is a macOS SwiftUI app, with AppKit where SwiftUI has no word for a thing.

```bash
app/SpektraLab/tools/build_engine_mac.sh      # the SpektraLab engine, its kernels and resources
cd app/SpektraLab
python3 gen_project.py                        # writes SpektraLab.xcodeproj from the source tree
xcodebuild -project SpektraLab.xcodeproj -scheme SpektraLab -configuration Debug \
    -destination 'platform=macOS' \
    -derivedDataPath build/DerivedData build
open build/DerivedData/Build/Products/Debug/SpektraLab.app
```

- `build_engine_mac.sh` compiles `engine/` (C++20, `-O2`, the Metal kernels with safe math for
  macOS 14) into `build/engine-macosx/libspektralab_engine.a` and lays the baked constants, the
  profiles and `spektralab.metallib` into `build/engine-macosx/EngineResources/`, which the app
  copies into its bundle. Run it again after any change under `engine/`.
- `gen_project.py` generates the project from the files on disk: run it again after adding or
  removing a source file. Nothing else needs Python, and nothing needs Python at run time.
- If Xcode suddenly cannot find `metal`, clean the build folder (⇧⌘K): the Metal toolchain's path
  changed under a cached build.

The library helper `spklib-host` is in this repository as a prebuilt, checksummed binary
(`vendor/spklib/macos/`), and the build copies it into the app. To build it from source too, see
[`API-SPEC-library-helper.md`](API-SPEC-library-helper.md) §7.

## Test

A fresh clone has everything the tests need, wherever it is on your Mac:

```bash
cd app/SpektraLab
tools/setup_tests.sh                # once: looks for Xcode, the Metal toolchain and the RAW files, and says what is missing
tools/selftest.sh                   # the self-tests, compiled with swiftc; opens no window
./run.sh                            # build the app and open it, for the checks that run inside it
python3 tools/gate.py full          # everything: the self-tests, the engine, and the checks in the running app
```

`gate.py full` opens and closes the app many times and brings it to the front, so leave the Mac to it. While
working, `python3 tools/gate.py change --changed origin/main` runs only what your change reaches.

**Your own camera.** Drop its RAW files into [`curated_RAW_test/`](curated_RAW_test/README.md), as many as you like: the
decode checks go through every file there.

**What a run says it left out.** A few checks need what the repository cannot carry (a particular camera's file, Adobe's
lens profiles, spektrafilm's Python reference). They do not fail; the last lines list them as `not run here`, with what
each would need. The engine's colour is held by a generated chart (`engine/tests/chart_checks.py`) on any Mac; the parity
harnesses (`engine/tests/parity_*.py`), which compare it with spektrafilm itself, need a checkout of spektrafilm:
[`docs/agents/BUILD-AND-TEST.md`](docs/agents/BUILD-AND-TEST.md) says how.

**Without a Mac.** Every push to a `claude/` branch is built, self-tested and packed on GitHub's Macs
([`mac-app-intel.yml`](.github/workflows/mac-app-intel.yml)); `[checks]` in the commit message also runs the checks in the running app.
Pushing a tag such as `v0.1.0` builds the DMG and publishes it ([`release.yml`](.github/workflows/release.yml)).

## Layout

| | |
|---|---|
| `app/SpektraLab/` | the Mac app: SwiftUI, AppKit and Metal |
| `engine/` | the SpektraLab engine: C++20, its Metal kernels and its C ABI (`spk_*`) |
| `engine/resources/` | baked constants, spektrafilm's 28 film and paper profiles, print LUTs |
| `engine/resources_product/` | SpektraLab's own black-and-white films and paper, and CineStill 800T |
| `vendor/spklib/` | the library helper, prebuilt from spklib |
| `ARCHITECTURE.md` | how the engine fits together |
| `AGENTS.md` | conventions and the traps that cost real time |

## Windows and Linux

**Windows x64.** The [Windows v2 branch](https://github.com/JamesQiu2005/SpektraLab/tree/Windows_Linux_v2)
contains the Tauri app in `desktop/`. The [v2 alpha](https://github.com/JamesQiu2005/SpektraLab/releases/tag/spektralab-windows-v2.0.0-alpha.3)
and the earlier [1.x beta](https://github.com/JamesQiu2005/SpektraLab/releases/tag/spektralab-windows-v1.3.4-beta.3)
are separate prereleases. Both offer an installer and a portable ZIP.

**Linux.** See the [Tauri frontend](https://github.com/JamesQiu2005/SpektraLab/tree/Windows_Linux/desktop)
and [engine build guide](https://github.com/JamesQiu2005/SpektraLab/blob/Windows_Linux/engine/LINUX_WINDOWS.md)
on `Windows_Linux`. Its [desktop workflow](https://github.com/JamesQiu2005/SpektraLab/blob/Windows_Linux/.github/workflows/desktop.yml)
builds x64 .deb and AppImage packages as CI artifacts.

**On `main`**, the [Qt Quick editor](windows_UI/README.md) and [minimal Win32 viewer](engine/WINDOWS_DESKTOP.md)
remain available alongside the Mac app. The [Windows build guide](engine/WINDOWS.md) and
[feature coverage](engine/WINDOWS_FEATURE_COVERAGE.md) describe the C++/Vulkan backend, native
LibRaw decoding and RGB16 TIFF export on this branch.

## Support SpektraLab

SpektraLab for the Mac is free and open source, and it will stay that way. If it has earned a place
in your work and you'd like to support where it goes next, please consider SpektraLab for iPhone and
iPad on the App Store. Code **25OFF** takes 25% off.

## Credits and licence

**The SpektraLab engine is a C++/Metal implementation derived from spektrafilm by Andrea Volpato
(GPL-3.0-or-later).** The film process model, its 28 measured colour profiles and the print LUTs
are [spektrafilm](https://github.com/andreavolpato/spektrafilm)'s. The four black-and-white film
profiles and the Multigrade paper profile are SpektraLab's own, built from the manufacturers'
published data sheets (`engine/resources_product/NOTICE.md`). `license/NOTICE.md` says what was
derived and what was changed.

| | |
|---|---|
| the app and the engine | GPL-3.0-or-later (`license/LICENSE`) |
| spektrafilm's film and paper profiles, the print LUTs | CC BY-SA 4.0 (`license/SPEKTRAFILM_LICENSE.txt`) |
| metal-cpp | Apache-2.0 |
| spklib, the library helper | MIT, shipped as a prebuilt helper binary |
| LibRaw, the optional RAW decoder (from 2.4.2) | LGPL-2.1 (of LibRaw's LGPL-2.1 / CDDL-1.0), unmodified, in a separate helper binary (`vendor/libraw/`) |

<!-- The spklib link below resolves only once that repository is published. -->
Capture One catalogs are read by spklib (MIT, https://github.com/JamesQiu2005/SpektraLab_library);
the app ships its prebuilt helper.

The optional RAW decoder (**Settings › Develop › RAW decoder › LibRaw**, from 2.4.2) is
[LibRaw](https://github.com/LibRaw/LibRaw), used under the LGPL-2.1 option of its LGPL-2.1 / CDDL-1.0
dual licence. It is linked, unmodified, into SpektraLab's own helper `spkraw-host`, a separate
executable in `Contents/Helpers` that the app runs as a process of its own; LibRaw is never linked into
the app. The exact LibRaw source is upstream commit `42f89c16` (0.23.0-Snapshot202611;
`engine/third_party/libraw-pin/` has its tree id and checksums). The helper's own source is in
`engine/raw-helper/` (GPL-3.0-or-later), and `engine/raw-helper/build-mac.sh` fetches and verifies that
LibRaw and rebuilds the helper, so you can rebuild it against a LibRaw of your own and put it in place
of the shipped one. LibRaw's licence and copyright notices are in `vendor/libraw/`, in the app
(`Contents/Resources/Licenses/LibRaw`) and in the disk image's `Licenses` folder.

The Official AtomGit mirror is in this link: [SpektraLab](https://atomgit.com/DomesticDragon05/SpektraLab)

## Trademark

SpektraLab™ and the SpektraLab icon are managed by Guangzhou Songzi Intelligent
Technology Services Co., Ltd.; trademark registration is in progress.

Forks are welcome. You can study, modify, port and redistribute the code under
its licences, which cover the code and data but not the name or the icon. Keeping
both in a personal fork is fine. If you publish a build for other people, even a
free one, please give it its own name and icon. You are welcome to say it is
based on SpektraLab, as long as it is clear that your project is unofficial.

We reserve the right to act against builds that pass themselves off as official
or imply our endorsement.

Capture One is a trademark of Capture One A/S. SpektraLab and spklib are not affiliated with or
endorsed by it; they read a catalog and never write to it. SpektraLab is not affiliated with or
endorsed by the spektrafilm project. Film and paper names are their owners' trademarks; they say
which published data a profile was built from.
