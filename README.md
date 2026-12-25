# XsBasic

XsBasic is an X# implementation targeting GW-BASIC 3.23 compatibility. The first milestone is an interactive console supporting numbered programs, direct commands and plain-text BASIC files.

## Development status

Early scaffold. The lexer, expression parser and variable storage are preliminary and unverified. The console and test projects still contain template code. See [roadmap](docs/roadmap.md) for the remaining work and current build blockers.

## Prerequisites and development

Use X# 3.1, the .NET 10 SDK and the Core dialect. Once project integration is complete, build and run with:

```powershell
dotnet build src/XsBasic.Core/XsBasic.Core.xsproj
dotnet run --project src/XsBasic.Cli/XsBasic.Cli.xsproj
dotnet test tests/XsBasic.Tests/XsBasic.Tests.xsproj
```

## Project layout

- `src/XsBasic.Core` — language engine
- `src/XsBasic.Cli` — interactive console
- `tests/XsBasic.Tests` — compatibility tests
- `docs` — project documentation
- `legacy` — local historical source and manuals, ignored by Git

## Documentation

- [Architecture](docs/architecture.md)
- [Roadmap and compatibility status](docs/roadmap.md)
- [Historical references and offline lookup](docs/references.md)
- [Development guidance for agents](AGENTS.md)
