# Runtime art in version 1.2

The app bundles `pc-room-v2.png`, `pc-head-v2.png`, `pc-body-v2.png`, `parol-sprites-v3.png`, `snow.png`, `solar-plasma-v3.png` and `prism-glass-v3.png`.

The head/torso and Parol layers have alpha channels. Each object moves independently. Solar's plasma and Prism's iridescence are surface materials applied to runtime geometry, not screenshots of complete scenes. Ocean, Magnetic Ink and the snow-mound geometry are procedural.

Exact built-in image-generation prompts and provenance are in `animation-layers-prompts.json`, `material-and-sway-prompts-v12.json`, and `prism-material-prompt-v12.json`. Earlier references `pc.png` and `parol.png` are retained only for provenance and are not runtime resources. Earlier art provenance is in `prompts.json`. Versioned source archives preserve the earlier implementations.
