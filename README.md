# XsBasic

**Release 1.0.0** · A GW-BASIC 3.23 interpreter written in X# 3.1 on .NET 10.

XsBasic started with a slightly unreasonable experiment. How far could X# development with AI agents go in just a few days?

GW-BASIC 3.23 seemed like a fun challenge. Armed with old manuals, original source code, plenty of tests and human guidance, the agents got to work. A few days later, the 1980s were alive and well on Windows, complete with graphics, Greek code pages and even an 8086 emulator. A fairly productive trip back in time!

The agents had a little help from the X# Agent Skills collection. The `xsharp` skill guided language, project and .NET development, and `xsharp-review` helped catch subtle X#-specific bugs. The skills are available in the [X# Agent Skills repository](https://github.com/nvkokkalis/XSharpSkills).

![XsBasic 1.0.0 displaying the original EGA graphics showcase](docs/images/xsbasic-1.0.png)

## Features

- Native Windows text and graphics terminal and a console interpreter for interactive use, scripts and headless execution.
- GW-BASIC language semantics, historical MBF arithmetic, program editing, data files, DOS services and error handling.
- Automatic recognition of ASCII, tokenized and protected BASIC programs.
- MDA, CGA and EGA display profiles with palettes, sprites, and direct display-memory and port access through `PEEK`, `POKE`, `INP` and `OUT`.
- 57 built-in single-byte code pages, including six Greek encodings, localized bitmap fonts and custom mapping files.
- A native source editor with syntax highlighting, file operations and Apply/Run.
- A managed 8086/8088 instruction interpreter for `CALL`, `CALLS` and `USR`, sharing BASIC memory, display, ports and implemented BIOS/DOS services.
- Modeled PC speaker, communications, printer, joystick and light pen devices, with BASIC event trapping.

## Getting started

### Download and run

Download a Windows x64 ZIP from the repository's [Releases page](../../releases).

- `XsBasic-1.0.0-win-x64-self-contained.zip` includes the .NET runtime.
- `XsBasic-1.0.0-win-x64-framework-dependent.zip` is a smaller download for computers with the [.NET 10 Desktop Runtime](https://dotnet.microsoft.com/en-us/download/dotnet/10.0) installed.

Extract the ZIP to a folder. Double-click `Desktop\XsBasic.Desktop.exe` to start the native terminal, or open a PowerShell prompt in the extracted folder.

```powershell
.\Desktop\XsBasic.Desktop.exe
.\CLI\XsBasic.Cli.exe
.\CLI\XsBasic.Cli.exe --version
```

At the BASIC prompt, enter a short program, then run it.

```basic
10 PRINT "HELLO FROM XSBASIC!"
20 FOR I=1 TO 5:PRINT I;I*I:NEXT I
RUN
```

Use `LIST` to inspect your program, `SAVE "HELLO",A` to save it as ASCII BASIC, and `SYSTEM` to exit. In the desktop terminal, click **Edit Source...** or press Ctrl+Shift+E to edit the entire program in a separate source editor.

### Run an existing program

Both hosts automatically recognize ASCII, tokenized and protected BAS files. Pass the file path at startup, or use `LOAD` and `RUN` at the BASIC prompt. The desktop returns to the interactive prompt when a program finishes. The CLI exits with a success or error status.

```powershell
.\Desktop\XsBasic.Desktop.exe .\program.bas
.\CLI\XsBasic.Cli.exe .\program.bas
.\Desktop\XsBasic.Desktop.exe .\examples\SHOWCASE.BAS
```

The last command runs the original [EGA graphics showcase](examples/SHOWCASE.BAS) shown in the screenshot. Press a key when the drawing is complete to return to BASIC.

### Build from source

Install X# 3.1, the .NET 10 SDK and the Windows desktop runtime. From the repository root, build the SDK-style solution using the installed X# imports.

```powershell
$xsImports = Join-Path $env:USERPROFILE 'AppData/Local/Microsoft/MSBuild'
dotnet build XsBasic.sln -c Release "-p:MSBuildUserExtensionsPath=$xsImports" -m:1 -p:UseSharedCompilation=false
.\src\XsBasic.Desktop\bin\Release\net10.0-windows\XsBasic.Desktop.exe
.\src\XsBasic.Cli\bin\Release\net10.0\XsBasic.Cli.exe
```

## Using XsBasic

The command examples below assume the extracted release folder. The source-built executables accept the same arguments.

### Terminal controls

Use arrow keys, Home, End, Insert, Delete and Backspace to edit logical screen lines. Use Ctrl+Enter to continue the logical line, and Tab in insert mode to insert blanks through the next tab stop. Enter submits the logical line under the cursor. `EDIT 100` edits a stored line, `KEY ON` displays the function-key shortcuts, and `KEY LIST` lists their definitions. The CLI's physical console editor also supports continued line bodies and prefilled multi-line EDIT. Use Pause to suspend execution, Ctrl+Break or Ctrl+C to interrupt it, and `SYSTEM` to exit. Pass `/D` or `--double` to either host to enable double-precision transcendental functions and exponentiation. The default uses the original single-precision routines.

Hold Alt and enter a decimal code from the selected code page on the numeric keypad, then release Alt to enter the character. For example, Alt+130 enters é with the default CP437, and Alt+128 enters Α with CP737. Both Windows hosts support Ctrl+NumLock for pause, Ctrl+PrintScreen to toggle printer echo and Shift+PrintScreen to copy the visible screen to the virtual printer.

### International code pages

Both hosts accept `--codepage <id-or-name>` (also `--codepage=<id-or-name>`). The default is CP437. The interpreter supports 57 built-in ASCII-compatible single-byte encodings, including DOS, Windows, ISO, KOI8 and Macintosh code pages.

| Greek code page | Encoding |
|---|---|
| 737 (`437G`) | MS-DOS Greek |
| 851 | IBM DOS Greek 1 |
| 869 | DOS Greek 2 |
| 1253 | Windows Greek |
| 28597 (`ELOT-928`) | Legacy ISO-8859-7 mapping supplied by .NET |
| 10006 | Macintosh Greek |

Use the shared catalog to discover all supported identifiers, encoding names and aliases. The CLI writes the list to stdout, and the desktop displays a scrollable native dialog.

```powershell
.\CLI\XsBasic.Cli.exe --list-codepages
.\Desktop\XsBasic.Desktop.exe --list-codepages
.\CLI\XsBasic.Cli.exe --codepage 737 .\greek.bas
.\Desktop\XsBasic.Desktop.exe --codepage 869
```

For a custom single-byte encoding, use `--codepage-file mapping.ucp`. The mapping is a text file with entries such as `80:0391` and `81:03B1` (a two-digit hexadecimal byte and a four-digit, non-surrogate BMP Unicode value). Blank lines and `#` comments are accepted. ASCII bytes are implicit and standard IBM control glyph entries are accepted. U+E080 through U+E0FF are reserved for preserving the identities of unmapped and noncanonical duplicate bytes in strings and files.

The selected page applies to BAS program literals, `LIST`, strings, data files, virtual printers, communications, DOS filenames and redirected CLI input/output. Unicode keyboard input maps to the page's guest bytes. Native text and graphics use localized IBM-style bitmap glyphs with a Unicode raster fallback. The page remains fixed for the session, and all BAS formats retain their historical byte layout. Choose the code page that matches the original program or data file. Multibyte encodings and bidirectional shaping require a separate extension.

### Program files and editing

`LOAD` and `RUN` recognize all three program formats automatically. `SAVE` writes the selected historical format, with a default `.BAS` extension for filenames without one.

| Command | Behavior |
|---|---|
| `SAVE "DEMO"` | Tokenized program (`FF`) |
| `SAVE "DEMO",A` | Text program in the selected code page with DOS line endings |
| `SAVE "DEMO",P` | Protected program (`FE`) |
| `LOAD "DEMO"` | Replace the current program |
| `LOAD "DEMO",R` or `RUN "DEMO",R` | Load and immediately execute while retaining open data files |
| `MERGE "DEMO"` | Overlay an ASCII program |
| `CHAIN "DEMO"` / `CHAIN MERGE "DEMO",,ALL` | Transfer selected variables or all variables and run the replacement or overlay program |
| `LIST 10-100,"DEMO"` | Write the selected lines to an ASCII file |
| `RENUM 100,,10` | Renumber the program and its line references |

Use `AUTO 10,10` to enter consecutive numbered lines. An asterisk marks an existing line, which can be preserved by pressing Enter without adding text. Ctrl+C or Ctrl+Break exits automatic entry. `DELETE`, `EDIT .`, `LLIST`, `TRON` and `TROFF` provide program management and debugging. Loaded protected programs can run and be saved in protected format. Their source listing, source editing and unprotected saves are restricted.

### Desktop source editor

At the ordinary BASIC prompt, click **Edit Source...** or press Ctrl+Shift+E to open the complete current program in a separate code editor. This includes unsaved numbered lines entered in the terminal.

The editor in the current source tree is implemented in X# with its own managed text buffer, custom Windows Forms control, syntax highlighting, line numbers, Unicode clipboard editing, undo and redo. Use Ctrl+F to find text, Ctrl+H to replace text, and Ctrl+G to go to a BASIC line number. Ctrl+N, Ctrl+O, Ctrl+S and Ctrl+Shift+S provide New, Open, Save and Save As for editable ASCII and tokenized BASIC files. The initial Save of the current in-memory program prompts for a filename and format.

![The X# source editor displaying syntax-highlighted BASIC with line numbers](docs/images/xsbasic-source-editor.png)

Click **Apply** to install the complete edited program, or **Run (F5)** to install and execute it in the terminal. Changed programs follow the ordinary LOAD state transition. Applying identical stored tokens preserves an existing continuation and open files. Cancel returns to the previous prompt and program. Saving a file and applying it to the interpreter are independent actions.

The editor uses the session's selected code page, including Greek and custom mappings. An escape such as `␛0A` represents a guest byte within a logical source line. Unchanged rows preserve their exact stored tokens. ASCII saves use the historical canonical listing, with a prompt if converting from stored tokens changes their bytes. Tokenized saves preserve the exact records. Protected programs retain their source access restrictions.

Both application projects in the current source tree use X# and .NET 10 without third-party NuGet package dependencies. The [changelog](CHANGELOG.md) distinguishes development changes from the published release.

The ordinary automated suite can run with a restricted clipboard. To additionally exercise native clipboard copy and paste on an interactive Windows desktop, set `XSBASIC_VERIFY_CLIPBOARD=1` for the focused `NativeControlStylesLocalizedSourceAndSupportsSearchNavigationAndUndo` test. The probe uses generated text and restores the preceding clipboard data.

### Printer and adapter selection

`LPRINT`, `LLIST` and `LPOS` use a virtual printer. Supply `--printer` to append LPT1 output in the selected code page to an explicit spool file.

```powershell
.\Desktop\XsBasic.Desktop.exe .\program.bas --printer .\output.prn
.\CLI\XsBasic.Cli.exe .\program.bas --printer .\output.prn
```

Both hosts accept `--video` to select the adapter profile. The desktop displays the resulting raster and the CLI executes the same graphics commands headlessly with text output.

Use `--max-files 3` or `/F:3` to configure the number of BASIC file slots and `--max-reclen 128` or `/S:128` to configure the maximum record length. Both hosts reserve the static file workspace at startup, and `/I` is accepted for compatibility. The configured workspace determines the program origin, available memory and file-number `VARPTR` addresses. `/M:32768` or `--max-memory 32768` limits the guest data segment. The optional paragraph limit in `/M:32768,4096` or `/M:,2048` also bounds available BASIC memory. CLEAR can change its memory and stack sizes within the startup ceiling.

Startup accepts existing native program paths and resolves DOS paths using the configured drive mounts. The `.BAS` extension is optional.

Both hosts accept `--mount A=C:\data` (repeat for additional drives) and `--drive A` to select the initial DOS drive. Native Windows drives are available by default. BASIC paths use the session's drive mapping and DOS filename lookup. `OPEN`, `CLOSE` and `RESET` manage numbered files with historical access and sharing modes. Sequential and append files support `PRINT#`, `WRITE#`, `INPUT#`, `LINE INPUT#`, `INPUT$`, `WIDTH #`, `EOF`, `LOC` and `LOF`, including bytes in the selected code page and DOS end markers. Screen, keyboard, printer, raw console and null devices are available as numbered files.

Random-access files support `FIELD`, `GET`, `PUT`, `LOCK` and `UNLOCK`. FIELD variables map the guest record buffer directly and use ordinary `LSET`, `RSET` and `MID$` assignments. Record bytes and file-number pointers are visible through `PEEK`, `POKE` and `VARPTR(#n)`.

Both hosts accept `--com1 loopback` and `--com2 loopback` for virtual communications. Use `--com1 port:COM3` to explicitly map the first BASIC communications unit to a Windows serial port. `/C:256` or `--serial-buffer-size 256` configures the receive capacity, and `/C:0` disables communications. `OPEN "COM1:9600,N,8,1,BIN" AS #1` uses the ordinary numbered-file syntax. Communications GET/PUT transfer byte counts through FIELD buffers, while PRINT# and INPUT$ access the serial stream. A full receive buffer raises error 69 on the next BASIC read, and retrying can consume the retained bytes. Unconfigured ports report Device Unavailable.

`FILES`, `CHDIR`, `MKDIR`, `RMDIR`, `NAME` and `KILL` operate on the session's DOS drives. `ENVIRON` and `ENVIRON$` manage the session environment, and `EXTERR`, `ERDEV` and `ERDEV$` expose modeled DOS and device errors.

DOS filenames use the selected code page's bytes and 8.3 wildcard fields. `?` matches a position, including space padding, and `*` matches the remaining positions in its name or extension field. For example, `A?.DAT` matches `A.DAT` and `AB.DAT`. `KILL` checks all matched files for open BASIC handles before deleting them. As in the original command ordering, a successful `KILL` or `NAME` can change the filesystem and then report a syntax error for trailing text.

Both hosts accept `--shell "$env:ComSpec"` to enable `SHELL` using the Windows command interpreter. `SHELL "command"` executes a command and returns to BASIC. `SHELL` opens an interactive subshell, and `EXIT` returns to BASIC. The child uses the session's working directory and environment and runs with the host's filesystem access. Child output uses BASIC standard output, including CLI redirection, and Ctrl+Break cancels the running child. With redirected BASIC input, one-shot commands preserve the BASIC input stream. Use command-level input redirection for the child, or interactive `SHELL` to supply subshell commands from the stream. The default configuration leaves `SHELL` disabled.

The CLI supports standard input and output redirection in the selected code page and append through the host shell. Redirected output has its own output column and unlimited width. `EOF(0)` tests redirected input without consuming the next character, and Ctrl+Z marks its logical end. Physical exhaustion during program input or a blocking read past the logical end exits the CLI with status 1 and closes open files. An untrapped Ctrl+Break with redirected stdout also exits. Explicit `KYBD:` and `SCRN:` files use the attached Windows console when available, or independent guest keyboard and video state otherwise. Diagnostics reach both stdout and the screen.

`BEEP`, `SOUND` and `PLAY` use the modeled single-voice PC speaker and its background queue. Use `--sound auto`, `--sound on` or `--sound off` in either host. Auto enables Windows PCM playback in the desktop and an interactive CLI, with silent timing for redirected scripts. `PLAY(n)` reports background queue state independently of the audio output device.

Use the right mouse button inside the desktop terminal to operate the light pen after `PEN ON`. `PEN(n)` reports current and latched positions in the BASIC screen geometry. Both hosts accept `--joysticks` to sample Windows game controllers through `STICK` and `STRIG`. The default virtual joystick state is centered with released triggers.

`ON KEY`, `ON COM`, `ON TIMER`, `ON PLAY`, `ON PEN` and `ON STRIG` register event subroutines. Their corresponding ON/OFF/STOP commands control dispatch at stored statement boundaries. `KEY 15` through `KEY 20` define two-byte modifier/scan-code traps, including Ctrl+Break. Configured key handlers take precedence over function-key macros during program execution. RETURN resumes the interrupted statement.

| Profile | SCREEN modes |
|---|---|
| `ega` (default, 64/128/256 KiB) | 0, 1, 2, 7, 8, 9 |
| `ega-mono` (64/128/256 KiB) | 0, 10 (128 KiB or more) |
| `cga` | 0, 1, 2 |
| `mda` | 0 |

Use `--video-memory 64`, `--video-memory 128` or `--video-memory 256` with either EGA profile. The default is 256 KiB. Available graphics pages and SCREEN 9 colors follow the selected capacity.

The graphics subsystem supports active/visible pages, PALETTE and PALETTE USING, COLOR, PCOPY, WIDTH, graphical text, PSET/PRESET/POINT, LINE, VIEW, WINDOW, PMAP, CIRCLE, PAINT, DRAW and graphics GET/PUT. Try entering the following lines in the desktop's default EGA profile.

```basic
SCREEN 9:KEY OFF
LINE (50,50)-(590,300),14,B
CIRCLE (320,175),90,10
PAINT (320,175),2,10
PALETTE 2,42
```

The guest data and display memory supports `DEF SEG`, `PEEK`, `POKE`, `VARPTR`, `VARPTR$`, `FRE`, `CLEAR`, `BLOAD` and `BSAVE`. `INP`, `OUT` and `WAIT` access the modeled video ports and peripheral registers, including the keyboard at 60h, programmable counters and speaker at 40h–43h and 61h–62h, game port at 201h, COM registers and LPT data/status/control registers. BIOS keyboard and clock fields share session state with BASIC services. The writable BIOS configuration and video-data bytes expose the installed devices, modeled 640 KiB conventional memory and video state. UART data accesses share an open communications file, and parallel strobe writes reach the virtual printer. The language core supports ordinary `MID$` assignment, `LSET` and `RSET`, `DEF FN`, `ON ERROR`, `RESUME`, `STOP` and `CONT`. Authentic timing and historical compatibility checks are tracked in the [comparison backlog](docs/authentic-comparison.md).

### 8086/8088 machine-code subroutines

`CALL`, `CALLS`, `DEF USR` and `USR` execute real-mode 8086/8088 instruction bytes using a managed X# processor. Machine code shares BASIC's live variable, string, array, conventional and video memory, and the same I/O port bus. A routine can be installed using `POKE`, `BLOAD` or BASIC's reserved memory. For example, the bytes below implement an integer USR function that adds five to the argument in its accumulator and returns to BASIC.

```basic
10 DEF SEG=&H5000
20 POKE 256,&H83:POKE 257,&H07:POKE 258,5:POKE 259,&HCB
30 DEF USR=256
40 PRINT USR(7)
```

The program prints 12. CALL passes the offsets of its argument variables on the guest stack, and CALLS passes their segment/offset pairs. Subroutines restore DS, ES, SS and SP and use a far return that removes the parameter words. USR uses the GW-BASIC type flag, accumulator and string descriptor conventions. The active DEF SEG at the time of invocation supplies the code segment.

Both hosts enable machine code by default. Use `--machine-instruction-limit 10000000` to configure the per-call work limit. A limit of zero allows unlimited execution with Ctrl+Break and cancellation still available. Instruction prefixes, repeated string elements and firmware calls participate in the work limit. Unsupported operations and invalid returns report normal BASIC errors with a machine-code diagnostic address.

Run `tests/Measure-Cpu.ps1` to measure Release processor and BASIC machine-code throughput, including direct video transfers. Use `-OutputPath` to save a JSON result and `-BaselinePath` to compare a later run. The benchmark warms up the managed interpreter and checks the guest results for every measured workload.

The guest interrupt vector table is writable through ordinary memory accesses and DOS vector functions. A guest handler can use IRET or chain to the original synthetic firmware entry. The following services use the installed XsBasic devices.

| Interrupt | Functions |
|---|---|
| 10h | AH=00h–03h, 05h–0Fh, 10h/AL=00h–03h (supported adapter modes, cursor, scroll, characters, pixels and EGA palette) |
| 11h, 12h | Equipment and conventional memory |
| 16h | AH=00h–02h (keyboard word, nonconsuming check and modifier flags) |
| 17h | AH=00h–02h (virtual printer write, initialize and status) |
| 1Ah | AH=00h–01h (guest BIOS ticks and midnight flag) |
| 21h | AH=01h–0Ch, 0Eh, 19h, 25h, 2Ah–2Dh, 30h, 35h, 3Ch–40h, 42h and 59h (console, drive, clock, vectors, DOS 3.30 version, raw file handles and extended errors) |

DOS file handles use the configured drive mappings, selected code page, BASIC disk leases and binary I/O. Their lifetime belongs to the session. The firmware entry addresses and accumulator storage are modeled locations. Cycle-exact prefetch, asynchronous hardware interrupts, 8087 instructions executed by a coprocessor and external DOS program loading require additional emulation.

The regular xUnit tests include 26,540 actual hardware-generated CPU cases. Use `tests/Verify-Cpu.ps1 -Download -Full` to validate the pinned full 8086 and 8088 core and supplemental corpora. The [fixture notices](tests/XsBasic.Tests/Fixtures/Cpu/README.md) identify their origin and versions.

## Compatibility and verification

XsBasic targets standard IBM-compatible GW-BASIC 3.23 with an EGA color profile and CP437 by default. All 339 standard syntax form groups have reference evidence and passing tests, covering 118 in-scope statements and 66 functions. The original source, manuals and PC-BASIC reference establish the compatibility baseline.

Version 1.0.0 builds in Debug and Release with zero warnings or errors and passes 973 xUnit tests in each configuration (928 Core and 45 desktop). The integrated acceptance suite passed 520 actual interpreter process runs. The full pinned 8086 and 8088 hardware corpus passed all 2,725,032 cases per configuration with zero failures or exclusions. The [coverage roadmap](docs/roadmap.md) records detailed verification, including the measured 2.18× geometric-mean CPU throughput improvement.

Exact historical comparisons with a GW-BASIC 3.23 executable and physical hardware remain in the [comparison backlog](docs/authentic-comparison.md). PCjr, Tandy and other OEM variants, cycle-exact processor and device timing, and external DOS program loading are further emulation work.

Run the end-to-end [compatibility acceptance script](tests/Verify-Compatibility.ps1) to build and test in both configurations, generate FF and FE program files from the ASCII fixtures, reconcile headings against the local reference when present, and verify exact printer, data-file and redirected code-page bytes through both executables.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tests\Verify-Compatibility.ps1
```

Use `-Configuration Release` or `-Configuration Debug` to run a single configuration, and `-NoRestore` when the required NuGet packages are already restored. The runner uses isolated working directories and retains them on a failure for inspection. See [release instructions](docs/releasing.md) for the full verification, packaging and publishing procedure.

## Project layout

- `src/XsBasic.Core` — language engine
- `src/XsBasic.Cli` — interactive console
- `src/XsBasic.Desktop` — native Windows Forms terminal
- `tests/XsBasic.Tests` — compatibility tests
- `tests/XsBasic.Desktop.Tests` — Windows Forms presentation tests
- `examples` — runnable BASIC demonstrations
- `scripts` — release packaging
- `docs` — project documentation

## Documentation

- [Changelog](CHANGELOG.md)
- [Architecture](docs/architecture.md)
- [Compatibility checklist](docs/roadmap.md)
- [Authentic GW-BASIC comparison backlog](docs/authentic-comparison.md)
- [Historical references and offline lookup](docs/references.md)
- [Release instructions](docs/releasing.md)
- [Development guidance for agents](AGENTS.md)

## License

XsBasic's original code and documentation are released under the [MIT License](LICENSE), copyright © 2026 Nikos Kokkalis.

Bundled fonts, supplemental code-page tables, editor libraries and hardware test fixtures retain their respective licenses and attribution notices. See [third-party notices](THIRD-PARTY-NOTICES.md).
