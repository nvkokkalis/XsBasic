# XsBasic

XsBasic is an X# implementation targeting GW-BASIC 3.23 compatibility. The first milestone targets complete standard GW-BASIC 3.23 language, text/graphics and ASCII, tokenized and protected BASIC program compatibility, within the scope defined in GOALS.md.

## Development status

Runnable interpreter with CLI and native Windows Forms hosts. Direct arithmetic, numbered lines, variables, arrays, control flow, DATA/READ/RESTORE, LIST/NEW/RUN and ASCII program load/save have initial implementations. The desktop displays SCREEN 0 pages using a CP437 bitmap font and accepts command and program input. The renderer also supports indexed-pixel snapshots for the upcoming graphics modes. All 101 tests pass. See [PLANS.md](PLANS.md) for current status and remaining compatibility work.

## Prerequisites and development

Use X# 3.1, the .NET 10 SDK and the Core dialect. The desktop application and presentation tests require Windows and the .NET 10 Desktop Runtime. Build and test with the installed X# imports.

```powershell
$xsImports = Join-Path $env:USERPROFILE 'AppData/Local/Microsoft/MSBuild'
dotnet build XsBasic.sln "-p:MSBuildUserExtensionsPath=$xsImports" -m:1 -p:UseSharedCompilation=false
dotnet test XsBasic.sln "-p:MSBuildUserExtensionsPath=$xsImports" -m:1 --no-build --no-restore
```

### Run the interpreter

After building the solution, open the desktop terminal or the CLI from the repository root.

```powershell
.\src\XsBasic.Desktop\bin\Debug\net10.0-windows\XsBasic.Desktop.exe
.\src\XsBasic.Cli\bin\Debug\net10.0\XsBasic.Cli.exe
```

Enter BASIC commands or numbered program lines in the desktop window. Use Enter to submit, Backspace to correct the current input, Ctrl+Break or Ctrl+C to interrupt execution, and SYSTEM to exit. You can also pass an ASCII BAS path when launching either executable. The desktop runs it and returns to the interactive prompt when the program finishes. The CLI runs the file and exits with a success or error status.

```powershell
.\src\XsBasic.Desktop\bin\Debug\net10.0-windows\XsBasic.Desktop.exe .\program.bas
.\src\XsBasic.Cli\bin\Debug\net10.0\XsBasic.Cli.exe .\program.bas
```

The current desktop implements the initial 40- and 80-column EGA text display. Graphics commands, the full GW-BASIC screen editor, keyboard macros and the binary BAS formats remain part of the milestone.

## Project layout

- `src/XsBasic.Core` — language engine
- `src/XsBasic.Cli` — interactive console
- `src/XsBasic.Desktop` — native Windows Forms terminal
- `tests/XsBasic.Tests` — compatibility tests
- `tests/XsBasic.Desktop.Tests` — Windows Forms presentation tests
- `docs` — project documentation
- `legacy` — local historical source and manuals, ignored by Git

## Documentation

- [Milestone goals](GOALS.md)
- [Living implementation plan](PLANS.md)
- [Architecture](docs/architecture.md)
- [Compatibility checklist](docs/roadmap.md)
- [Historical references and offline lookup](docs/references.md)
- [Development guidance for agents](AGENTS.md)
