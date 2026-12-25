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

### Compatibility boundaries

- Pixel graphics and graphical screen modes are deferred. Text-mode SCREEN, COLOR, PCOPY, VIEW PRINT and file/device GET and PUT remain required.
- Tokenized and protected BASIC program-file formats are deferred. ASCII SAVE and binary *data* files remain required. Recognize excluded formats and report their unsupported status explicitly.
- Arbitrary 8086 machine-code execution, external DOS binaries and exact physical hardware emulation are deferred. Model memory, standard ports and non-graphics peripherals through interpreter services. Record the affected CALL, USR and device-specific behavior in the compatibility checklist.
- GW-BASIC 3.23 is the baseline. Features specific to BASICA, Tandy or PCjr are classified separately.

### Completion criteria

Every in-scope language feature and syntax variant has compatibility evidence and passing automated tests. Complete BASIC programs run through both supported entry points with reference-compatible output, errors, state, text-screen behavior and data-file bytes. Numeric behavior is verified against MBF and GW-BASIC expectations. No known unresolved in-scope compatibility gaps remain.

The solution builds and tests successfully on .NET 10 with X# 3.1. The implementation is modular, readable, independently testable and documented. Consult [PLANS.md](PLANS.md) for the evolving implementation sequence and [compatibility coverage](docs/roadmap.md) for evidence.
