# XsBasic agent guidance

## Goal and references

Target GW-BASIC 3.23 behavior, starting with the interactive text console. Read the [architecture](docs/architecture.md), [roadmap](docs/roadmap.md) and [reference index](docs/references.md). Consult the original Microsoft assembly and manuals in the Git-ignored legacy directory when investigating semantics. PC-BASIC documentation describes compatibility behavior and differences. Record the evidence for subtle quirks in regression tests.

## X# development

- Use SDK-style projects, X# 3.1 Core dialect and .NET 10. Preserve the compiler settings in Directory.Build.props.
- Apply the X# skill when available. Use uppercase language keywords, explicit visibility, matching END blocks, assignment with :=, comparison with == and object construction with TypeName{arguments}.
- Use typed .NET collections and values, zero-based internal arrays, explicit BASIC type conversions and invariant numeric parsing.
- Account for X# case-insensitive identifiers, keyword escaping with @@ and trailing semicolon line continuations.
- Keep interpreter state per session. Use a line number and token position for control flow. Keep terminal and file-format concerns behind the core interfaces.
- Keep original reference files intact under legacy/. Use relative paths and rg --no-ignore for searches there.

## Verification

Build the actual X# projects, run xUnit compatibility tests and verify console behavior. Track confirmed behavior and known differences in the roadmap. The current scaffold has unresolved MSBuild and solution integration issues. Document precise failures and distinguish compilation from runtime verification.
