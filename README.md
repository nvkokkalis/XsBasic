# XsBasic

XsBasic is an X# implementation targeting GW-BASIC 3.23 compatibility. The first milestone targets complete standard GW-BASIC 3.23 language, text/graphics and ASCII, tokenized and protected BASIC program compatibility, within the scope defined in GOALS.md.

## Development status

Early runnable interpreter. Direct arithmetic, numbered lines, basic assignment, branches/subroutines, FOR/NEXT, WHILE/WEND and conditional execution, arrays and DATA/READ/RESTORE, LIST/NEW/RUN and ASCII program load/save have initial implementation and 85 tests pass. Full numeric and language compatibility remain in progress. See [PLANS.md](PLANS.md) for current status and remaining work.

## Prerequisites and development

Use X# 3.1, the .NET 10 SDK and the Core dialect. Build and test with the installed X# imports:

```powershell
$xsImports = Join-Path $env:USERPROFILE 'AppData/Local/Microsoft/MSBuild'
dotnet build XsBasic.sln "-p:MSBuildUserExtensionsPath=$xsImports" -m:1 -p:UseSharedCompilation=false
dotnet run --project src/XsBasic.Cli/XsBasic.Cli.xsproj --no-build
dotnet test XsBasic.sln "-p:MSBuildUserExtensionsPath=$xsImports" -m:1 --no-build --no-restore
```

## Project layout

- `src/XsBasic.Core` — language engine
- `src/XsBasic.Cli` — interactive console
- `tests/XsBasic.Tests` — compatibility tests
- `docs` — project documentation
- `legacy` — local historical source and manuals, ignored by Git

## Documentation

- [Milestone goals](GOALS.md)
- [Living implementation plan](PLANS.md)
- [Architecture](docs/architecture.md)
- [Compatibility checklist](docs/roadmap.md)
- [Historical references and offline lookup](docs/references.md)
- [Development guidance for agents](AGENTS.md)
