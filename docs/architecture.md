# Interpreter architecture

The target design separates the reusable XsBasic.Core library from console hosting and compatibility tests.

## Components

| Component | Responsibility |
|---|---|
| BasicLexer | Tokenize keywords, identifiers, literals, operators and comments |
| BasicParser | Parse expressions and statement syntax using GW-BASIC precedence |
| BasicProgram | Maintain sorted numbered lines with source and tokens |
| BasicValue | Represent integer, single, double and string values |
| BasicVariables | Resolve names, defaults, suffixes and conversions |
| BasicInterpreter | Dispatch statements and maintain control flow |
| BasicSession | Own program and execution state, accept direct commands and numbered lines |
| BasicTextTerminal | Maintain text screen, attributes, cursor, scrolling and stream input/output |
| BasicProgramCodec | Read and write program files |

The interpreter tokenizes a line upon entry and evaluates statement syntax when reached during execution. Numbered lines are inserted, replaced or deleted in a sorted program store. Direct commands use the same execution engine. A program counter identifies the line and token position, permitting branches, nested loops and return to a statement within a line.

BASIC values use typed storage and centralized operations. BasicMbf now represents single and double values with exact signed mantissas and binary scales. BASIC-specific conversions and core arithmetic operate on MBF; free-format decimal output uses exact mantissas and the historical digit budget; transcendental routines and historical intermediate rounding quirks still require verification. Use invariant numeric parsing and CP437 for legacy plain-text files with DOS line endings. Extend the program codec to support tokenized and protected formats during this milestone.

The console adapter supplies keyboard and screen operations. In-memory terminal implementations support deterministic tests. Cancellation is checked between statements to interrupt running programs.

The initial implementation separates BasicValue, BasicLexer, BasicVariables and BasicParser into files and adds BasicProgram, BasicSession and BasicProgramCodec. BasicLexer produces typed BasicToken values with source offsets and uses the centralized BasicKeywords inventory. BasicArithmetic owns numeric conversions and operators, with BasicMbf supplying the floating representation, core arithmetic and binary serialization. BasicFunctions implements common built-ins and BasicText centralizes CP437 byte conversion and comparison. BasicProgram caches tokenized lines, and BasicAddress identifies direct or stored execution and a token position. The control-flow partial class owns conditional and loop handling. BasicVariables resolves type defaults and scalar/array references; BasicArrayStorage enforces dimensions and index bounds. The data partial class reads stored DATA declarations independently of execution reachability. BasicRuntime holds evaluation state, isolated user-function parameter scopes and a per-session BasicRandom generator, and BasicRuntimeException/BasicErrors provide numbered diagnostics. The error partial class manages trap and resume addresses. BasicSession accepts an injected BasicTextTerminal (or input/output streams) shared with BasicRuntime. BasicTextTerminal owns the virtual text pages with separate character and attribute cells, cursor, width and scroll region. Its stream output preserves deterministic transcripts; a host screen renderer and other adapter profiles are pending. BasicSession combines command dispatch with program execution; these responsibilities will be refined as compatibility expands. See [GOALS.md](../GOALS.md) and [PLANS.md](../PLANS.md) for scope and sequence. Expand the terminal abstraction into a virtual text screen and editor, and isolate clock, device, memory, sound and DOS filesystem behavior behind testable host services as their features are implemented.

The expanded design adds shared video mode descriptors, text/pixel pages, palette state, deterministic graphics algorithms and immutable display snapshots. The XsBasic.Desktop Windows Forms host will consume snapshots and enqueue keyboard input independently of interpreter execution. The existing CLI and stream fixtures remain available. Byte-backed numeric arrays and modeled guest memory will support sprites, palette arrays and video memory access.
