# XsBasic goals

## Milestone 1 — GW-BASIC 3.23 text-mode compatibility

Deliver an X# 3.1 Core, .NET 10 interpreter that runs ASCII-format GW-BASIC 3.23 BASIC programs from the command line and interactive console. Reproduce the observable behavior of all in-scope features of the original IBM PC-compatible GW-BASIC dialect.

### Required capabilities

- Direct and program modes, numbered lines, editing, listing, execution, interruption and continuation.
- All applicable statements, functions, operators, literal forms, variable types, arrays, user-defined functions, control flow, data statements and error trapping.
- Accurate signed 16-bit integers, Microsoft Binary Format single and double precision, type conversions, byte strings, numeric formatting and random-number sequences.
- Text-mode screen, cursor, character attributes, keyboard input, function keys and line editor.
- ASCII program loading, saving, merging and chaining, including DOS CP437 text, CRLF and end-of-file conventions.
- Sequential and random-access data files, binary data conversions, DOS-style filesystem and environment operations.
- Sound, clocks, event trapping, standard non-graphics devices and modeled BASIC memory and ports.

### Current baseline and remaining work

As of 2026-12-26 (commit `d49a2e1`), the Core, CLI and xUnit projects build successfully on .NET 10 with X# 3.1, and 78 tests pass. ASCII programs and direct commands execute through the same interpreter. The following capabilities have initial implementations and regression coverage. Full compatibility within these families remains part of the milestone.

| Area | Implemented | Remaining for milestone |
|---|---|---|
| Foundation and execution | Typed tokens, numbered program store, direct and stored execution, line/token addresses, RUN, LIST, NEW, END, SYSTEM, branches, subroutines, FOR/NEXT, WHILE/WEND, STOP/CONT | Complete syntax, shared stack and continuation semantics, editor commands (AUTO, EDIT, DELETE, RENUM, TRON/TROFF, LLIST), CLEAR and LIST variants |
| Values and expressions | Typed integers, byte strings, MBF single/double storage and core arithmetic, precedence, conversions, common string/math functions, MKI$/MKS$/MKD$ and CVI/CVS/CVD, RND/RANDOMIZE | Lexer and literal edge cases, exact historical MBF rounding, formatting, transcendental algorithms, saturation and random seed behavior |
| Variables and errors | Scalars, arrays, default types, DIM, OPTION BASE, ERASE, SWAP, DATA/READ/RESTORE, DEF FN, numbered errors, ERR/ERL, ON ERROR and RESUME | COMMON, FIELD aliasing, memory accounting, full DATA cursor behavior, error stack recovery, device diagnostics and remaining syntax variants |
| Text console | Stream-based PRINT, comma zones, TAB/SPC and numeric comma spacing | Virtual screen and renderer, cursor/pages/attributes/scroll region, PRINT USING, WRITE, width and screen commands, INPUT/LINE INPUT/INPUT$/INKEY$, KEY macros, interactive editing and interruption |
| Program and data files | Initial ASCII LOAD, SAVE ,A and CLI execution with CP437 and DOS file conventions | Remaining LOAD/SAVE/RUN variants, MERGE/CHAIN, sequential and random files, binary records, file locks, DOS filesystem/environment services |
| Devices and memory | No completed compatibility slice | Clocks, sound, event trapping, printer/serial and standard non-graphics peripherals, BASIC memory allocation, guest memory and ports |
| Compatibility closure | Automated regression tests for implemented slices and local reference evidence | Complete feature and syntax inventory, differential verification against GW-BASIC 3.23 where available, integrated program fixtures, structural review and resolution of every in-scope discrepancy |

### Immediate objective

Complete the text terminal and keyboard input slice. Introduce a deterministic virtual text screen and host adapter, route PRINT and cursor operations through that screen, implement INPUT and LINE INPUT, and add reference-based tests for text display and interactive behavior. Follow with the remaining program editor commands, file services, devices and memory. Refine the sequence in [PLANS.md](PLANS.md) as implementation evidence warrants.

### Compatibility boundaries

- Pixel graphics and graphical screen modes are deferred. Text-mode SCREEN, COLOR, PCOPY, VIEW PRINT and file/device GET and PUT remain required.
- Tokenized and protected BASIC program-file formats are deferred. ASCII SAVE and binary *data* files remain required. Recognize excluded formats and report their unsupported status explicitly.
- Arbitrary 8086 machine-code execution, external DOS binaries and exact physical hardware emulation are deferred. Model memory, standard ports and non-graphics peripherals through interpreter services. Record the affected CALL, USR and device-specific behavior in the compatibility checklist.
- GW-BASIC 3.23 is the baseline. Features specific to BASICA, Tandy or PCjr are classified separately.

### Completion criteria

Every in-scope language feature and syntax variant has compatibility evidence and passing automated tests. Complete BASIC programs run through both supported entry points with reference-compatible output, errors, state, text-screen behavior and data-file bytes. Numeric behavior is verified against MBF and GW-BASIC expectations. No known unresolved in-scope compatibility gaps remain.

The solution builds and tests successfully on .NET 10 with X# 3.1. The implementation is modular, readable, independently testable and documented. Consult [PLANS.md](PLANS.md) for the evolving implementation sequence and [compatibility coverage](docs/roadmap.md) for evidence.
