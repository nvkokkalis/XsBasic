# Compatibility coverage

[GOALS.md](../GOALS.md) defines scope. [PLANS.md](../PLANS.md) is the implementation roadmap. Phase 4 advanced graphics and guest storage builds on the implemented text/graphics terminal, program formats and editing in both hosts. All 255 tests pass in Debug and Release. Coverage of the overall milestone remains partial.

| Feature family | Required coverage | Status |
|---|---|---|
| Lexing | Keywords, identifiers, literals, comments, DATA, colon boundaries, line numbers and limits | Shared CP437 source scanner and byte-token execution projection, canonical listing, exact MBF payloads, whitespace in numbers and line references, and independent source/expanded-buffer limits tested. Historical numeric accumulation is next. |
| Expressions | Precedence, types, comparisons, logical operations, MBF, exact formatting | MBF storage/core operations, staged numeric input, type promotion, signed saturation, trapped faults, precedence, single-precision transcendental routines, and historical decimal bracketing/PRINT USING intermediate rounding tested. Authentic differential fixtures remain. |
| Variables | LET, DEFINT/DEFSNG/DEFDBL/DEFSTR, DIM, OPTION BASE, ERASE, SWAP, COMMON | Contiguous guest scalar/array descriptors and payloads, first-subscript-fastest ordering, relocation, raw MBF copies, string descriptors and garbage collection tested. COMMON and exact function/stack workspace details pending. |
| String functions | ASC, CHR$, LEN, LEFT$, RIGHT$, MID$, INSTR, SPACE$, STRING$, STR$, VAL | Initial implementation and tests |
| Numeric functions | ABS, ATN, CDBL, CINT, COS, CSNG, EXP, FIX, HEX$, INT, LOG, OCT$, SGN, SIN, SQR, TAN, RND, RANDOMIZE | Original single-precision math coefficient algorithms, /D 56-bit mathematical results, numeric conversions, RND and RANDOMIZE seed words tested. Exact authentic last-bit cases, especially /D, require differential fixtures. |
| Numeric data | CVI, CVS, CVD, MKI$, MKS$, MKD$ | Shared byte codec tested with signed integer, MBF precision and noncanonical zero payload fixtures. |
| Data and functions | DATA, READ, RESTORE, DEF FN, FN | DATA/READ/RESTORE and DEF FN initial behavior tested |
| Execution | IF/THEN/ELSE, GOTO, GOSUB, RETURN, ON jumps, FOR/NEXT, WHILE/WEND, STOP, CONT, END | Initial IF, GOTO/GOSUB/RETURN, ON jumps, FOR/NEXT, WHILE/WEND, STOP/CONT and END tested; full edge behavior pending |
| Errors | ERROR, ON ERROR, ERR, ERL, RESUME, ERDEV, ERDEV$, EXTERR | Initial numbered errors/trap/resume tested; device errors and saturation pending |
| Editing | AUTO, DELETE, EDIT, LIST, LLIST, NEW, RUN, CLEAR, RENUM, TRON/TROFF, SYSTEM | Numbered edits, inclusive/open ranges, canonical LIST/LLIST, EDIT and dot references, DELETE, reference-aware RENUM, line-entry tracing and AUTO with native, console and redirected input tested. Remaining authentic differential checks are tracked below. |
| Text output | PRINT, ?, PRINT USING, WRITE, TAB, SPC, CLS, COLOR, LOCATE, WIDTH, SCREEN 0, SCREEN function, POS, CSRLIN, VIEW PRINT, text PCOPY | Shared formatting, PRINT USING string/numeric fields, comma zones, TAB/SPC and WRITE tested against the original output routines. Four-page EGA screen, screen queries, page/colorburst transitions, reserved row, control characters, immutable snapshots and native bitmap presentation tested. MDA/CGA/EGA profiles, geometry, fonts, monochrome attributes and adapter selection tested. Programmable EGA palettes tested. Historical numeric and hardware edge behavior pending. |
| Input | INPUT, LINE INPUT, INPUT$, INKEY$, KEY macros and events | Initial INPUT and LINE INPUT prompts, retry and assignment tested. Keyboard INKEY$ and INPUT$, extended e-ASCII, native logical-line editing, prompt protection, pause, break, CONT and KEY macro expansion/labels tested. Remaining editor edge cases, file INPUT$ and event traps pending. |
| ASCII program files | LOAD, SAVE ,A, MERGE, CHAIN, RUN filename | LOAD/RUN filename expressions and ,R, SAVE ,A, LIST to file and transactional MERGE tested. CHAIN and data-file preservation integration remain in Phase 6. |
| Data files | OPEN, CLOSE, RESET, EOF, LOC, LOF, FIELD, LSET, RSET, MID$ statement, GET/PUT, INPUT#, LINE INPUT#, PRINT#, WRITE#, LOCK, UNLOCK | Planned |
| DOS services | FILES, CHDIR, MKDIR, RMDIR, NAME, KILL, ENVIRON, ENVIRON$, SHELL service | Planned |
| Clock and events | DATE$, TIME$, TIMER, ON TIMER, ON KEY, ON COM, ON PLAY, ON PEN, ON STRIG, event switches | Planned |
| Devices | LPRINT, LLIST, LPOS, LCOPY, COM, PEN, STICK, STRIG, MOTOR, IOCTL, IOCTL$, device-specific WIDTH/GET/PUT | Virtual printer LPRINT/LLIST/LPOS, LCOPY no-op and printer WIDTH tested with CP437 spool bytes. Other devices and data-file access pending. |
| Sound | BEEP, SOUND, PLAY, PLAY function and events | Planned |
| Memory | FRE, DEF SEG, VARPTR, VARPTR$, PEEK, POKE, BLOAD, BSAVE, INP, OUT, WAIT | Guest data segment, CLEAR/FRE, variable pointers, DEF SEG, PEEK/POKE, FD images, guarded program self-edits and physical video mappings tested. Indexed EGA registers, CGA controls, CRTC display start/cursor, nominal retrace and cancellable WAIT are implemented. Keyboard/game/sound and other device ports remain Phase 7. |
| Machine code | CALL, CALLS, DEF USR, USR | Deferred per GOALS.md |
| Graphics | Graphical SCREEN/COLOR, CIRCLE, DRAW, LINE, PAINT, PALETTE, POINT, PMAP, PSET/PRESET, graphical GET/PUT, VIEW, WINDOW | Standard MDA/CGA/EGA modes share packed display memory with drawing, video ports and snapshots. Text, palette changes, cursor snapshots, scrolling, WIDTH, CLS, PCOPY and SCREEN queries are tested. GET/PUT, DRAW pointer substitutions and PALETTE USING have byte and pixel fixtures. EGA 64/128/256 KiB capacities, page strides and aliases are tested. Native bitmap fixtures cover integrated sprite, plane and palette changes. |
| Binary program files | Tokenized and protected LOAD/SAVE variants | FF/FE codecs, host file execution, all LOAD/RUN/SAVE variants and protection restrictions tested with independent byte fixtures. Exact numeric payloads, link reconstruction and malformed-file validation tested. |

Inventory each statement/function form against the [reference index](references.md) during the relevant phase, including errors, configuration differences, original syntax and dialect-specific variants. Add test references and observed behavior as individual cases are verified. The table is a group-level starting inventory; verify completeness before milestone closure.
## Detailed audit through Phase 4

Compared the PC-BASIC reference's 124 statement and 67 function headings with IBMRES.ASM and current dispatch. Excluding four OEM-only statement entries and two machine-code statement entries, initial handlers cover 77 of 118 entries after Phase 4, with 41 remaining. Phase 4 added nine statement entries (graphical GET and PUT, PALETTE USING, DEF SEG, POKE, BLOAD, BSAVE, OUT and WAIT) and five function entries (FRE, VARPTR, VARPTR$, PEEK and INP). Excluding USR, 51 of 66 function entries have handlers and 15 are missing. The 172 standard word-token names and 10 symbolic tokens match the reference inventory. Existing handlers still require form-level verification.

| Missing group | Statement entries or variants | Function entries |
|---|---|---|
| Terminal | KEY event definition/event switch and remaining file/device WIDTH forms | |
| Program editing | CHAIN, COMMON | |
| Data files | OPEN, CLOSE, RESET, FIELD, LSET, RSET, MID$ statement, file GET/PUT, INPUT#, LINE INPUT#, LOCK, UNLOCK | EOF, LOC, LOF |
| DOS | FILES, CHDIR, MKDIR, RMDIR, NAME, KILL, ENVIRON, SHELL | ENVIRON$, ERDEV, ERDEV$, EXTERR |
| Devices/events | BEEP, SOUND, PLAY statement/event switch, COM, IOCTL, MOTOR, PEN, STRIG switches, DATE$, TIME$, TIMER, ON event, communications GET/PUT | DATE$, TIME$, TIMER, PLAY, PEN, STICK, STRIG, IOCTL$ |

Protected and tokenized forms of LOAD/SAVE/RUN are implemented. CALL/CALLS, DEF USR and USR machine execution remain deferred. NOISE, TERM, BEEP ON/OFF and SOUND ON/OFF are OEM-specific. Track each form with reference and test evidence as it is implemented.

## Phase 2 verification and remaining graphics compatibility work

All six standard graphics modes have actual indexed page state. The tests exercise reference-derived pixel fixtures, mode/page transitions, programmable palettes, graphical text recognition and editing, line/circle geometry, patterned flood fills, DRAW macros and cancellation. The same renderer presents real interpreter frames in the Windows Forms tests. Native process smoke programs verified SCREEN 7, 8 and 9 on EGA color, SCREEN 10 pseudocolor blinking on EGA monochrome, SCREEN 1/2 on CGA and reverse-video text on MDA. CLI ASCII programs ran using all four profiles.

The following details require further authentic GW-BASIC 3.23 differential evidence during language semantics and compatibility closure:

- EGA 64/128/256 KiB profiles, packed CGA memory, EGA plane/page aliasing and indexed controller registers share storage with BASIC raster operations. Tests verify plane reads/writes, latches, set/reset and color-compare, CRTC display-start/cursor, raw palettes, mutable fonts, CGA controls and modeled retrace. Exact BIOS mode-clearing boundaries, uncommon register combinations and physical timing remain differential checks. Graphics GET/PUT, PALETTE USING and binary `VARPTR$` DRAW substitutions have byte and pixel fixtures. PC-BASIC describes word alignment, while ADVGRP's CGA calculation and Microsoft's GET size formula establish byte alignment. Authentic EGA odd-width fixtures remain a differential check.
- Adapter palette defaults and colorburst transitions, monochrome attribute details and actual CRTC blink cadence. The current profiles use modeled refresh-based timing and licensed CP437 glyph masks.
- Exact WINDOW intermediate MBF arithmetic, extreme coordinate arithmetic, style phase and clipping at historical boundaries, and PMAP/POINT state across screen changes. The implementation uses the source LINLP3 tie rule and the later behavioral reference for byte-valued pixel attributes and filled-box style masks where older manual wording differs.
- Exact historical BIOS graphics-character recognition for ambiguous glyphs, CIRCLE extreme-radius and angle rounding, unusual preexisting PAINT tile boundaries and DOS paint-queue exhaustion, plus DRAW TA rounding and guest macro-stack limits.

The original 1983 source and later Microsoft and PC-BASIC reference documents support the current fixtures. An authentic 3.23 executable is currently absent from the local reference collection. Keep discrepancies open until the relevant later phase verifies them.

## Phase 3 verification and remaining program-format details

The standard token catalog, canonical listing, binary integer and MBF payloads, and ASCII/FF/FE codecs have independent byte fixtures. The tests cover relocated binary links, exact low MBF bits, literal CP437 and embedded zero/EOF bytes, protected counter cycles and EOF variants, invalid structures, source restrictions, program transitions, renumbering and trace behavior. All 217 tests passed in Debug and Release (212 Core, 5 desktop presentation) with zero build warnings/errors. Both Release hosts ran all three formats with graphics pixel assertions and printer output. Native window smoke verified AUTO/Ctrl+Break, renumbering, editing, printer listing, protected SAVE/LOAD and SYSTEM. Physical console and redirected-input smoke verified AUTO entry and cancellation without saving the unfinished line.

Remaining work and compatibility decisions:

- The modeled default guest layout shares linked program records with the binary codec and enforces BASIC memory limits. PEEK/POKE and BLOAD/BSAVE follow PRODIR. Guest program edits must retain a valid linked image within its allocated extent, with execution addresses relocated to surviving token boundaries. Malformed structures remain available for repair and fail on program use. Changed cached DEF FN definitions are invalidated. Exact interpreter work-area offsets, further execution-stack semantics and unusual raw self-modification require authentic differential checks.
- Phase 5 retains lexical and numeric edge cases, including whitespace within numeric literals and line numbers, reserved-word boundary quirks, exact historical line-buffer boundaries and MBF rounding/formatting. Binary saves retain their exact numeric payloads even when canonical ASCII listings round them.
- Phase 6 will connect the LOAD/RUN `,R` transition to actual open data-file preservation, implement CHAIN/COMMON and complete DOS path, drive and device behavior. The current program-file commands operate on host paths and the modeled screen/printer destinations.
- Imports validate the complete program before replacing or merging it. This deliberately preserves the current program across a malformed import, including when historical ASCII LOAD/MERGE would have applied some lines before reporting an error. Saves serialize fully before replacing the destination.
- The binary reader reconstructs nonzero line links, accepts the documented protected EOF conventions and rejects invalid stored records, internal pointer tokens and line numbers above 65529. Authentic fixtures for unusual trailing padding, hidden high-numbered records and alternative memory origins remain compatibility-closure work.
- Reference-derived RENUM relocates retained execution addresses and leaves numeric data, comments and external CHAIN targets intact. Exact suspended execution, dot, error-trap and protected metadata corner cases, AUTO boundary behavior, trace entry timing and remaining screen-editor differences require authentic 3.23 comparison in Phase 8.

## Phase 4 verification and remaining guest-memory details

The local assembly's array and pointer routines, graphics sprite routines, memory-image commands and protected-access checks support the byte-level fixtures. IBM EGA register and memory descriptions and the later language reference support the capacity, plane and palette behavior. Tests verify array packing and relocation, descriptors, string compaction, guest program edits, overlapping segment addresses, FD image headers and EOF, GET/PUT raster operations, PALETTE USING, CRTC display/cursor addresses, mutable fonts, raw plane reads/writes and WAIT completion/cancellation. The integrated fixture reloads a sprite saved from a single-precision array into an integer array and draws it using the same packed bytes. The native STA test renders real program frames with raw plane writes and palette changes in all three BAS formats.

All 255 tests passed in Debug and Release (249 Core, 6 desktop presentation) with zero build warnings/errors. Each Release executable passed 14 smoke runs. The EGA color programs ran in ASCII, FF and FE formats at 64, 128 and 256 KiB, validated pixels, copied sprites through an FD file, saved and restored a raw plane byte, switched pages and waited for retrace. Additional runs verified EGA monochrome text at 64 KiB, SCREEN 10 at 128/256 KiB, CGA even/odd graphics-bank addressing and MDA text bytes. Every run reached its printer success marker and exited with SYSTEM. The EGA color runs also verified exact 76-byte sprite and nine-byte plane image sizes and their expected header/payload bytes.

Remaining work includes:

- Confirm exact interpreter work-area offsets, temporary string descriptors, garbage-collection ordering, DEF FN parameter storage and execution-stack limits. Phase 5 will integrate the existing guest storage with the remaining language semantics. File-number VARPTR and file buffers belong to Phase 6.
- Confirm authentic odd-width EGA sprite strides, cross-mode transfers and extreme coordinate/array-boundary effects. The implementation uses byte-aligned sprite rows and preserves the encoded horizontal bit count when reading SCREEN 1 sprites.
- Confirm BIOS video-data shadow fields and write semantics, mode-clearing boundaries, CGA palette defaults, uncommon register configurations and physical retrace/blink timing. The current BIOS video information is derived from the modeled adapter state. Actual mode geometry follows SCREEN and the documented profiles.
- Complete keyboard, timer, sound and other device ports in Phase 7. Arbitrary machine execution remains outside the milestone boundary.

Authentic 3.23 differential verification remains open in Phase 8 because the local reference collection contains the 1983 source and later manuals but no runnable 3.23 executable.
