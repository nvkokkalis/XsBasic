# XsBasic living implementation plan

The milestone contract is [GOALS.md](GOALS.md). This document is the living work sequence. Refine, split or reorder steps as evidence warrants, record decisions and blockers, and keep the next action current. Each independently testable step ends with a local Git commit after its tests pass, including relevant progress and documentation updates.

## Current status and next action

The five X# projects are registered in the solution and target .NET 10. The desktop and its presentation tests target `net10.0-windows`. The sandbox redirects the MSBuild user extensions path. Use the installed X# imports and serial compilation to avoid compiler-server contention.

```powershell
$xsImports = Join-Path $env:USERPROFILE 'AppData/Local/Microsoft/MSBuild'
dotnet build XsBasic.sln "-p:MSBuildUserExtensionsPath=$xsImports" -m:1 -p:UseSharedCompilation=false
dotnet test XsBasic.sln "-p:MSBuildUserExtensionsPath=$xsImports" -m:1 --no-build --no-restore
```

Phase 0 and the Phase 1 default EGA text-terminal implementation increment passed. Both hosts execute the initial interpreter slice in direct and program modes. 137 tests pass in Debug and Release, including 135 Core and 2 Windows Forms presentation tests. Both configurations build with zero warnings/errors using the installed X# compiler. Native desktop and CLI runtime smoke checks passed. The online NuGet vulnerability-data request failed in the restricted environment with NU1900. Local verification restored the cached packages with `-p:NuGetAudit=false` and built with `--no-restore`.

Phase 2 adapter profiles, indexed pages and basic graphics commands build in Debug with zero warnings/errors and pass 161 tests (159 Core and 2 Windows presentation). Both hosts render actual BASIC text, pixel, line and ellipse operations, palettes and coordinate mappings.

**Next action:** Implement PAINT solid/tile/background patterns using the reference scanline and boundary rules, then DRAW macros.

## Implementation phases

### Phase 0 — Foundation and coverage audit

- [x] Build the Core, CLI and xUnit projects, establish typed tokens, runtime, ASCII codec and basic execution.
- [x] Audit the local reference headings and original dispatch tables. See docs/roadmap.md for the missing entries.
- [x] Expand milestone scope to standard graphics and all three BAS formats.

### Phase 1 — Text terminal and desktop host

- [x] Extract shared video state and immutable visible-page text snapshots, with CP437 cells, saved page cursors, geometry, palette and revision metadata.
- [x] Add immutable indexed-pixel snapshots and a deterministic ARGB renderer with licensed 8x14 EGA font, palette, text blink and cursor rendering.
- [x] Publish changed immutable frames atomically at approximately 30 Hz, with forced publication at input, geometry changes and command completion.
- [x] Create XsBasic.Desktop (.NET 10 Windows Forms, X#), double-buffered native raster presentation, aspect-fit nearest-neighbor scaling, interpreter worker and cancellable keyboard queue. Retain the CLI and stream fixtures.
- [x] Implement basic command and INPUT entry, printable CP437 keys, Enter, backspace, prompt and input echo, Ctrl+Break, initial CONT and worker shutdown. Verify actual native window behavior and synthetic indexed-pixel presentation.
- [x] Add shared raw keyboard reads, standard e-ASCII extended-key translation, keyboard `INKEY$` and `INPUT$(n)`, desktop pause/resume and cancellation through nested expressions. Preserve stream input and CLI execution.
- [x] Add logical-line terminators and reflow, full-screen command editing, prompt-bounded program input, `EDIT line`/`EDIT .`, syntax-error editing, and LF preservation in DOS ASCII files.
- [x] Add F1–F10 macros, `KEY ON/OFF/LIST`, macro definitions, Alt editor shortcuts and the mode-dependent function-key label row. Event definitions and dispatch remain in Phase 7.
- [x] Complete the default EGA SCREEN 0 terminal increment, including page/colorburst transitions, cursor and reserved-row behavior, width, VIEW PRINT, COLOR/CLS, query validation and control characters. Adapter profiles and hardware-dependent timing remain in Phase 2.
- [x] Shared output-device and formatter implementation for PRINT, PRINT USING, WRITE, LPRINT, LLIST, LPOS, LCOPY, printer/device WIDTH and virtual LPT1 spool. File-based output will use this interface in Phase 6.
- [x] Verify the integrated default EGA desktop and CLI text-terminal increment, including INPUT/LINE INPUT, raw and extended keys, KEY macros, logical line editing, prompts, break and CONT. Further device/event forms and hardware timing are tracked in the appropriate later phases.

### Phase 2 — Graphics

- [x] MDA/CGA/EGA color and monochrome profiles, fixed EGA 256 KiB, mode descriptors for 0, 1, 2, 7, 8, 9, 10, host `--video` selection, adapter-specific fonts and text attributes, nominal hardware-dependent blink cadence.
- [x] Indexed pixel pages, active/visible pages and mode transitions, programmable palettes, graphical text/editor/cursor and screen controls (COLOR, PALETTE, CLS, WIDTH, PCOPY, SCREEN queries). Viewport-specific clearing joins the coordinate increment.
- [x] PSET/PRESET/POINT, STEP, VIEW/WINDOW/PMAP, viewport CLS and LINE/boxes/style masks with reference-based rounding and clipping.
- [x] CIRCLE, arcs, radial joins and aspect scaling, using the original integer octant algorithm.
- [ ] PAINT solid/tile/background patterns with cancellation and publication during filling.
- [ ] DRAW graphics macros, movement, scale, angles, colors, paint and variable substitution.
- [ ] Verify exact pixels, palettes, cursor and integrated native desktop/CLI graphics behavior. Review architecture and record remaining authentic differential checks.

### Phase 3 — Program formats and editing

- [ ] Token catalog and exact numeric payloads, canonical detokenization, ASCII/FF tokenized/FE protected codecs, links and terminators, protection restrictions. Inspect IBMRES, GWLIST, DSKCOM and GIODSK PROSAV/PROLOD.
- [ ] LOAD/RUN including ,R, SAVE default/,A/,P, MERGE, AUTO, DELETE, remaining LIST/EDIT edge behavior, RENUM line-reference rewriting, TRON/TROFF. Complete file-preservation transitions with Phase 6.

### Phase 4 — Advanced graphics and guest storage

- [ ] Contiguous numeric arrays preserving raw bytes, typed values, original ordering, graphics GET/PUT headers and per-mode packing, PSET/PRESET/AND/OR/XOR, PALETTE USING and VARPTR$ macro substitutions.
- [ ] Guest program/variable/string memory, CLEAR limits, FRE, VARPTR/VARPTR$, DEF SEG, PEEK/POKE, BLOAD/BSAVE, mapped display memory and video INP/OUT/WAIT.
- [ ] Verify sprite programs and memory-visible rendering against GENGRP/ADVGRP and later reference behavior.

### Phase 5 — Complete language semantics

- [ ] Lexical edge cases, line limits, literals, types, exact historical MBF rounding/math/formatting (including PRINT USING intermediate rounding), string functions, random seeds, arrays, DEF FN, DATA cursor and READ.
- [ ] Shared execution stack, every control-flow variant, CLEAR, STOP/CONT, numbered errors, ERR/ERL, ON ERROR, RESUME, overflow saturation, direct-mode and deferred syntax behavior.

### Phase 6 — Files and DOS

- [ ] OPEN/CLOSE/RESET, sequential/append/random, EOF/LOC/LOF, WIDTH, PRINT#/WRITE#/INPUT#/LINE INPUT#/INPUT$, FIELD aliases, LSET/RSET/MID$ assignment, GET/PUT records, locks. Reuse the shared keyboard/output-device interfaces and output formatter for applicable devices and files.
- [ ] CHAIN/COMMON, all program transitions and file-preservation flags.
- [ ] DOS paths/drives, FILES/NAME/KILL/CHDIR/MKDIR/RMDIR, ENVIRON/ENVIRON$, SHELL service, ERDEV/ERDEV$/EXTERR.

### Phase 7 — Devices and events

- [ ] DATE$/TIME$/TIMER, remaining printer device behavior, COM/communications GET/PUT, IOCTL/IOCTL$, MOTOR, PEN/STICK/STRIG, BEEP/SOUND/PLAY.
- [ ] KEY event definitions, ON KEY/COM/TIMER/PLAY/PEN/STRIG, event switches, priorities, handler return and ports. Injectable clock, input and device services.

### Phase 8 — Compatibility closure

- [ ] Verify every reference entry and syntax form, successful and error cases, complete programs via CLI and desktop, text/pixel snapshots, numeric results and file bytes.
- [ ] Resolve all in-scope differences, review architecture and deferred features. Use later manual and authentic 3.23 differential fixtures for ambiguities as available (no reference executable is currently present).

## Architecture improvement throughout

Keep the language core independent of host I/O. Use cohesive components with explicit responsibilities, typed data, central keyword and error handling, and isolated arithmetic, file, terminal and device services. Prefer straightforward code and meaningful abstractions. Review duplication, coupling, testability and component boundaries after each substantial feature group. Refactor under regression tests and update [architecture](docs/architecture.md) as necessary.

## Step completion and commits

For each independently testable implementation step:

1. Select or refine the relevant task.
2. Implement it and improve relevant structure.
3. Build actual affected projects and run relevant automated and runtime checks.
4. Review the diff, fix discovered defects and update this plan, compatibility evidence and architecture as applicable.
5. Stage the changes attributable to the step and create a descriptive local Git commit.

Keep failing or incomplete steps open with the observed blocker and next action. Record completed work and verification commands below.

## Progress and decisions

- 2026-12-26 — Verified Core and CLI compilation with explicit MSBuild user extensions path; behavioral testing and solution/test integration remain open.
- Milestone scope, deferred features and exit criteria are defined in GOALS.md.
- 2026-12-26 — Completed Phase 0: solution build and xUnit smoke tests (3 passed); inspected GWMAIN.ASM LINGET, RUN, GOSUB, GOTO and LET, and the local reference definitions and operator precedence for the next implementation steps.
- 2026-12-26 — First runnable slice: split the original core classes, added session execution and sorted program storage, ASCII codec, CLI and tests (8 passed). Consulted GWMAIN.ASM LINGET/RUN/GOTO/GOSUB/RETURN/LET, BIMISC.ASM RUNC/CLEARC and GIO86.ASM PRINT; the reference LIST/RUN/PRINT/SYSTEM sections informed tests for state reset, subroutine return, deferred errors and ASCII round trip. Full syntax, text formatting and structured errors remain open.
- 2026-12-26 — Typed token and arithmetic increment (22 tests passed). Manually inspected GWMAIN.ASM CRUNCH/NOTRES, GWLIST.ASM TSTANM, GWDATA.ASM OPTAB, GWEVAL.ASM DOMIN/NOTER and the local reference literals, variables, conversions, keyword tokens and operators. Typed tokens retain source positions and distinguish DATA/comment text. Corrected logical/relational precedence, operator aliases, integer rounding/promotion, hex/octal constants and string length errors. Exact MBF, decimal whitespace quirks, numeric formatting and full syntax remain open.
- 2026-12-26 — Control-flow increment (28 tests passed). Cached typed program lines, unified direct/stored execution around BasicAddress and separated control-flow handlers. Inspected GWMAIN.ASM FOR, NEXT86.ASM NEXT/NEXTS and FIVEO.ASM WHILE/WEND, plus reference IF, FOR, NEXT, WHILE and WEND. Tested nested loops, negative and skipped loops, combined NEXT including skipped inner loops, nested IF, calculated GOSUB, missing loop closers and STOP/CONT. Exact shared stack behavior and all malformed syntax variants remain open.
- 2026-12-26 — Variables and data increment (33 tests passed). Inspected BIPTRG.ASM DIM/PTRGET, GWMAIN.ASM DEFCON/READ/DATA and BIMISC.ASM CLEARC/RESTORE/SWAP/ERASE; cross-checked the corresponding reference entries. Added default type ranges, scalar/array separation, implicit dimensions, mixed brackets, option base, ERASE/SWAP and program DATA reading/restoration, including errors attributed to the DATA line. Added tests for those cases. Aggregate memory accounting, FIELD aliasing and exact DATA cursor edge behavior remain open.
- 2026-12-26 — MBF core increment (37 tests passed). Manually inspected MATH2.ASM ROUND, ROUNS, CSD, CINT, FIDIG and MATH1.ASM FIN/FINE, plus the reference MBF byte layout. BasicMbf stores signed normalized mantissas and binary scales using BigInteger, serializes four/eight-byte MBF, rounds halfway to even, and preserves double precision through literals, assignment, comparisons and add/subtract/multiply/divide. Exact byte layout and low-bit precision tested. Original guard-bit/intermediate rounding quirks, FOUT formatting, saturation diagnostics and transcendental routines remain to verify.
- 2026-12-26 — Built-in function and formatting increment (65 tests passed). Inspected BISTRS.ASM LEN/ASC/CHR/VAL/INSTR/MID, DSKCOM.ASM MKI/MKS/MKD and CV conversions, MATH1.ASM FOFMT and MATH2.ASM FOTCV/SIGD. The original source confirms MKS produces four bytes despite the local PC-BASIC prose typo. Added CP437 byte round trips, common string/math/conversion functions, exact-mantissa seven/sixteen-digit free formatting, and binary conversion regression tests. Historical trig approximations, VAL corner cases and exact FOUT intermediate rounding remain open.
- 2026-12-26 — Error-handling increment (70 tests passed). Inspected GWMAIN.ASM ERROR/ERRMOR/RESUME/ERRORS and the reference error table, ERR/ERL, ON ERROR and RESUME. Added structured BASIC error codes, per-session error registers, trapping, retry/next/line resume and disabled-handler rethrow. Tests cover trapped and direct errors, run reset, same-line continuation and missing RESUME. Floating overflow/division saturation without a trap, stack restoration, and precise error editor behavior remain open.
- 2026-12-26 — User-functions and random increment (75 tests passed). Inspected GWEVAL.ASM DEF/FNDOER parameter-block mechanics, MATH2.ASM RND, MATH1.ASM RNDA/RNDC/RNDMN2, GWDATA.ASM RNDCOP and GWMAIN.ASM RANDOM/STRNDS, plus the 3.23 reference RND/RANDOMIZE/DEF FN. Implemented separate parameter scopes, typed return conversion, recursion error, 24-bit LCG and default/negative seed fixtures. Integer RANDOMIZE follows the 1983 source high-word update; the 3.23 floating seed XOR rule is implemented from the reference and needs authentic differential verification.
- 2026-12-26 — PRINT spacing increment (78 tests passed). Inspected GIO86.ASM PRINT/COMPRT/TABER and the reference PRINT separator table. Added comma zone wrapping, TAB/SPC width modulo and numeric trailing blank suppression before a comma zone. The virtual screen, variable width and full formatting remain open.
- 2026-12-26 — Console INPUT and LINE INPUT increment (82 tests passed). Inspected GWMAIN.ASM INPUT/QTINP/VARLOP/SCNVAL/RDOINP and the reference INPUT and LINE INPUT entries. Added prompts, retry on invalid fields, validation before assignment, sequential subscript evaluation, whole-line strings and suppression of the output newline. Keyboard echo, exact editor behavior, interruption and numeric literal edge cases remain open.
- 2026-12-26 — Virtual text terminal increment (85 tests passed). Inspected GWSTS.ASM CLS/LOCATE/GTLINE/SCRENF and GIOSCN.ASM POS/SCNGPS, plus reference COLOR, WIDTH, VIEW PRINT and SCREEN. BasicTextTerminal owns character cells, attributes, cursor, 40/80-column width and scrolling region; session and parser share its state. Added tests for cursor/attribute queries, region scrolling, delayed wrap and width-dependent PRINT zones. Host rendering, multiple pages, SCREEN 0/PCOPY, keyboard echo and control-character edge cases remain open.
- 2026-12-26 — Text page increment (86 tests passed). Inspected GWSTS.ASM SCREEN/GTPRMS and the reference SCREEN/PCOPY entries. Added default four-page EGA text state, separate active/visible pages, saved cursor positions and character/attribute copying. Other adapter profiles, graphics and exact mode-transition behavior remain open.
- 2026-12-26 — Screen control increment (89 tests passed). Inspected GIOSCN.ASM SCNOL1 and SCNDRV.ASM CTLDSP/LCARET/LFEED plus the PRINT control-character table. Implemented CR/LF filtering, backspace erasure, tab stops, home, form feed and basic cursor movement. Logical line terminators, detailed boundary behavior and speaker integration remain open.
- 2026-12-26 — Console WRITE increment (89 tests passed). Used the local WRITE reference syntax and output rules to implement comma/semicolon-separated expressions, quoted strings, unpadded numbers and blank WRITE. File WRITE#, shared formatting and screen snapshots remain open.
- 2026-12-26 — Immutable text snapshot increment (89 tests passed). Character cells now store CP437 bytes; page objects own physical cursor state. CaptureSnapshot copies the visible page and clamps the displayed cursor as in SCNDRV.ASM SCNPOS. Pixel snapshots, publication and native presentation remain open.
- 2026-12-26 — Video state and rasterizer increment (93 tests passed). Extracted the terminal's mutable screen state, added common text/indexed snapshots with revision, mode and palette metadata, and bundled licensed CP437 EGA glyph masks. The pure rasterizer covers color, glyph orientation, blink, cursor and indexed palettes in regression tests. Live frame publication and the desktop host remain open.
- 2026-12-26 — Live snapshots and interactive input increment (99 tests passed, CLI transcript smoke test passed). BasicDisplayPublisher coalesces screen mutations at 30 Hz and publishes on input, geometry changes and command completion. BasicKeyboardQueue and BasicInteractiveRunner support CP437 line entry, backspace across wraps, prompts, break cancellation and initial CONT after interrupted stored execution. Consulted GWMAIN.ASM READY/MAIN, GIOKYB.ASM CNTCCN and BIMISC.ASM ENDCON. The Windows Forms presentation, logical screen-line editing and remaining keyboard functions remain open.
- 2026-12-26 — Native renderer and snapshots plan completed (101 tests passed). XsBasic.Desktop consumes immutable frames on its UI thread, reuses an ARGB buffer and bitmap, and paints the raster with its border at the display aspect ratio. Independent initial text/cursor blink intervals are 500/250 ms. The Windows Forms presentation tests cover text blink, cursor, synthetic indexed palettes, nearest-neighbor sampling, resizing, palette changes and raster-size changes. Native process smoke tests executed an ASCII BAS, selected two text pages, switched WIDTH 80 to 40, resized the window, accepted typed input/backspace, interrupted WHILE/WEND, executed SYSTEM and closed while waiting for command input, waiting for program INPUT or running a loop. The CLI direct and ASCII-file smoke tests also passed. Exact editor operations, adapter timing and BASIC graphics commands remain in the subsequent implementation tasks.
- 2026-12-26 — Raw keyboard increment (107 tests passed, zero build warnings/errors). Inspected GIOKYB.ASM CHSNS/INKEY/INCHRI/CNTCCN and the reference e-ASCII, INKEY$ and INPUT$ entries. Added a shared key-source contract, physical scan/e-ASCII distinction, queued and stream-backed reads, desktop pause and cancellation through DEF FN expressions. Tests cover no-echo fixed input, invalid counts, EOF, continuation after break and modifier translation. A redirected CLI BASIC program read and printed three bytes. Function-key macro expansion, logical screen editing and file-number INPUT$ remain open.
- 2026-12-26 — Logical screen editor increment (116 tests passed). Inspected SCNDRV.ASM LINTTB/SCNRDL/SCNMRK/BAKSPC/LTRUNC, SCNEDT.ASM INLRET/EDIT/ERREDT and GWMAIN.ASM LF handling, plus the reference special keys and EDIT sections. Text pages preserve logical-line terminators and extents through scrolling and PCOPY. The editor supports navigation, insertion/deletion, word movement, explicit LF, editing displayed lines, prompt-bounded input and the 255-byte limit. Implemented EDIT and last-line references, initial automatic syntax-error editing, and logical LF round trips in DOS ASCII programs. KEY macros and additional terminal edge cases remain open.
- 2026-12-26 — Function-key increment (121 tests passed). Inspected GWRAM.ASM STRTAB, GIOKYB.ASM CHSNS/GETFKY and GWSTS.ASM KEYS/KEYLST/KEYDSP, and the later reference macro defaults, KEY forms and Alt shortcuts. The per-session table stores up to 15 CP437 bytes, ending at NUL. The later reference's F6 carriage return and F9 trailing space are used where the 1983 table differs. Macro expansion feeds editor, INKEY$ and INPUT$ reads. The 40/80-column label row uses reverse-video previews and Ctrl+T selects the five-key bank at width 40. Event-specific KEY forms remain open.
- 2026-12-26 — EGA text-state increment (127 tests passed). Inspected GWSTS.ASM LOCATE/SCRENF/SCREEN/GWWID/CLS, SCNDRV.ASM SCNSWI/LTAB/LFEED/CCLRSN and GIOSCN.ASM POS/SCNGPS, plus the 3.23 SCREEN, WIDTH, VIEW PRINT, KEY and control-character reference. Implemented the reserved row with KEY OFF, query and parameter errors, width/view resets, non-destructive tab movement, and host-injected bell handling. Verified old/new page clearing, unaffected other pages and existing attributes, and preserved the distinction between physical screen inspection and BASIC SCREEN queries. The other adapter profiles, programmable palettes and hardware blink cadence remain Phase 2 work.
- 2026-12-26 — Output formatting, virtual printer and integrated text-terminal increment (137 tests passed in Debug and Release). Inspected BIPRTU.ASM PRINUS, MATH1.ASM PUFXE/FOTZS/PUFE, MATH2.ASM PUFOUT/PUI, GIO86.ASM COMPRT/TABER/CRIFEL/UPDPOS/FINLPT and GIOLPT.ASM LPTINI/LPTSOT/LPOS. Added shared screen/printer output devices, PRINT USING field parsing and exact-mantissa decimal extraction, LPRINT/LLIST/LPOS, the documented 3.23 LCOPY no-op, device widths and an explicit CP437 spool option. Verified string/numeric fields, format reuse, partial error output, printer CR/LF filtering and print-screen/echo actions. Native smoke tests exercised INPUT$, INKEY$ (Left e-ASCII 00 4B), insertion/deletion to enter 123, PRINT USING and spool bytes, EDIT to change OLD to NEW, an F1 macro, pause/resume, resizing/page selection and break/shutdown. A mixed-ending ASCII loader regression found by the native smoke was fixed and regression-tested, retaining CR-delimited logical LF in DOS EOF-terminated files. CLI redirected raw input, direct commands, program execution and spool output passed. The default EGA terminal increment is complete. Exact historical formatting/editor quirks require later differential verification, and file/event variants and other adapters remain in their documented phases.
- 2026-12-27 — Adapter profile increment (148 tests passed in Debug, zero build warnings/errors). Inspected GWSTS.ASM SCREEN/GTPRMS and the SCREEN/COLOR/PALETTE tables in the local reference and searchable Microsoft guide. Added immutable MDA/CGA/EGA color/monochrome profiles, fixed 256 KiB EGA geometry, --video in both hosts, licensed CGA and MDA glyphs and EGA nine-dot expansion, monochrome reverse/underline attributes and nominal refresh-based blink periods. CGA exposes the BASIC-visible single text page from the Microsoft screen table. Exact hardware timing and glyph differences require authentic differential checks. Graphics state and commands are next.
- 2026-12-27 — Indexed graphics-page increment (153 tests passed, zero Debug build warnings/errors). Consulted GWSTS.ASM SCREEN/GTPRMS, CLS and SCRENF, the local SCREEN, WIDTH, PCOPY, COLOR and PALETTE entries, and the searchable Microsoft guide tables. BasicVideoPage stores indexed pixels for graphics and shares editor/scroll/page-copy operations with text pages. BASIC selects all profile-supported modes with optional pages, graphical text and cursor snapshots. Implemented default and programmable EGA palettes, CGA COLOR palettes, SCREEN 10 two-phase pseudocolors, graphics WIDTH transitions, CLS and character recognition via actual glyph masks. Tests verify hidden/visible pages, pixel and palette immutability, color rules, viewport-independent text scrolling, graphics cursor inversion and validation. Physical VRAM aliasing joins Phase 4. Authentic differences in initial palette/color switches, text recognition for ambiguous glyphs and blink timings remain tracked. VIEW-dependent clearing is next.
- 2026-12-27 — Graphics coordinate and LINE increment (158 tests passed, zero Debug build warnings/errors). Inspected GENGRP.ASM SCAN1/SCAND/SCANN/PSET/POINT/ATRENT/DOGRPH/BOXLIN, GWSTS.ASM LINLP3 and the later reference VIEW/WINDOW/PMAP/POINT/LINE forms. Added per-session graphics accumulator, STEP, real pixel queries, inclusive viewport/border/fill, viewport CLS, logical-window transforms, PMAP and integer Bresenham with the source tie rule, boxes and circulating style bits. Tests cover rounded coordinates, query preservation, relative and Cartesian transforms, clipping, style, boxes and separate text/graphics clearing. For byte-valued pixel attributes and filled-box style behavior, the later behavioral reference takes precedence over older manual wording. Differences requiring authentic fixtures include precise WINDOW intermediate MBF rounding, clipping/style phase and POINT/PMAP behavior after mode transitions. CIRCLE is next.
- 2026-12-27 — CIRCLE increment (161 tests passed, zero Debug build warnings/errors). Manually inspected ADVGRP.ASM CIRCLE/CIRCLP/CPLOT8/CPLOT4/SCALE/CGTCNT/CLINE2 and the later reference circle syntax. Implemented the doubled-coordinate circle iteration, eight octants with source point-count arc selection, fractional aspect scaling, radial segments, logical-window radius conversion and cancellation checkpoints. Tests compare an entire radius-four raster and mode-specific aspect, WINDOW, radii, wrapping angles and errors. The model uses wider safe integers for extreme radii; authentic 16-bit overflow, exact MBF angle conversion and WINDOW radius edge behavior remain differential checks. PAINT is next.
