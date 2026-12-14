# JermBubble Visualizer

**Built by JermBubble, with AI assistance.** A native Mac audio visualizer with nine selectable scenes, local drag and drop, and song-driven animation.

## Download

**[Download the Mac app — v1.4](https://github.com/JermBubble/jermbubble-visualizer/releases/download/v1.4/JermBubble-Visualizer-Mac-v1.4.zip)** · [Source archive](https://github.com/JermBubble/jermbubble-visualizer/releases/download/v1.4/jermbubble-visualizer-v1.4-source.zip) · [All releases](https://github.com/JermBubble/jermbubble-visualizer/releases)

## Try it

Open **JermBubble Visualizer.app**, choose **Try demo** or drag one audio file into the canvas, and press **Play**. The demo starts paused. Choose a style at any time without restarting the song.

- **Space:** play or pause. **Left / right arrows:** previous or next style.
- **Pause** freezes the visual at the current audio position; **Stop** returns to the beginning.
- Seek to any part of the song, enable **Repeat**, and adjust **Volume**, visual **Intensity**, or **Motion**.
- **Full screen** uses the Mac window's full-screen mode. **Save frame** exports a 1920 × 1080 PNG of the current visual.

The app runs on macOS 12 or later with Metal graphics. The packaged executable contains both Apple silicon and Intel code. It is locally signed, rather than Developer ID signed and notarized; another Mac may require an explicit first-open action in macOS security settings.

## Nine styles

| Style | What responds to the audio |
| --- | --- |
| Signal | 64 logarithmic frequency bars, peak dots, reflection, and high-frequency particles |
| Ocean | Irregular rolling swells, distance-filtered wind ripples, restrained crest foam, deep-water shading and natural sky reflections; frequencies and low hits shape additional waves |
| Retro | HD anti-aliased spectrum blocks, a glowing striped sun, luminous mountains and a flowing perspective grid |
| 90s PC | Separate room, torso and head layers; continuous gentle head sway, moving speaker cones, CRT glow, waveform, spectrum and continuously scrolling Matrix-style glyphs |
| Solar | Detailed plasma material mapped onto a spherical surface, with separate frequency-driven curling corona filaments and traveling sparks |
| Araw | Single gold palette; core fills with light as musical energy grows, with frequency-driven rays, bloom, and a spring-like whole-sun pulse on low drum hits |
| Prism | Broad sculpted translucent glass ribbons, an iridescent surface material, floating beads and a reflective floor, plus three fine frequency-reactive strands and four additional kick-driven threads |
| Parol | Seven isolated Filipino star lanterns with very slight pendulum sway; independent emission from frequency ranges and measured left/right energy, with reduced exposure, softer highlight compression and a lower peak cap |
| Magnetic Ink | A polished liquid-metal pool, rounded flowing ribbons, tapered spires and stretching droplets; broad area-light reflections, contact shading, cross-ripples and six vertical instrument-range electric strands |

Version 1.4 removes Snow for later revision and keeps Garden removed. Araw retains its version 1.3 behavior. Signal, Retro, 90s PC and Solar retain their version 1.2 rendering and audio controls. The live scenes use code-drawn geometry, lighting and particles. Solar and Prism use newly generated surface materials derived from the supplied visual references; their geometry and motion are calculated at runtime. The materials are not prerecorded scene frames. Ocean and Magnetic Ink use procedural 3D surfaces. PC and Parol use independent alpha layers so the objects can transform individually.

The head now follows a continuous low-amplitude sway, with no beat impulse in its transform. Parol rotates only a fraction of a degree around its hanging anchors. Geometry uses a second slower envelope, while lights can react more quickly, preserving impact without sudden shape changes.

Retro and the lighter scenes render at up to 1920 × 1080. To keep the more expensive surfaces responsive, Ocean uses a playback limit of 1440 × 810; Prism and Magnetic Ink use 1600 × 900. The displayed image keeps the window's aspect ratio. Frame export is always 1920 × 1080. Actual presentation speed depends on the Mac and scene.

Water and liquid-metal geometry are creative real-time graphics, rather than scientific fluid simulations. Stereo response uses the mixed file's measured left/right energy in seven ranges; it does not identify separate stems. Mono input gives balanced stereo measurements.

Art provenance and exact built-in image-generation prompts are included in `assets/animation-layers-prompts.json`, `assets/material-and-sway-prompts-v12.json`, and `assets/prism-material-prompt-v12.json`. Earlier concept-art provenance remains in `assets/prompts.json`.

## Audio and movement

The app decodes the actual file, converts it to a private 48 kHz stereo playback cache, and analyzes both channels independently with a 4096-sample Hann-window FFT every 1024 frames. It extracts 64 log-spaced bands, energy, spectral flux/transients, spectral centroid, and stereo width. Per-file reference levels keep quiet tracks visible. Shared reference levels preserve left/right balance, and attack/release smoothing avoids rapid jumps. Particle motion and code-column scrolling use integrated positions; changes in frequency or energy change velocity without teleporting the elements. Beat pulses come from detected transients with a refractory interval, rather than an assumed fixed tempo. Anti-phase stereo is analyzed without summing away its signal.

A separate low-frequency onset detector adds impact to Ocean, Araw and Prism. It uses changes in energy below 250 Hz, a short retrigger guard and a damped spring response. It responds to low-end attacks in the mixed file; it does not separate or identify an isolated kick stem. Sustained bass and high-frequency hats are checked against false repeated triggers. Magnetic Ink uses a slower integrated flow clock, while its electric strands follow faster frequency changes.

Animation follows the audio playback clock, including pause, seek, and repeat. Motion speed depends on energy and transients; different frequency content changes shapes, colors, light or particle behavior within each style. Steady tones still create motion; silence does not invent a beat. Visual normalization never boosts the file's playback gain.

Supported local **mono or stereo** audio includes WAV, MP3, M4A, AIFF, FLAC, AAC and CAF when the codec is supported by macOS. MP3 uses the bundled minimp3 decoder. DRM-protected files, streaming links and multichannel mixes are unsupported. Source rates from 8–384 kHz and songs up to two hours are accepted. Preparation time depends on file length and the Mac; allow about 23 MB of free temporary disk space per minute of audio, plus analysis memory. Cancel preparation at any time.

Playback starts at 50% app volume. One fixed headroom gain per file keeps sample peaks under 0.89 at maximum app volume; start/end ramps reduce clicks. This is a creative visualizer, not a mastering meter, loudness normalizer or true-peak limiter. Use Audio Export Checker for measurements.

## Privacy

There are no uploads, accounts, analytics, network calls, microphone access, or browser dependencies. Original audio files are read only. Decoded audio is held in a private temporary session folder with owner-only permissions and deleted on normal exit; macOS may retain temporary files after a crash. Exported PNGs contain the visual scene, without the source filename or audio. They do not include a burned-in credit; the app's interface and About information carry the JermBubble branding.

## Build from source

Apple Command Line Tools are required to build, but end users do not need Terminal, Python, FFmpeg, or development tools to run the packaged app.

```sh
bash macos/build.sh
```

This builds a universal app using Apple frameworks and the included minimp3 source, and signs it locally. It downloads nothing. The Metal shader compiles on the user's GPU when the app opens.

## Developer checks

```sh
VISUALIZER_TEST_FFMPEG=/absolute/path/to/test-only/ffmpeg \
VISUALIZER_GUI_VALIDATION=/absolute/path/to/UI-Validation.json bash tests/run.sh
```

FFmpeg is used only to generate format fixtures for tests; it is not distributed or used by the app. The integration format test reports a skip if the FFmpeg variable is absent. M4A, AAC and FLAC require macOS codec services that may be unavailable in a restricted command-line environment; their integration check reads the report produced by the same native app running in the desktop session. That check reports a skip when no GUI report is supplied. For this release, all seven formats were checked in the desktop app; see the validation record.

For native desktop validation, a developer-only `Contents/Resources/UI-Validation.flag` JSON file can specify `inputA`, `inputB`, `formatDirectory`, and `outputDirectory`. Optional `baselineShader` compares the five protected scenes against a reference shader. Optional `additionalAudio` and `privateOutputDirectory` validate another local file and keep its previews outside the release. It prepares the demo without playing it, runs render checks and optional format decoding, and writes `UI-Validation.json`. Remove the flag before distribution and sign the bundle again.

The built app also supports `--analyze file`, `--render-audio file output.f32`, and `--validate-renders fileA fileB outputFolder` for validation without opening an output device. The render check measures temporal and frequency-driven differences for every scene, verifies exact pause/seek reproducibility, checks small frame-to-frame changes for Prism and Magnetic Ink, and confirms left/right light routing in Parol. It also checks that beat impulses do not change the head transform, verifies frequency-driven light changes with geometry held fixed, checks isolated kick-driven Prism threads and instrument-range electric threads, and exports actual full-HD GPU-rendered previews. Version 1.4 includes low-hit geometry checks, exact protected-scene comparisons, a modest Parol brightness check and a source-level guard for the locked scenes. Original analysis output is compared against version 1.2 on three synthetic fixtures. These developer commands are optional; normal use is entirely graphical.

See `BUILD-VALIDATION.md` for the checks performed on this release and `THIRD-PARTY-NOTICES.md` for decoder attribution.
