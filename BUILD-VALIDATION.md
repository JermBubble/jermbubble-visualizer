# Release 1.4 validation

Verified on an Apple silicon Mac running macOS 26.4 on December 14, 2026.

- Universal **arm64 and x86_64** executable, targeting macOS 12. Intel hardware and older macOS versions have not been exercised.
- **68 audio/core assertions passed.** The entire audio-analysis source remains byte-identical to version 1.3. Kick timing, low-end response, sustained-bass/hi-hat rejection, silence, interpolation and playback checks remain intact.
- **5 integration tests passed with no skips**, including seven local audio formats, original-file integrity, playback samples, invalid input and exact version 1.2 analysis output on three synthetic fixtures. Desktop codec results supply checks unavailable in restricted shell processes.
- **17 shader functions match their references exactly**, protecting Signal, Retro, 90s PC, Solar, Araw and shared helpers. The dispatch guard allows only the requested Snow removal. The catalog and bundle checks confirm nine selectable scenes.
- **Five protected scenes matched version 1.3 pixel for pixel** at two song positions using 640 × 360 GPU renders: Signal, Retro, 90s PC, Solar and Araw.
- **9 of 9 GPU scenes passed** nonblank output, temporal movement, contrasting bass/treble results at matched time and energy, and fixed-position reproducibility.
- **Prism's kick-only response passed:** changing only hit controls at the same time produced a mean channel difference of 2.315 on a 0–255 scale.
- **Magnetic's instrument-only response passed:** changing bands in the instrument range while holding geometry and time fixed produced a mean difference of 0.178. The six strands measure mixed frequency content, without separating stems.
- **Parol measured 89.83% of version 1.3 brightness** on the reference fixture, with a lower peak cap. Left/right frequency routing and slight sway remain intact.
- **Prism and Magnetic continuity checks passed** at a 1/60-second interval. Head beat-impulse isolation and frequency-driven sun lighting also passed.
- The additional **4:08 locally supplied MP3** decoded and passed temporal/reproducibility checks for all four updated scenes. Full-HD frames were inspected, including a loud passage used to refine Ocean's first-surface intersection and Magnetic's framing. The original song's SHA-256 is unchanged; its audio, path, private report and previews are excluded from the release.
- The final app contains no Snow artwork or developer validation flag. It passes strict local signature verification and does not automatically play audio. It is ad-hoc signed and not Apple notarized.

Machine-readable results and offscreen GPU timings are in `tests/validation/macos-arm64.json`. Timings include readback and do not guarantee presentation frame rate or subjective smoothness on every Mac. Playback limits remain Ocean 1440 × 810, Prism/Magnetic Ink 1600 × 900, and other scenes up to 1920 × 1080. Frame exports remain 1920 × 1080.

Water and liquid metal use creative runtime geometry and lighting, rather than prerecorded footage or scientific fluid simulations. Instrument and low-hit responses come from the mixed audio, with no isolated-stem identification. Archived Snow code/art remains in earlier references and source assets for later revision; it is absent from the app's runtime shader, resources and navigation.
