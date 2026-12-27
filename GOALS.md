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

### Current implementation

The solution builds without warnings or errors in Debug and Release, and all 746 tests pass (724 Core and 22 desktop presentation tests) in each configuration. The native terminal and headless core support the MDA, CGA, EGA color and EGA monochrome profiles, SCREEN 0/1/2/7–10, immutable text and indexed graphics frames, keyboard and screen-line editing, function-key macros, formatted output and the virtual printer. Phase 2 implemented palettes, graphical text, independent screen pages, coordinate mapping, PSET/PRESET/POINT, LINE, VIEW/WINDOW/PMAP, CIRCLE, PAINT and DRAW. Native process and CLI smoke tests verified graphics pixels, color changes, resizing, page switching, input, break and SYSTEM across the four profiles.

Phase 3 implemented the standard byte-token catalog, exact stored numeric payloads, canonical listings, all three BAS codecs and protected program restrictions. LOAD, RUN, SAVE, MERGE, AUTO, DELETE, RENUM, LIST/LLIST, EDIT and TRON/TROFF have reference-based tests. Both Release hosts ran ASCII, FF tokenized and FE protected graphics programs. Native and physical-console smoke tests verified automatic entry and interruption, renumbering, editing, printer listings and protected saves/reloads.

Phase 4 implemented packed sprite GET/PUT, PALETTE USING, contiguous numeric arrays, a session-owned guest data segment, CLEAR/FRE, variable pointers, DEF SEG, PEEK/POKE and FD-format BLOAD/BSAVE. Display memory is shared between BASIC drawing, guest memory access, video ports and snapshots, with 64, 128 and 256 KiB EGA configurations. INP/OUT/WAIT expose modeled video registers and retrace. Twenty-eight Release process runs verified sprite transfers, memory-image bytes, display-memory access and printer markers across both hosts, all three BAS formats and the supported adapter profiles and capacities. Reference-derived tests also verify register, allocation, protection and cancellation behavior.

Phase 5 implemented the shared byte scanner, historical staged MBF input and output, recoverable numeric diagnostics, original single-precision transcendental routines and optional /D computations, ordinary string mutation, the physical DATA cursor, typed console fields, the ordered execution stack, guest-backed DEF FN parameter blocks, and error and continuation state. A shared language fixture passed 12 Release executable runs across the CLI and native desktop, ASCII/FF/FE files and both math modes, with exact printer bytes and language-controlled graphics. Interactive process checks verified INPUT retry, a stopped error handler, direct ERR/ERL inspection and CONT.

Phase 6 implemented the configurable file workspace, sequential/append/random files, FIELD aliases, file sharing and locking, terminal-backed devices, file retention and CHAIN/COMMON, DOS directory services, session environment, device/extended errors and opt-in SHELL through the shared terminal. Six Release executable runs passed the integrated file workflow across the CLI and native desktop and all three BAS formats, with exact sequential, random-record and printer bytes. Native presentation tests verify shell output and resulting graphics in each format. Interactive process checks verified SHELL command entry, EXIT, Ctrl+Break and recovery into BASIC.

Phase 7 implemented the session-local DATE$/TIME$ clock, MBF TIMER, binary and random-mode printer output, registered virtual character-device IOCTL, MOTOR compatibility, COM communications files, single-voice BEEP/SOUND/PLAY with Windows speaker playback, light pen, joystick functions, shared physical keyboard metadata and all six event classes. The common guest port dispatcher models keyboard, timer/speaker, game, UART and parallel-printer registers and related BIOS fields alongside the existing video ports. Both Release executables ran the integrated device fixture in ASCII, FF-tokenized and FE-protected formats with exact printer output and SYSTEM exit. Native presentation tests verify the event-controlled pixels and rendered bitmap. Native window interaction verified F1 and configured Ctrl+Break traps, ordinary Ctrl+Break recovery and mouse input. The physical CLI verified command entry and INPUT. Authentic device timing, physical serial and controller behavior remain tracked in the compatibility inventory.

Phase 8 reviewed and tested the standard syntax forms, including the 118 in-scope statement entries, 66 function entries, operators, startup configuration and file encodings. The independent token table covers all 172 standard reserved-word names and 10 symbolic tokens. The audit corrected program lexing and imports, numeric expression behavior, reduced memory configuration, console redirection and named devices, graphics coordinate state, file I/O and speaker timing.

Phase 9 corrected independent CP437 standard redirection and exhausted-host-input termination, physical console editing and cursor synchronization, the documented guest file header, default and legacy KYBD: opens, raw ASCII serial record transfers, video mode/page transitions, WIDTH border and LOCATE/editor cursor behavior, and foreground BEEP. Added 144 independent signed MBF results and the integrated Phase9Corrections.bas program, with exact file bytes and a native rendered page-alias fixture. Of the 339 standard form groups in the [form inventory](docs/compatibility-forms.json), 177 are verified, 128 are modeled and 34 await authentic reference comparison. Eight machine-code and OEM groups remain deferred. All 124 statement and 67 function heading identifiers match the local reference.

Phase 10 corrected binary program and memory-image transfers, narrow SCRN: control-byte wrapping, guest BIOS key trapping, suspended PEN/STRIG latch reads, writable BIOS configuration and video-data shadows, and CGA register defaults. BLOAD reads its complete declared payload before writing guest memory, and guest keyboard trapping checks completed blocks. The integrated [Phase10Corrections.bas](tests/Fixtures/Phase10Corrections.bas) fixture verifies exact FD and printer bytes, screen and event behavior, BIOS data and CGA/EGA graphics in both hosts. The desktop presentation test covers both profiles in all three formats and at two window sizes.

Phase 11 corrected early binary MERGE rejection, ASCII program EOF and encoding selection, historical logical-line serialization, normalized numbered edits and AUTO, native and CLI Insert+Tab and explicit LF editing, and serial receive-error latches. The shared editor layout handles physical rows and body offsets, including full-width continuations. The integrated [Phase11Corrections.bas](tests/Fixtures/Phase11Corrections.bas) fixture verifies full-row screen output, receive error recovery and CHAIN into independently encoded DOS ASCII continuation data. Native presentation and process checks pass for CGA and EGA and all three program formats.

### Milestone status

Phase 12 is in progress following a further reference audit. The conditional GOTO loop scanner correction passes all 751 Debug tests. Remaining tasks are the shared DRAW/PLAY macro grammar, physical-console pause and printer controls, shared Alt+numpad CP437 entry and integrated acceptance.

The reference-based acceptance criteria are met through Phase 11. The [acceptance runner](tests/Verify-Compatibility.ps1) passed 216 actual interpreter runs in Debug and Release, covering both hosts, all three BAS formats, both math modes, all eight video profile and memory-capacity configurations, exact printer and data-file bytes, redirected CP437 input/output and forced host exit. The X# diff scanner reported zero findings across the 33 changed X# files. Release interaction checks verified native graphics-mode continued LINE INPUT with POS and SCREEN queries and physical-console cursor navigation, insertion, bounded editing and multi-line EDIT. All Phase 11 implementation steps and their regressions are complete within the reference-based milestone scope.

Exact historical behavior still requires comparison with an authentic GW-BASIC 3.23 executable and the relevant DOS and hardware configurations. The [coverage roadmap](docs/roadmap.md), [form inventory](docs/compatibility-forms.json) and [authentic comparison backlog](docs/authentic-comparison.md) document the tested behavior, known limits and future reproduction cases. Continue maintaining the implementation and compatibility evidence through [PLANS.md](PLANS.md).

### Compatibility boundaries

- Arbitrary 8086 execution, external DOS binaries and exact physical hardware emulation remain deferred. Parse affected commands and document their behavior.
- PCjr, Tandy and other OEM variants are tracked separately.
- Standard IBM-compatible GW-BASIC 3.23 is the baseline. Default to an EGA color profile with 256 KiB video memory.

### Completion criteria

Every in-scope syntax form is reviewed and has reference evidence and passing tests, including documented modeled behavior. Resolve discrepancies established by the available references. Record precisely which historical questions still require an authentic executable or physical hardware, together with the current tested behavior and a reproducible future check. Programs execute through the CLI and desktop using the same core, with compatible text and pixel screens, input, errors, numeric values, program/data bytes, events and device state. All three program formats work with reference-based protection semantics. Build and test actual X# projects, maintain clean modular architecture and commit each verified implementation step. Completion is reference-verified compatibility within the stated boundaries.
