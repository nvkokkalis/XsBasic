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
| BasicNumericInput / BasicNumericContext | Accumulate historical decimal values, choose precision and route recoverable numeric diagnostics or trapped faults |
| BasicMath / BasicDoubleMath | Evaluate original single-precision mathematical routines and the optional 56-bit transcendental mode |
| BasicDecimalOutput | Share historical decimal bracketing and digit extraction across free and USING formats |
| BasicVariables | Resolve names, defaults, suffixes, descriptor allocation and temporary-string lifetimes |
| BasicDataCursor / BasicFieldReader | Scan DATA at physical program positions and share CP437 field and numeric-prefix parsing |
| BasicExecutionStack | Order FOR, WHILE and subroutine frames, account for persistent and transient guest stack space and relocate retained addresses |
| BasicParameterStorage | Maintain guest active/building parameter tables and saved caller blocks, expose local descriptors and string roots |
| BasicErrorState / BasicFaultFrame | Retain ERR/ERL, the configured handler, saved retry address and reported error location |
| BasicArrayStorage / BasicValueBytes | View contiguous array payloads and encode BASIC numeric values |
| BasicDataSegment | Own the linked program, variable and array tables, string heap and allocation limits |
| BasicSessionOptions | Define static file workspace, record-buffer capacity and per-session program origin |
| BasicDosFileSystem / BasicDosErrors | Resolve DOS paths and devices within a session and translate host I/O errors |
| BasicFileTable / BasicDataFile / BasicDiskHandle | Own file-number slots, guest file blocks and shared host file leases |
| BasicProgramImage / BasicProgramRelocation | Share linked program records with file codecs and relocate retained execution addresses |
| BasicGuestMemory | Route wrapping segment/offset addresses to BASIC storage, adapter memory and guest RAM |
| BasicMemoryImage | Encode and validate FD-format BSAVE/BLOAD files |
| BasicSession | Own program and execution state, accept direct commands and numbered lines |
| BasicRuntime | Own session evaluation services, function invocation, random state, numeric context, error state and execution stack |
| BasicSession.Program | Parse program-file commands, apply replacement/merge/run transitions and coordinate listing destinations |
| BasicSession.Memory | Parse memory commands and enforce protected-program and execution-image rules |
| BasicSession.ControlFlow / BasicSession.Errors | Dispatch conditional and loop control, error traps and execution continuation |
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

BASIC values use typed storage and centralized operations. BasicMbf represents single and double values with exact signed mantissas and binary scales. BasicNumericInput implements staged decimal accumulation and exponent scaling using the original MBF powers of ten. BasicNumericContext gives each session recoverable floating-point diagnostics and signed saturation when error trapping is inactive. Standalone arithmetic and byte-code APIs retain strict fault behavior. BasicMath uses byte-exact coefficient tables and the source single-precision algorithms, including double-precision trigonometric range reduction. The /D option uses BasicDoubleMath's high-precision integer series, returning 56-bit MBF. BasicDecimalOutput implements the original decimal-bracketing table, MBF reciprocal-of-ten shifting and digit extraction, shared by free-format and USING output. Use invariant numeric parsing and CP437 for legacy plain-text files with DOS line endings. BasicProgramCodec validates complete ASCII or binary imports, with token-aware line boundaries, and rebuilds binary links at the default program origin. It constructs the complete file before replacing the destination. BasicProgram owns the protected state and guards public source access and editing, while its internal execution projection supports normal program execution.

The terminal supports stream I/O and a concurrent keyboard queue. Stream fixtures provide deterministic transcripts. On the interpreter thread the screen editor assembles logical lines directly from page-owned cells, extents and line terminators, reflows edited rows within the scrolling region and protects program input prompts. The interactive runner owns a cancellation token for each prompt and command, so the host can interrupt execution or blocked input without ending the interpreter session. Cancellation is also checked between statements and propagated through expressions and user functions. Program-line EDIT and automatic syntax-error editing communicate an edit request to the runner.

AUTO numbering is session-owned, including the remembered increment and the next line number. The runner presents its generated prompt using the native logical-line editor or prefixes redirected input. The physical CLI uses a cancellable key reader for the automatic body, preventing an interrupted cooked console read from feeding partial input into the next command. Ctrl+C and Ctrl+Break return to normal command entry without saving the unfinished line.

BasicSession coordinates command dispatch and direct or stored execution. Its partial classes group program transitions, editing, graphics, memory, data, input, string assignments, control flow and errors. BasicRuntime supplies the shared evaluation services and BasicFunctions implements the expression built-ins. BasicText centralizes CP437 byte conversion and comparison. Session constructors accept an injected BasicTextTerminal or input/output streams, and BasicRuntime shares the same terminal, guest storage and expression state across statement handlers. Clock, device and DOS filesystem services will use the same testable boundaries as their features are implemented. See [GOALS.md](../GOALS.md) and [PLANS.md](../PLANS.md) for scope and sequence.

The shared display descriptor and rasterizer support both text and indexed-pixel frame representations. BasicVideoMemory owns the physical adapter bytes, including text character/attribute pairs, CGA scanline banks, EGA planes, page padding and font data. BasicVideoPage views those bytes through cell, pixel and row operations for scrolling, editing and page copies. Graphical character reads recognize glyph masks in the actual pixels. BasicVideoProfile supplies adapter capacity, mode geometry and the bundled licensed EGA, CGA and MDA fonts.

Guest memory access uses the same adapter backing. BasicEgaController applies the indexed sequencer and graphics registers to guest reads and writes, including plane masks, read latches, rotation and logical operations. BasicVideoPorts owns the CRTC and attribute-controller state, routes the adapter-specific port operations and derives the status bits from an injected monotonic clock. The video state provides derived BIOS video information. The palette state maps logical attributes to display colors, including the capacity-dependent SCREEN 9 palette and SCREEN 10 blink phases. CRTC display-start, cursor and font selections affect the visible frame, while BASIC drawing uses the active page. Snapshots expand the selected visible text or indexed-pixel data and capture the applicable font and palette. The renderer overlays the graphics cursor during presentation. The publisher captures changed revisions and replaces the latest immutable frame atomically, forcing publication at input, geometry changes and command completion. WAIT checks the port condition while observing cancellation and publishing pending frames.

Graphics statement parsing delegates coordinates and operations to the per-session BasicGraphicsState. Its viewport and logical window convert BASIC coordinates into the active page's pixel indices. Line rasterization, circle octants, scanline fills and DRAW movements share clipping and pixel storage. GML variable and array references use BasicParser and BasicVariables. Drawing checkpoints check the operation cancellation token and publish changed frames through the terminal's existing throttled publisher. The public `CaptureDisplaySnapshot()` API returns either an immutable text frame or an indexed frame, enabling headless pixel assertions and desktop presentation through the same core.

The Windows Forms host starts a dedicated interpreter worker. The worker exclusively owns the session and mutable terminal state. The UI thread reads the latest immutable snapshot and enqueues CP437 keystrokes or signals break cancellation. A 33 ms UI timer presents changed frames and advances text and cursor blink phases independently. BasicDisplayControl uses the shared ARGB rasterizer, reuses a native-size pixel buffer and bitmap until geometry changes, and uploads pixels using bitmap scanline strides. The double-buffered control paints nearest-neighbor pixels inside a centered viewport that preserves the mode's display aspect ratio, with a colored border and black letterboxing. Closing the window cancels the worker and wakes blocked input. The message loop remains responsive until the worker completes, then all UI and keyboard resources are disposed.

The CLI uses the same interactive runner with stream input and output and supports standalone execution of all three program formats. The Core tests verify screen data, publication and interpreter cancellation without a UI. The Windows-targeted presentation tests exercise the real display control on an STA thread, including synthetic indexed-pixel snapshots, actual sprite, plane and palette changes from every BAS format, and the integrated language fixture in both math modes.

BasicDataSegment owns the static file workspace, linked program records, contiguous scalar and array tables, string descriptors, descending string storage and allocation limits. BasicSessionOptions reserves the interpreter workspace and fixed file blocks, including the program I/O slot. The default origin remains 126Dh, and /F and /S alter it for the session. BasicProgramImage shares linked records with the binary file codec, using the session origin for BASIC saves and the default for standalone codecs. BasicVariables resolves relocated arrays, while BasicArrayStorage views contiguous payloads in first-subscript-fastest order. BasicValueBytes shares integer and MBF encodings with CV/MK functions and preserves raw numeric bytes. Stored literal provenance and a stack of temporary string descriptors support allocations and compaction. A scratch descriptor roots newly allocated expression results before operands are released. MID$, LSET and RSET detach program literals and otherwise mutate existing string bytes. BasicDataCursor scans DATA declarations by guest byte position and commits after a complete READ. BasicFieldReader shares console and DATA fields, destination-sensitive numeric input and VAL prefix parsing. BasicPixelPacking serves GET/PUT and PAINT, with packed CGA or planar EGA scanlines. The graphics state handles sprite transfer geometry and raster operations, and the palette state handles validated array-driven assignments.

BasicExecutionStack holds ordered FOR, WHILE and subroutine frames, including matching NEXT-list positions and relocatable addresses. The same byte budget covers recursive expression evaluation, function arguments, saved parameter blocks and graphics macro checks. DEF FN stores a typed scalar record with the high-bit function name and a physical program pointer. Invocation resolves the current stored formula, evaluates and coerces arguments in caller scope, builds the new parameter table and saves the previous one in guest stack bytes. BasicParameterStorage exposes active local descriptors to variable lookup and includes active, building and saved string descriptors in collection. Program-literal and temporary provenance allows a returned string to survive restoration of its caller.

BasicErrorState keeps the configured handler, numbered registers and active fault together. The fault records the reported line separately from the saved statement, so a DATA error can identify its declaration while RESUME retries READ. Inline IF dispatch retains the original statement boundary. Session lifecycle methods save continuation on stored errors, STOP, END and interruption, preserve suspended state during direct inspection and relocate the active fault and handlers together with control frames. Transient expression and parameter reservations unwind before trapping, and actual memory exhaustion clears the persistent stack. Numeric diagnostics consult the same configured handler. CLEAR and program transitions reset the language state and saved continuation.

BasicGuestMemory translates segment and offset addresses into the BASIC data segment, shared adapter storage, derived BIOS video fields, ROM glyph data or conventional guest RAM. BasicSession.Memory checks protected-program restrictions and coordinates memory commands. Program and variable-table indexes are validated after raw writes, and BasicProgramRelocation maps retained execution positions to surviving byte boundaries. BasicMemoryImage validates FD headers, payload length and terminators and uses the same atomic disk writer as the program codec. Phase 6 will connect file descriptors and buffers to the guest-storage and allocation services.

The output formatter works with an output device's column, width and text writes. Screen output uses BasicTextTerminal. Printer output uses per-session virtual LPT1–LPT3 state with a default in-memory spool and an optional caller-provided byte stream. PRINT USING scans format fields as values are evaluated and uses BasicDecimalOutput for staged MBF digit extraction in fixed and scientific formats. Printer controls are dispatched on the interpreter thread, so screen copies and echo share the same video state and printer device. The host command-line option `--printer` explicitly appends LPT1 output to a chosen CP437 spool file. Phase 6 will connect these interfaces to open BASIC data files.

BasicDosFileSystem resolves native and DOS-style paths with per-session drive roots and current directories. BasicFileTable owns the numbered files and reserves slot zero for program and memory-image operations. BasicDataFile maps each slot to its guest header and buffers. BasicDiskHandle multiplexes compatible input/random opens on an exclusive host lease and uses Windows file-sharing flags for explicit share modes. The program and memory-image codecs operate on byte arrays through this shared file service, with atomic disk replacement for program saves. BasicSession disposal closes all numbered files, and both hosts own its lifetime.
