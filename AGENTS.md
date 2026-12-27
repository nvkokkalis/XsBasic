# XsBasic agent guidance

## Goal and references

Target GW-BASIC 3.23 behavior, including the native Windows text/graphics terminal and all three BASIC program formats. Read [GOALS.md](GOALS.md), [PLANS.md](PLANS.md), the [architecture](docs/architecture.md), [compatibility checklist](docs/roadmap.md) and [reference index](docs/references.md). Consult the original Microsoft assembly and manuals in the Git-ignored legacy directory when investigating semantics. PC-BASIC documentation describes compatibility behavior and differences. Record the evidence for subtle quirks in regression tests.

## X# development

- Use SDK-style projects, X# 3.1 Core dialect and .NET 10. Preserve the compiler settings in Directory.Build.props.
- Apply the X# skill when available. Use uppercase language keywords, explicit visibility, matching END blocks, assignment with :=, comparison with == and object construction with TypeName{arguments}.
- Use typed .NET collections and values, zero-based internal arrays, explicit BASIC type conversions and invariant numeric parsing.
- Account for X# case-insensitive identifiers, keyword escaping with @@ and trailing semicolon line continuations.
- Keep interpreter state per session. Use a line number and token position for control flow. Keep terminal and file-format concerns behind the core interfaces.
- Keep original reference files intact under legacy/. Use relative paths and rg --no-ignore for searches there.

## Verification

Build the actual X# projects, run xUnit compatibility tests and verify console behavior. Track confirmed behavior and known differences in the roadmap. Consult PLANS.md for current build and test status. Document precise failures and distinguish compilation from runtime verification. Use [the acceptance runner](tests/Verify-Compatibility.ps1) for integrated Debug/Release and both-executable verification. Update the [form inventory](docs/compatibility-forms.json) with reference evidence and test methods. Keep questions requiring authentic hardware or an executable in the [comparison backlog](docs/authentic-comparison.md).

## Goals, plans and implementation steps

- GOALS.md defines the milestone contract and acceptance scope. Update it when the user changes the intended goal.
- PLANS.md is the living implementation sequence. Read it before work, assess actual repository state, select the relevant task and refine or reorder tasks as findings warrant.
- Maintain implementation progress, blockers, verification evidence and the next actionable task. Update the compatibility checklist and architecture when relevant.
- Treat clean structure and incremental refactoring as ongoing work. Preserve tested behavior while improving cohesion, readability and testability.
- Once an independently testable implementation step is complete, build and test it, review the diff, update the plan and related documentation, stage the step's changes and create a descriptive local Git commit. Keep unfinished or failing steps open.
