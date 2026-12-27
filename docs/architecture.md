# Interpreter architecture

The reusable XsBasic.Core library is independent of the CLI, Windows Forms desktop host and compatibility tests.

## Components

| Component | Responsibility |
|---|---|
| BasicLexer | Scan CP437 source bytes, keywords, identifiers, literals, line references, operators and comments |
| BasicParser | Parse expressions and statement syntax using GW-BASIC precedence |
| BasicProgram | Maintain sorted numbered lines and last-line references |
| BasicKeywords | Map standard reserved words and operators to byte tokens |
| BasicProgramTokens | Encode stored lines and derive canonical source and exact-value execution tokens |
| BasicValue | Represent integer, single, double and string values |
| BasicVariables | Resolve names, defaults, suffixes and conversions |
| BasicArrayStorage / BasicValueBytes | View contiguous array payloads and encode BASIC numeric values |
| BasicDataSegment | Own the linked program, variable and array tables, string heap and allocation limits |
| BasicProgramImage / BasicProgramRelocation | Share linked program records with file codecs and relocate retained execution addresses |
| BasicGuestMemory | Route wrapping segment/offset addresses to BASIC storage, adapter memory and guest RAM |
| BasicMemoryImage | Encode and validate FD-format BSAVE/BLOAD files |
| BasicSession | Own program and execution state, accept direct commands and numbered lines |
| BasicSession.Program | Parse program-file commands, apply replacement/merge/run transitions and coordinate listing destinations |
| BasicSession.Memory | Parse memory commands and enforce protected-program and execution-image rules |
| BasicTextTerminal | Provide stream I/O and terminal operations through the video state |
| BasicVideoProfile | Select the standard adapter's supported screen modes, memory and display geometry |
| BasicVideoState | Own page selection, screen geometry, cursor, colors and mutation revisions |
| BasicVideoMemory | Own packed adapter memory, CGA banks, EGA planes and text/font storage |
| BasicVideoPage | View adapter memory and own per-page cursor and logical-line metadata |
| BasicEgaController | Translate EGA guest memory accesses through sequencer, map selection, latches and graphics-controller write logic |
| BasicVideoPorts | Route indexed registers, display-start/cursor, palette and font controls, and modeled retrace status |
| BasicPaletteState | Map stored attributes to mode-specific hardware colors and blink phases |
| BasicGraphicsState | Own viewport, logical-window transforms, graphics position and shared indexed-raster drawing |
| BasicDrawMacroReader | Parse GML commands and resolve BASIC references via the existing expression parser |
| BasicPaintPattern | Decode packed CGA and planar EGA tile strings into logical pixel indices |
| BasicPixelPacking | Share CGA packed and EGA planar scanline encodings between sprites and paint tiles |
| BasicDisplaySnapshot | Immutable text or indexed-pixel frame data |
| BasicFrameRenderer | Convert snapshots to native-size ARGB rasters |
| BasicDisplayPublisher | Atomically publish immutable frames, coalescing screen mutations at 30 Hz |
| BasicKeyboardQueue | Transfer CP437 keystrokes to the interpreter with cancellable reads |
| BasicKeyboardDevice / IBasicKeySource | Share logical keystrokes between raw input functions and the line editor |
| BasicKeyMap | Translate host keys and modifiers into IBM scan codes and e-ASCII values |
| BasicFunctionKeys | Store session-owned soft-key definitions and provide status-label and editor shortcut mappings |
| BasicScreenEditor | Edit logical screen lines using page-owned cells, terminators and cursor positions |
| IBasicOutputDevice / BasicOutputFormatter | Share PRINT, WRITE, comma zones, spacing and listing output across destinations |
| BasicUsingFormatter | Scan PRINT USING fields, format values and preserve literal output before errors |
| BasicPrinters / BasicPrinterSpool | Maintain virtual printer widths and columns, byte output and ready-state flushing |
| BasicInteractiveRunner | Share the command prompt, session lifecycle and break handling between hosts |
| BasicDisplayControl (Desktop) | Own the reusable GDI bitmap and present frames at the display aspect ratio |
| BasicDesktopForm (Desktop) | Own the interpreter worker, input events, UI refresh timer and shutdown lifecycle |
| BasicProgramCodec | Validate and read/write ASCII, FF tokenized and FE protected programs |
| BasicProtectedProgram | Implement the historical protected-file transformation within the codec |

The interpreter scans CP437 source upon entry and evaluates statement syntax when reached during execution. Numbered lines are inserted, replaced or deleted in a sorted program store. Stored line bodies use GW-BASIC byte tokens as their authoritative representation. BasicProgramTokens decodes those bytes into canonical listing text and execution tokens in the same pass, retaining token and literal byte offsets without parsing the listing again. Direct commands use the same source-to-token path with a transient command buffer. The source line and expanded token body have separate limits. A program counter identifies the line and token position, permitting branches, nested loops and return to a statement within a line.

Program-range commands share inclusive bounds and the last edited/listed line. Renumbering validates a complete old-to-new line mapping, updates the byte payloads of reference tokens and replaces the sorted program. Retained execution addresses are relocated using the same mapping. BasicAddress distinguishes an entry into a stored line from a resume within its tokens, allowing tracing to follow actual line entries.

BASIC values use typed storage and centralized operations. BasicMbf now represents single and double values with exact signed mantissas and binary scales. BASIC-specific conversions and core arithmetic operate on MBF; free-format decimal output uses exact mantissas and the historical digit budget; transcendental routines and historical intermediate rounding quirks still require verification. Use invariant numeric parsing and CP437 for legacy plain-text files with DOS line endings. BasicProgramCodec validates complete ASCII or binary imports, with token-aware line boundaries, and rebuilds binary links at the default program origin. It constructs the complete file before replacing the destination. BasicProgram owns the protected state and guards public source access and editing, while its internal execution projection supports normal program execution.

The terminal supports stream I/O and a concurrent keyboard queue. Stream fixtures provide deterministic transcripts. On the interpreter thread the screen editor assembles logical lines directly from page-owned cells, extents and line terminators, reflows edited rows within the scrolling region and protects program input prompts. The interactive runner owns a cancellation token for each prompt and command, so the host can interrupt execution or blocked input without ending the interpreter session. Cancellation is also checked between statements and propagated through expressions and user functions. Program-line EDIT and automatic syntax-error editing communicate an edit request to the runner.

AUTO numbering is session-owned, including the remembered increment and the next line number. The runner presents its generated prompt using the native logical-line editor or prefixes redirected input. The physical CLI uses a cancellable key reader for the automatic body, preventing an interrupted cooked console read from feeding partial input into the next command. Ctrl+C and Ctrl+Break return to normal command entry without saving the unfinished line.

The initial implementation separates BasicValue, BasicLexer, BasicVariables and BasicParser into files and adds BasicProgram, BasicSession and BasicProgramCodec. BasicLexer produces typed BasicToken values with source offsets and uses the centralized BasicKeywords inventory. BasicArithmetic owns numeric conversions and operators, with BasicMbf supplying the floating representation, core arithmetic and binary serialization. BasicFunctions implements common built-ins and BasicText centralizes CP437 byte conversion and comparison. BasicProgram caches tokenized lines, and BasicAddress identifies direct or stored execution and a token position. The control-flow partial class owns conditional and loop handling. BasicVariables resolves type defaults and scalar/array references; BasicArrayStorage enforces dimensions and index bounds. The data partial class reads stored DATA declarations independently of execution reachability. BasicRuntime holds evaluation state, isolated user-function parameter scopes and a per-session BasicRandom generator, and BasicRuntimeException/BasicErrors provide numbered diagnostics. The error partial class manages trap and resume addresses. BasicSession accepts an injected BasicTextTerminal (or input/output streams) shared with BasicRuntime. BasicTextTerminal delegates screen operations to BasicVideoState and its text or indexed video pages. Stream output preserves deterministic transcripts. BasicTextSnapshot and BasicIndexedSnapshot capture immutable frame data with geometry, revision and palette metadata. BasicFrameRenderer maps glyph masks and pixel indices to ARGB without a desktop dependency. BasicSession combines command dispatch with program execution; these responsibilities will be refined as compatibility expands. See [GOALS.md](../GOALS.md) and [PLANS.md](../PLANS.md) for scope and sequence. Expand the terminal abstraction into a virtual text screen and editor, and isolate clock, device, memory, sound and DOS filesystem behavior behind testable host services as their features are implemented.

The shared display descriptor and rasterizer support both text and indexed-pixel frame representations. BasicVideoMemory owns the physical adapter bytes, including text character/attribute pairs, CGA scanline banks, EGA planes, page padding and font data. BasicVideoPage views those bytes through cell, pixel and row operations for scrolling, editing and page copies. Graphical character reads recognize glyph masks in the actual pixels. BasicVideoProfile supplies adapter capacity, mode geometry and the bundled licensed EGA, CGA and MDA fonts.

Guest memory access uses the same adapter backing. BasicEgaController applies the indexed sequencer and graphics registers to guest reads and writes, including plane masks, read latches, rotation and logical operations. BasicVideoPorts owns the CRTC and attribute-controller state, routes the adapter-specific port operations and derives the status bits from an injected monotonic clock. The video state provides derived BIOS video information. The palette state maps logical attributes to display colors, including the capacity-dependent SCREEN 9 palette and SCREEN 10 blink phases. CRTC display-start, cursor and font selections affect the visible frame, while BASIC drawing uses the active page. Snapshots expand the selected visible text or indexed-pixel data and capture the applicable font and palette. The renderer overlays the graphics cursor during presentation. The publisher captures changed revisions and replaces the latest immutable frame atomically, forcing publication at input, geometry changes and command completion. WAIT checks the port condition while observing cancellation and publishing pending frames.

Graphics statement parsing delegates coordinates and operations to the per-session BasicGraphicsState. Its viewport and logical window convert BASIC coordinates into the active page's pixel indices. Line rasterization, circle octants, scanline fills and DRAW movements share clipping and pixel storage. GML variable and array references use BasicParser and BasicVariables. Drawing checkpoints check the operation cancellation token and publish changed frames through the terminal's existing throttled publisher. The public `CaptureDisplaySnapshot()` API returns either an immutable text frame or an indexed frame, enabling headless pixel assertions and desktop presentation through the same core.

The Windows Forms host starts a dedicated interpreter worker. The worker exclusively owns the session and mutable terminal state. The UI thread reads the latest immutable snapshot and enqueues CP437 keystrokes or signals break cancellation. A 33 ms UI timer presents changed frames and advances text and cursor blink phases independently. BasicDisplayControl uses the shared ARGB rasterizer, reuses a native-size pixel buffer and bitmap until geometry changes, and uploads pixels using bitmap scanline strides. The double-buffered control paints nearest-neighbor pixels inside a centered viewport that preserves the mode's display aspect ratio, with a colored border and black letterboxing. Closing the window cancels the worker and wakes blocked input. The message loop remains responsive until the worker completes, then all UI and keyboard resources are disposed.

The CLI uses the same interactive runner with stream input and output and supports standalone execution of all three program formats. The Core tests verify screen data, publication and interpreter cancellation without a UI. The Windows-targeted presentation tests exercise the real display control on an STA thread, including synthetic indexed-pixel snapshots and actual sprite, plane and palette changes from every BAS format.

BasicDataSegment owns linked program records, contiguous scalar and array tables, string descriptors, descending string storage and allocation limits. BasicProgramImage shares linked records with the binary file codec. BasicVariables resolves relocated arrays, while BasicArrayStorage views contiguous payloads in first-subscript-fastest order. BasicValueBytes shares integer and MBF encodings with CV/MK functions and preserves raw numeric bytes. Stored literal provenance and temporary string descriptors support allocations and compaction. BasicPixelPacking serves GET/PUT and PAINT, with packed CGA or planar EGA scanlines. The graphics state handles sprite transfer geometry and raster operations, and the palette state handles validated array-driven assignments.

BasicGuestMemory translates segment and offset addresses into the BASIC data segment, shared adapter storage, derived BIOS video fields, ROM glyph data or conventional guest RAM. BasicSession.Memory checks protected-program restrictions and coordinates memory commands. Program and variable-table indexes are validated after raw writes, and BasicProgramRelocation maps retained execution positions to surviving byte boundaries. BasicMemoryImage validates FD headers, payload length and terminators and uses the same atomic disk writer as the program codec. These boundaries let Phase 5 refine allocation and execution-stack behavior, and Phase 6 connect file descriptors and buffers to guest storage.

The output formatter works with an output device's column, width and text writes. Screen output uses BasicTextTerminal. Printer output uses per-session virtual LPT1–LPT3 state with a default in-memory spool and an optional caller-provided byte stream. PRINT USING scans format fields as values are evaluated and uses BasicMbf's exact-mantissa decimal extraction for fixed and scientific formats. Printer controls are dispatched on the interpreter thread, so screen copies and echo share the same video state and printer device. The host command-line option `--printer` explicitly appends LPT1 output to a chosen CP437 spool file. Phase 6 will connect these interfaces to open BASIC data files.
