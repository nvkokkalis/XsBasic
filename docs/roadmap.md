# Roadmap and compatibility status

## Foundation

- Resolve the X# MSBuild integration failure (MSB4057, missing CreateManifestResourceNames target).
- Populate the solution with the X# projects. The previous dotnet sln add attempt reported an unknown project type.
- Align the test template with .NET 10, configure xUnit dependencies and replace template tests.
- Verify the preliminary lexer, expression parser and typed variable storage. Console execution is still a template.

## First milestone

All items below are planned and require compatibility verification.

| Stage | Features |
|---|---|
| Direct commands | PRINT, ?, arithmetic expressions |
| Program editing | Numbered lines, replacement, deletion, LIST, NEW, RUN |
| Variables | LET, implicit assignment, %, !, #, $, CLEAR |
| Control flow | GOTO, IF...THEN...ELSE, FOR...NEXT, GOSUB, RETURN, END, STOP |
| Input | INPUT, REM, apostrophe comments |
| Files | LOAD, SAVE "file",A, RUN "file", CLI file execution |
| Console | SYSTEM, cancellation using Ctrl+C |

Acceptance program:

```basic
10 FOR I%=1 TO 5
20 PRINT I%;I%*I%
30 NEXT I%
40 END
RUN
```

Expected results are five rows containing 1 and 1, 2 and 4, 3 and 9, 4 and 16, 5 and 25, followed by Ok.

## Later milestones

1. Original tokenized BAS load/save.
2. Arrays, DIM, DATA, READ, RESTORE and built-in functions.
3. Exact MBF arithmetic and error handling.
4. Advanced editing and file operations.
5. Text-screen commands, graphics, sound and emulated devices.

Use xUnit compatibility tests for precedence, conversions, line editing, control flow, errors and file round trips. Mark features verified only after the relevant tests pass.
