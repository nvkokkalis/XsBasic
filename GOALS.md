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

The solution builds without warnings or errors in Debug and Release, and all 176 tests pass (172 Core and 4 desktop presentation tests). The native terminal and headless core support the fixed MDA, CGA, EGA color and EGA monochrome profiles, SCREEN 0/1/2/7–10, immutable text and indexed graphics frames, keyboard and screen-line editing, function-key macros, formatted output and the virtual printer. Phase 2 implemented palettes, graphical text, independent screen pages, coordinate mapping, PSET/PRESET/POINT, LINE, VIEW/WINDOW/PMAP, CIRCLE, PAINT and DRAW. Native process and CLI smoke tests verified actual ASCII programs, graphics pixels, color changes, resizing, page switching, input, break and SYSTEM across the four profiles.

Initial handlers cover 63 of 118 in-scope statement reference entries and 46 of 66 function entries, with 172 standard reserved-word tokens. There are 55 missing statement entries and 20 missing function entries. Remaining syntax, historical quirks and authentic differential checks are tracked in the [coverage inventory](docs/roadmap.md).

### Immediate objective

Phase 2 graphic primitives and the shared native terminal are implemented and verified against reference-based tests and runtime smoke programs. Begin Phase 3 with the GW-BASIC token catalog, binary numeric encodings, tokenized/protected BAS codecs and program-file/editing commands. Continue with the remaining advanced graphics and guest-memory features in Phase 4, language semantics, data files/DOS and peripherals. Follow [PLANS.md](PLANS.md).

### Compatibility boundaries

- Arbitrary 8086 execution, external DOS binaries and exact physical hardware emulation remain deferred. Parse affected commands and document their behavior.
- PCjr, Tandy and other OEM variants are tracked separately.
- Standard IBM-compatible GW-BASIC 3.23 is the baseline. Default to an EGA color profile with 256 KiB video memory.

### Completion criteria

Every in-scope syntax form has reference evidence and passing tests. Programs execute through the CLI and desktop using the same core, with compatible text and pixel screens, input, errors, numeric values, program/data bytes, events and device state. All three program formats work with original protection semantics. No known unresolved in-scope discrepancies remain. Build and test actual X# projects, maintain clean modular architecture and commit each verified implementation step.
