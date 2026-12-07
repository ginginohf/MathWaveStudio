# Changelog

## 0.1.5 · 2026-12-07

Changes since the public v0.1.0 release.

- **Paged score.** Set a page duration to display a fixed graph and the piecewise formulas for that interval. Active notes are highlighted together during chords. Preview and export share the same page layout.
- **Track colors and captions.** New and imported tracks receive distinct colors. The live caption view shows the formulas of the voices currently sounding.
- **MIDI import.** Repeated attacks under sustain reuse voices. Out-of-range notes can shift by whole octaves. Extended drum keys outside the General MIDI percussion map are optional.
- **MIDI dynamics.** Note velocity, channel volume (CC7) and expression (CC11) control loudness, including changes within held notes. Each key strike restarts its envelope.
- **Instruments.** Assign one instrument to all tracks during import or in an open project.
- **Video export.** A native progress window shows the current stage, frame count, percentage and estimated time remaining, with cancellation during synthesis and encoding.

## 0.1.0
First local build of the Russian-language score editor with expression compilation, polyphonic synthesis, MIDI note import, procedural composition, graphical preview, CLI, project recovery and audiovisual export.
