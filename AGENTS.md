# XsBasic agent guidance

## Project direction and references

Target standard IBM-compatible GW-BASIC 3.23 behavior, including the native Windows text/graphics terminal and all three BASIC program formats. Read the [README](README.md), [architecture](docs/architecture.md), [compatibility checklist](docs/roadmap.md) and [reference index](docs/references.md). Consult the original Microsoft assembly and manuals in the Git-ignored legacy directory when investigating semantics. PC-BASIC documentation describes compatibility behavior and differences. Record the evidence for subtle quirks in regression tests.

## X# development

- Use SDK-style projects, X# 3.1 Core dialect and .NET 10. Preserve the compiler settings in Directory.Build.props.
- Apply the `xsharp` and `xsharp-review` skills from [X# Agent Skills](https://github.com/nvkokkalis/XSharpSkills) when available. Use uppercase language keywords, explicit visibility, matching END blocks, assignment with :=, comparison with == and object construction with TypeName{arguments}.
- Use typed .NET collections and values, zero-based internal arrays, explicit BASIC type conversions and invariant numeric parsing.
- Account for X# case-insensitive identifiers, keyword escaping with @@ and trailing semicolon line continuations.
- Keep interpreter state per session. Use a line number and token position for control flow. Keep terminal and file-format concerns behind the core interfaces.
- Keep original reference files intact under legacy/. Use relative paths and rg --no-ignore for searches there.

## Verification

Build the actual X# projects, run xUnit compatibility tests and verify console behavior. Record confirmed behavior, known differences and current verification results in the roadmap. Document precise failures and distinguish compilation from runtime verification. Use [the acceptance runner](tests/Verify-Compatibility.ps1) for integrated Debug/Release and both-executable verification. Update the [form inventory](docs/compatibility-forms.json) when compatibility behavior changes. Keep questions requiring authentic hardware or an executable in the [comparison backlog](docs/authentic-comparison.md). Run [the CPU corpus](tests/Verify-Cpu.ps1) for machine-code changes and release verification.

## Maintenance and releases

- Update the compatibility checklist and architecture when behavior, scope or design changes. Keep the README, changelog and release instructions current.
- Keep the release version and product metadata in Directory.Build.props. Both hosts derive their version display from the shared core assembly.
- Follow the [release instructions](docs/releasing.md) for verification and packaging. Preserve all [third-party notices](THIRD-PARTY-NOTICES.md) in distributable packages.
- Treat clean structure and incremental refactoring as ongoing work. Preserve tested behavior while improving cohesion, readability and testability.
- Once an independently testable implementation step is complete, build and test it, review the diff, update related documentation, stage the step's changes and create a descriptive local Git commit. Keep unfinished or failing steps open.
