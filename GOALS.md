# XsBasic goals

## Milestone 1 — Complete standard GW-BASIC 3.23 compatibility

Deliver an X# 3.1 Core, .NET 10 interpreter for ASCII, tokenized and protected BASIC programs. Support interactive text and graphics in a native Windows desktop terminal and retain the CLI for scripts, console use and headless execution.

### Required capabilities

- All standard statements, functions, operators, syntax, variables, arrays, user functions, control flow, editing and error handling.
- Accurate signed integers, MBF arithmetic and formatting, CP437 strings and random sequences.
- Text terminal with pages, cursor, attributes, scrolling, keyboard, function keys and screen editing.
- Standard MDA/CGA/EGA profiles, SCREEN 0, 1, 2, 7, 8, 9 and 10, all applicable graphics operations, palettes, sprites and guest display memory.
- ASCII, tokenized and protected BAS load/save/run, canonical listing, merging, chaining and historical protection restrictions.
- Sequential/random files, DOS services, sound, clocks, events, devices and modeled guest memory and ports.

### Current baseline

The last Debug build passes without warnings/errors, with 158 tests (156 Core and 2 desktop presentation tests). The preceding EGA terminal increment also passed Release verification. The native Windows Forms terminal, immutable text and indexed-pixel snapshots, video rasterizer, live publication, keyboard `INPUT$` and `INKEY$`, logical screen-line editing, `EDIT`, function-key macros, default EGA text-screen commands, `PRINT USING` and virtual printer output are implemented and tested. Native smoke tests verified ASCII programs, page/width changes, resizing, raw and edited input, function keys, program editing, formatted printer bytes, pause, break, SYSTEM and shutdown. The audit found 172 standard reserved-word tokens. After the basic drawing increment, initial handlers cover 60 of 118 in-scope statement reference entries and 46 of 66 function entries. 58 statement entries and 20 function entries are missing. Initial handlers also need syntax and behavior verification. See the [coverage inventory](docs/roadmap.md).

### Immediate objective

Standard adapter profiles, indexed video pages, palettes, graphical text and BASIC screen operations are implemented. Basic pixel/line drawing and coordinate mapping are tested. Complete CIRCLE, PAINT, DRAW and integrated graphics verification. Continue with program formats/editor, guest storage and advanced graphics, remaining language semantics, data files/DOS and peripherals. Follow [PLANS.md](PLANS.md).

### Compatibility boundaries

- Arbitrary 8086 execution, external DOS binaries and exact physical hardware emulation remain deferred. Parse affected commands and document their behavior.
- PCjr, Tandy and other OEM variants are tracked separately.
- Standard IBM-compatible GW-BASIC 3.23 is the baseline. Default to an EGA color profile with 256 KiB video memory.

### Completion criteria

Every in-scope syntax form has reference evidence and passing tests. Programs execute through the CLI and desktop using the same core, with compatible text and pixel screens, input, errors, numeric values, program/data bytes, events and device state. All three program formats work with original protection semantics. No known unresolved in-scope discrepancies remain. Build and test actual X# projects, maintain clean modular architecture and commit each verified implementation step.
