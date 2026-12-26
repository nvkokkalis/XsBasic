# Compatibility coverage

[GOALS.md](../GOALS.md) defines scope. [PLANS.md](../PLANS.md) is the implementation roadmap. This checklist tracks language behavior; mark items verified only with reference evidence and passing tests. Current baseline: runnable direct and ASCII program slice, 85 tests pass. Coverage remains partial.

| Feature family | Required coverage | Status |
|---|---|---|
| Lexing | Keywords, identifiers, literals, comments, DATA, colon boundaries, line numbers and limits | Partial implementation and reference tests |
| Expressions | Precedence, types, comparisons, logical operations, MBF, exact formatting | MBF storage/core operations, precedence and initial free formatting tested; edge rounding pending |
| Variables | LET, DEFINT/DEFSNG/DEFDBL/DEFSTR, DIM, OPTION BASE, ERASE, SWAP, COMMON | Initial defaults, arrays, ERASE/SWAP tested; COMMON pending |
| String functions | ASC, CHR$, LEN, LEFT$, RIGHT$, MID$, INSTR, SPACE$, STRING$, STR$, VAL | Initial implementation and tests |
| Numeric functions | ABS, ATN, CDBL, CINT, COS, CSNG, EXP, FIX, HEX$, INT, LOG, OCT$, SGN, SIN, SQR, TAN, RND, RANDOMIZE | Core functions and RND sequence tested; RANDOMIZE edge cases and exact math algorithms pending |
| Numeric data | CVI, CVS, CVD, MKI$, MKS$, MKD$ | Implemented and tested with MBF byte fixtures |
| Data and functions | DATA, READ, RESTORE, DEF FN, FN | DATA/READ/RESTORE and DEF FN initial behavior tested |
| Execution | IF/THEN/ELSE, GOTO, GOSUB, RETURN, ON jumps, FOR/NEXT, WHILE/WEND, STOP, CONT, END | Initial IF, GOTO/GOSUB/RETURN, ON jumps, FOR/NEXT, WHILE/WEND, STOP/CONT and END tested; full edge behavior pending |
| Errors | ERROR, ON ERROR, ERR, ERL, RESUME, ERDEV, ERDEV$, EXTERR | Initial numbered errors/trap/resume tested; device errors and saturation pending |
| Editing | AUTO, DELETE, EDIT, LIST, LLIST, NEW, RUN, CLEAR, RENUM, TRON/TROFF, SYSTEM | Initial numbered-line editing, LIST/NEW/RUN/CLEAR/SYSTEM implemented; partial tests |
| Text output | PRINT, ?, PRINT USING, WRITE, TAB, SPC, CLS, COLOR, LOCATE, WIDTH, SCREEN 0, SCREEN function, POS, CSRLIN, VIEW PRINT, text PCOPY | PRINT comma zones, TAB/SPC and numeric comma spacing tested against GIO86.ASM; single-page virtual screen with CLS, LOCATE, COLOR, WIDTH, VIEW PRINT, POS, CSRLIN and SCREEN queries tested; renderer, pages and remaining formatting pending |
| Input | INPUT, LINE INPUT, INPUT$, INKEY$, KEY macros and events | Initial console INPUT and LINE INPUT prompts, retry and assignment tested; keyboard/editor and remaining functions pending |
| ASCII program files | LOAD, SAVE ,A, MERGE, CHAIN, RUN filename | Initial ASCII round trip tested; remaining forms planned |
| Data files | OPEN, CLOSE, RESET, EOF, LOC, LOF, FIELD, LSET, RSET, MID$ statement, GET/PUT, INPUT#, LINE INPUT#, PRINT#, WRITE#, LOCK, UNLOCK | Planned |
| DOS services | FILES, CHDIR, MKDIR, RMDIR, NAME, KILL, ENVIRON, ENVIRON$, SHELL service | Planned |
| Clock and events | DATE$, TIME$, TIMER, ON TIMER, ON KEY, ON COM, ON PLAY, ON PEN, ON STRIG, event switches | Planned |
| Devices | LPRINT, LLIST, LPOS, COM, PEN, STICK, STRIG, MOTOR, IOCTL, IOCTL$, device-specific WIDTH/GET/PUT | Planned; classify device-dependent variants |
| Sound | BEEP, SOUND, PLAY, PLAY function and events | Planned |
| Memory | FRE, DEF SEG, VARPTR, VARPTR$, PEEK, POKE, BLOAD, BSAVE, INP, OUT, WAIT | Planned |
| Machine code | CALL, CALLS, DEF USR, USR | Deferred per GOALS.md |
| Graphics | Graphical SCREEN/COLOR, CIRCLE, DRAW, LINE, PAINT, PALETTE, POINT, PMAP, PSET/PRESET, graphical GET/PUT, VIEW, WINDOW | Deferred per GOALS.md |
| Binary program files | Tokenized and protected LOAD/SAVE variants | Deferred per GOALS.md |

Inventory each statement/function form against the [reference index](references.md) during the relevant phase, including errors, configuration differences, original syntax and dialect-specific variants. Add test references and observed behavior as individual cases are verified. The table is a group-level starting inventory; verify completeness before milestone closure.
