# Credits and third-party notices

JermBubble Visualizer — Built by JermBubble.
Copyright © 2026 JermBubble. Project source and scene art are provided for review; no general reuse license is granted for JermBubble branding or the avatar.

## minimp3

The MP3 decoder includes minimp3 by lieff and contributors, provided under CC0. The full upstream license and provenance are included in `vendor/minimp3/`. The unmodified license is also bundled in the Mac app as `minimp3-LICENSE.txt`. No FFmpeg binary or libraries are bundled.

## Scene art

The PC room, isolated head and torso, Parol art, and Snow landscape were generated specifically for this project using OpenAI's built-in image generation tool. The PC character is based on the user-supplied GitHub avatar. The new animation-layer prompts are recorded in `assets/animation-layers-prompts.json`; earlier concept-art provenance remains in `assets/prompts.json`. `assets/pc.png` is retained only as the reference used to create those layers and is not bundled in the app. Version 1.2 additionally includes a plasma surface material, an iridescent glass material and an isolated Parol layer created with the built-in image generation tool from the user-supplied references. Exact prompts are in `assets/material-and-sway-prompts-v12.json` and `assets/prism-material-prompt-v12.json`. Ocean, Magnetic Ink and the new snow-mound surfaces use procedural geometry. Garden was removed. The original short demonstration audio comes from the JermBubble audio-tool demo.

## Apple frameworks

The app uses the macOS AppKit, AudioToolbox, Accelerate, Metal, MetalKit and CoreText frameworks supplied with macOS. Menlo glyphs are drawn from the system font at runtime; no font file is distributed.
