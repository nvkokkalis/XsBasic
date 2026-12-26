# XsBasic living implementation plan

The milestone contract is [GOALS.md](GOALS.md). This document is the living work sequence. Refine, split or reorder steps as evidence warrants, record decisions and blockers, and keep the next action current. Each independently testable step ends with a local Git commit after its tests pass, including relevant progress and documentation updates.

## Current status and next action

The three X# projects are registered in the solution and target .NET 10. The sandbox redirects the MSBuild user extensions path; use the installed X# imports and serial compilation to avoid compiler-server contention:

```powershell
$xsImports = Join-Path $env:USERPROFILE 'AppData/Local/Microsoft/MSBuild'
dotnet build XsBasic.sln "-p:MSBuildUserExtensionsPath=$xsImports" -m:1 -p:UseSharedCompilation=false
dotnet test XsBasic.sln "-p:MSBuildUserExtensionsPath=$xsImports" -m:1 --no-build --no-restore
```

Phase 0 passed. The first interpreter slice is runnable in direct and program modes; 85 tests pass. Numeric semantics, lexer and comprehensive command coverage remain preliminary.

**Next action:** Complete the virtual terminal renderer, screen pages and SCREEN 0/PCOPY, INPUT$/INKEY$ and remaining INPUT/LINE INPUT behavior, remaining PRINT formatting, and remaining program editing commands.

## Implementation phases

### Phase 0 — Build and test foundation

- [x] Resolve the X# imports for repeatable builds; document the portable invocation and retain the Core compiler settings.
- [x] Populate the solution with the three X# projects. The installed X# project type GUID is {AA6C8D78-22FF-423A-9C7C-5F2393824E04}.
- [x] Target net10.0 in the test project, reference Core, configure xUnit and the test SDK, and supply the X# Start stub with GenerateProgramFile disabled.
- [x] Replace template tests with real smoke tests and establish solution build and test commands.

Acceptance: actual Core, CLI and test projects build and the smoke tests pass.

### Phase 1 — Runnable interpreter foundation

- [x] Split the combined core file into cohesive lexer, parsing, values, program, execution and session components; preserve or improve behavior with tests.
- [x] Introduce typed tokens with source positions, a GW-BASIC keyword inventory, numbered program storage and line/token execution addresses.
- [x] Establish shared statement dispatch, structured BASIC errors and a per-session runtime.
- [x] Implement the initial direct PRINT and expressions, line editing/storage, LIST, NEW, RUN, END and SYSTEM.
- [ ] Supply terminal and in-memory test adapters and initial ASCII LOAD, SAVE ,A and CLI file execution.

Acceptance: direct arithmetic and a numbered ASCII program execute through the same engine, with deferred syntax errors in unreachable lines.

### Phase 2 — Values, expressions and functions

- [ ] Complete literal syntax (decimal, exponent, type suffixes, hex and octal), keyword recognition, comments and DATA tokenization.
- [ ] Implement GW-BASIC operator precedence, 16-bit logical operations, type promotion, default types and conversions.
- [ ] Replace provisional .NET floating arithmetic with exact MBF single and double precision operations and formatting.
- [ ] Complete scalar values, byte strings, string and numeric built-ins, MBF packing/unpacking and deterministic RND/RANDOMIZE behavior.

Acceptance: reference cases for precision, overflow, conversions, comparisons, strings and random sequences pass.

### Phase 3 — Program execution and data

- [ ] Complete LET, IF/THEN/ELSE, GOTO, GOSUB/RETURN, ON GOTO/GOSUB, FOR/NEXT, WHILE/WEND.
- [ ] Implement DIM, OPTION BASE, ERASE, SWAP, DEF type declarations, DEF FN, DATA/READ/RESTORE and COMMON.
- [ ] Complete CLEAR, STOP/CONT, TRON/TROFF, AUTO, DELETE, EDIT, LIST and RENUM.
- [ ] Implement GW-BASIC error codes, diagnostics, ERROR, ON ERROR, ERR, ERL and RESUME.

Acceptance: nested control flow, subroutine returns within lines, array bounds, error recovery and editor operations match reference cases.

### Phase 4 — Text terminal and input

- [ ] Model the text screen, cursor, pages, attributes, width and scroll region independently of the console renderer.
- [ ] Implement PRINT spacing, separators, TAB/SPC, PRINT USING, WRITE, CLS, LOCATE, COLOR, SCREEN 0, POS, CSRLIN, VIEW PRINT and text PCOPY.
- [ ] Complete INPUT, LINE INPUT, INPUT$, INKEY$, KEY macros and editor behavior, including interruption and continuation.

Acceptance: deterministic screen and keyboard fixtures verify text display and interactive program behavior.

### Phase 5 — Program files, data files and DOS services

- [ ] Complete ASCII LOAD, SAVE ,A, MERGE, CHAIN and RUN filename, CP437/CRLF/DOS EOF handling and program state transitions.
- [ ] Implement sequential/append/random OPEN, CLOSE, RESET, PRINT#, WRITE#, INPUT#, LINE INPUT#, INPUT$, EOF, LOC, LOF, WIDTH, GET/PUT, FIELD, LSET/RSET and file locking.
- [ ] Verify MBF and integer data interchange; implement DOS paths, directory operations, FILES, NAME, KILL, ENVIRON, SHELL service and related errors.

Acceptance: reference file operations and round trips produce compatible data bytes and diagnostics.

### Phase 6 — Devices, sound and events

- [ ] Implement clock and timer services, DATE$, TIME$, TIMER, printer and serial device operations, sound and standard non-graphics peripheral behavior.
- [ ] Implement event registration, scheduling and trapping for applicable timer, keyboard, communications, sound and peripheral events.
- [ ] Support documented device availability and error behavior through testable host services.

Acceptance: deterministic device and clock fixtures verify observable outputs, timing and trap control flow.

### Phase 7 — Memory compatibility

- [ ] Model BASIC memory allocation, limits, FRE, CLEAR, variable addresses and DEF SEG.
- [ ] Implement relevant guest PEEK/POKE, VARPTR/VARPTR$, BLOAD/BSAVE, INP/OUT/WAIT and standard non-graphics port behavior.
- [ ] Recognize deferred machine-code and hardware-specific commands and record their scope precisely.

Acceptance: verified memory layouts, byte operations and device behavior for the selected compatibility target.

### Phase 8 — Compatibility closure

- [ ] Audit every entry in the [compatibility checklist](docs/roadmap.md) against the original manual and PC-BASIC reference, including syntax variants and errors.
- [ ] Run regression programs, compare transcripts, screen state, errors and output files against reference behavior; use authentic GW-BASIC 3.23 for ambiguous cases when available.
- [ ] Resolve all remaining in-scope discrepancies, review structural quality, and verify the full milestone acceptance criteria.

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
