# Changelog

## Unreleased

- Replaced the source editing control with an X# text buffer and custom Windows Forms renderer, including syntax highlighting, Unicode clipboard editing, grouped undo and redo, selection, search, replacement and line navigation.
- Preserved the editor's ASCII and tokenized file operations, localized source handling and Apply/Run workflow.
- Removed the third-party source editor package and native editor libraries from the application and its portable distributions.

## 1.0.0 — 2026-12-29

First public release of XsBasic, an X# 3.1 and .NET 10 interpreter targeting standard IBM-compatible GW-BASIC 3.23 behavior.

- Native Windows text and graphics terminal and a CLI using the same interpreter core.
- Standard BASIC statements, functions, editing, program control, errors, byte-backed strings and historical MBF arithmetic.
- ASCII, tokenized (`FF`) and protected (`FE`) program formats, with sequential and random data files and modeled DOS services.
- MDA, CGA and EGA profiles, graphics and sprites, physical display memory, guest `PEEK`/`POKE` and modeled I/O ports.
- 57 built-in single-byte code pages, including six Greek encodings, a code-page catalog, custom mappings and localized fonts.
- Native Scintilla-based source editor with complete-program editing, ASCII and tokenized file operations, Apply and Run.
- Managed 8086/8088 machine-code execution through `CALL`, `CALLS` and `USR`, with shared guest memory, ports and implemented BIOS/DOS interrupt services.
- Optimized processor execution, validated against the pinned hardware-generated test corpora, with 2.18× geometric-mean measured throughput across 13 workloads compared with the initial processor.
- PC speaker, communications, printer, joystick and light pen devices, with BASIC event trapping.
- Shared version metadata, a versioned startup banner, a `--version` option, an original graphics showcase and portable Windows x64 release packages.
- MIT license for the project's original code and documentation, with accompanying third-party notices.

Release verification passed all 973 tests and 2,725,032 full hardware-corpus cases in each of Debug and Release, 520 integrated interpreter process runs, and the portable-package smoke checks.

See the [compatibility roadmap](docs/roadmap.md) for verification details and the [authentic comparison backlog](docs/authentic-comparison.md) for remaining historical behavior checks.
