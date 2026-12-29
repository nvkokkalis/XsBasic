# Historical references

The complete local reference collection belongs in the Git-ignored legacy directory.

| Reference | Local destination | Upstream |
|---|---|---|
| Microsoft GW-BASIC (1983), MIT license, edf82c2ebf6bfe099c2054e0ae125c3efe5769c4 | legacy/gw-basic/ | [Pinned archive](https://github.com/microsoft/GW-BASIC/archive/edf82c2ebf6bfe099c2054e0ae125c3efe5769c4.zip) |
| Microsoft GW-BASIC User's Guide and Reference (1989) | legacy/references/GW-BASIC-1989.pdf | [Historical PDF](https://bitsavers.trailing-edge.com/pdf/microsoft/gw-basic/Microsoft_GW-BASIC_Users_Guide_and_Reference_1989.pdf) |
| PC-BASIC 2.0.7 documentation, CC BY-SA 4.0 | legacy/references/PC-BASIC_documentation.html | [Offline HTML](https://robhagemans.github.io/pcbasic/doc/2.0/PC-BASIC_documentation.html) |
| PC-BASIC 2.0.7 documentation, CC BY-SA 4.0 | legacy/references/PC-BASIC_documentation.pdf | [Offline PDF](https://robhagemans.github.io/pcbasic/doc/2.0/PC-BASIC_documentation.pdf) |
| SingleStepTests 8086 v2, MIT, b5cf1e37482db4f185964bca7804ef3c9d7a4c1f | legacy/cpu-tests/8086/ | [Hardware corpus](https://github.com/SingleStepTests/8086/tree/b5cf1e37482db4f185964bca7804ef3c9d7a4c1f/v2) |
| SingleStepTests 8088 v3, MIT, d9d99b76bad5457042fff1ac946c03901f2dc045 | legacy/cpu-tests/8088/ | [Hardware corpus](https://github.com/SingleStepTests/8088/tree/d9d99b76bad5457042fff1ac946c03901f2dc045/v3) |

The Microsoft source predates the 3.23 target. Use the later original manual and PC-BASIC reference to cross-check language behavior. Preserve upstream license and attribution information.

Useful starting points in the assembly include GWMAIN.ASM, GWEVAL.ASM, GWLIST.ASM, MATH1.ASM, MATH2.ASM, DSKCOM.ASM and SCNEDT.ASM.

For machine-code execution, consult the [Intel 8086 Family User's Manual](https://bitsavers.trailing-edge.com/components/intel/8086/9800722-03_The_8086_Family_Users_Manual_Oct79.pdf), the [MOO 1.2 format specification](https://github.com/dbalsom/moo/blob/main/doc/moo_format_v1.md), and the SingleStepTests captures. The [bundled fixtures](../tests/XsBasic.Tests/Fixtures/Cpu/README.md) include all minimal core and supplemental tests from both pinned revisions. Intel's original processor adjusts invalid BCD inputs according to its ALU correction circuitry, described in [the 8086 flag-circuit analysis](https://www.righto.com/2023/02/silicon-reverse-engineering-intel-8086.html). The source CALL86.ASM and GWEVAL USRFN/DEFUSR, together with [Appendix D of the Microsoft GW-BASIC Interpreter User's Guide (1986)](https://www.bitsavers.org/pdf/microsoft/gw-basic/410130001-320-R01-0686_Microsoft_GW-BASIC_Interpreter_Users_Guide_1986.pdf#page=83), establish the subroutine interfaces.

For the implemented firmware functions, the [IBM PC/XT Technical Reference system BIOS listing](https://erikarn.github.io/pcxt/PC-XT.pdf#page=76) describes the original printer interface, status-bit inversion and video register inputs. Ralf Brown's Interrupt List, release 61, documents the [BIOS video](https://www.delorie.com/djgpp/doc/rbinter/ix/10/) and [DOS service](https://www.delorie.com/djgpp/doc/rbinter/ix/21/) register interfaces. The machine services use the configured adapter and existing guest filesystem, with synthetic interrupt vectors and a modeled DOS 3.30 interface.

For compound loop matching, consult GWMAIN NXTSCN/SCNCNT and the local PC-BASIC IF, FOR, NEXT, WHILE and WEND entries. The later IF reference explicitly permits compound statements after either THEN or GOTO.

For program files and editing, consult IBMRES.ASM, GWMAIN CRUNCH/LINRES/LINKER/RESEQ/SCCLIN/AUTO, GWLIST BUFLIN/LIST/DELETE, DSKCOM LOAD/MERGE/SAVE, GIO86 BINPSV/FSTLOD, GIODSK PROSAV/PROLOD/PROCHK and the MATH1 coefficient tables. The local PC-BASIC technical reference includes the standard token table, MBF encoding and FF/FE file layouts. Its language entries describe the later editing and program-file forms.

Search the ignored reference tree explicitly:

```powershell
rg --no-ignore -n -g '*.ASM' 'GOSUB|RETURN' legacy/gw-basic
rg --no-ignore -n 'GOSUB' legacy/references/PC-BASIC_documentation.html
```

Download the pinned archive and extract its contents into legacy/gw-basic. Save the manuals at the listed destinations. The references are independent of project builds.

## Download verification

Verified on 2026-12-25. The source archive was extracted successfully, expected assembly files and license are present, both PDFs have PDF signatures and the HTML contains the language reference.

| Download | SHA-256 |
|---|---|
| gw-basic.zip | `31cbff31429d77de008e1d45b1c061402e2f0058ebadeb0242698b8785d0b5c0` |
| GW-BASIC-1989.pdf | `2dd70c69db4c47a831d55675f97effd21dec79e56b784be2289bf830b7aa8ac2` |
| PC-BASIC_documentation.html | `fc0eb6da1a5821b7a084ca92b35164a7c11f3f1be846c8b98e068821616b0450` |
| PC-BASIC_documentation.pdf | `0a1bf1ae8a8ecd183ad059fb664178690de8800606ad8362a6edc809a3361881` |

The bundled EGA, CGA and MDA CP437 fonts come from the licensed Oldschool PC bitmap arrays in PC Face. Their pinned sources and checksums are recorded in [the font notice](../src/XsBasic.Core/Resources/Fonts/README.md).

Phase 16 uses the [PC-BASIC codepage and UCP documentation](https://robhagemans.github.io/pcbasic/doc/2.0/PC-BASIC_documentation.html#codepages) and ASCII-compatible [`CodePagesEncodingProvider` encodings](https://learn.microsoft.com/en-us/dotnet/api/system.text.codepagesencodingprovider). The [supplemental mapping notice](../src/XsBasic.Core/Resources/CodePages/README.md) records the ICU, GNU libiconv and Unicode tables for DOS code pages 851, 853, 856 and 868. The independent [CP737](https://www.unicode.org/Public/MAPPINGS/VENDORS/MICSFT/PC/CP737.TXT) and [CP869](https://www.unicode.org/Public/MAPPINGS/VENDORS/MICSFT/PC/CP869.TXT) tables establish the Greek byte positions. The hosted codec retains ASCII controls and supplies unique reversible string representations for undefined or duplicate byte positions.

The [international font notice](../src/XsBasic.Core/Resources/Fonts/README.md#international-glyphs) records the Oldschool Plus CGA, EGA and MDA bitmap strikes, the GNU Unifont 16.0.04 fallback and their checksums and licensing. The localized EGA font is initialized into ordinary guest font RAM, and the existing destination-byte ninth-dot rule remains applicable.

Phase 17 uses the existing GWMAIN CRUNCH/EDENT, GWLIST LISPRT, DSKCOM LOAD/SAVE and GIODSK PRODIR behavior for source projection, numbered edits, program transitions and protection. The native source editor uses the Unicode character-position APIs and container styling documented by [Scintilla.NET](https://github.com/desjarlais/Scintilla.NET) and the [Scintilla reference](https://www.scintilla.org/ScintillaDoc.html). The [editor component notice](../src/XsBasic.Desktop/Resources/Editor/README.md) records the pinned NuGet version, source revision, native libraries and licenses.

For files and DOS services, inspect MSDOSU, GIO86 OPEN/GETPTR/CLSALL, GIODSK DSKSIN/DSKSOT/DSKRND/FILES/KILL/NAME, GIOKYB, GIOSCN, GIOCON, DSKCOM FIELD/CHNENT and FIVEO CHAIN/COMMON. The later [Microsoft GW-BASIC Interpreter User's Reference](https://www.bitsavers.org/pdf/microsoft/gw-basic/410130013-320-R01-0686_Microsoft_GW-BASIC_Interpreter_Users_Reference_1986.pdf#page=73) describes ENVIRON, ERDEV and EXTERR. The [MS-DOS Programmer's Reference](https://www.pcjs.org/documents/books/mspl13/msdos/dosref40/) documents INT 21h error categories, actions and loci used by the modeled host-error translation.

For DOS filename and wildcard handling, GIODSK FILFCB calls the DOS filename parser. [MS-DOS 3.3 Programmer's Reference, function 29h](https://www.pcjs.org/documents/books/mspl13/msdos/dosref33/) describes the 8.3 fields and asterisk expansion into question marks. [Microsoft's FCB wildcard explanation](https://devblogs.microsoft.com/oldnewthing/20071217-00/?p=24143) describes matching padded filename bytes. The [IBM DOS 3.30 Reference](https://www.minuszerodegrees.net/manuals/IBM/IBM%20DOS%20Version%203.30%20-%20Reference%20-%20First%20Edition%20APR87.pdf#page=32) allows extended filename characters, and the [MS-DOS Encyclopedia, appendix A](https://www.pcjs.org/documents/books/mspl13/msdos/encyclopedia/appendix-a/) documents country- and code-page-dependent filename case tables. XsBasic uses the CP437 Latin uppercase pairs and preserves other extended bytes as its hosted model.

For DOS command error ordering, GIODSK KILL opens the specified file, checks for conflicts through CHKFOP, deletes it and returns the text pointer. NAME performs its source search and conflict check before scanning AS and the destination, then renames and returns the text pointer. NAMFIL rejects an empty filename. The later PC-BASIC KILL entry corroborates deletion before reporting trailing syntax errors. The hosted wildcard operation checks every matched canonical path against the shared lease table before deletion.

The second-pass file-header audit uses the Microsoft User's Guide Table 7, with offsets relative to VARPTR(#n), alongside MSDOSU and GIODSK NXTOPD/PGSUB1. The published append mode and logical CURLOC differ from the earlier assembly. KYBOPN establishes default/random KYBD: conversion to input; GIOCOM COMRND GETLOP establishes raw record transfer despite ASCII EOF carry. [Searchable Table 7](https://anyflip.com/mrpjd/gwod/basic/301-334)

For binary device transfers, GIO86 BSAVE/BLOAD/SCDBIN/INPBLK/FSTLOD supplies the file encoding, exact FD block length and binary program capacity. GIOLPT LPTSOT selects raw binary output. GIOCOM COMSIN/COMEOF/COMCLS uses the file encoding, while COMSOT also requires the explicit BIN setting for raw output.

For console redirection and editing, consult the later Microsoft User's Guide chapter 2.3, GIO86 UPDPOS, GIOKYB, SCNEDT INLRET/EDIT/ERREDT and SCNDRV. The later guide describes DOS stream termination and diagnostics, and the local PC-BASIC LOCATE and SCREEN entries describe cursor shape and page clearing. [Microsoft chapter 2](https://gw-basic.netlify.app/files/tuts/gw-man/chapter%202) · [Microsoft LOCATE](https://gw-basic.netlify.app/files/tuts/gw-man/locate) · [Microsoft WIDTH](https://gw-basic.netlify.app/files/tuts/gw-man/width) · [Microsoft KB 26088](https://jeffpar.github.io/kbarchive/kb/026/Q26088/)

The original GWSTS SHELL and ENVIRON labels are dispatch stubs in the 1983 source. The local PC-BASIC SHELL reference describes the optional command string, explicit shell configuration and shared console I/O. Use the later Microsoft reference for DOS error and return behavior.

For peripherals and events, inspect GWSTS PRSDAT/PRSTIM, DATEF/TIMEF, PLYTAB/NOTTAB, PPAUS2, SOUNDS, EVTRP/ONGOTP, PENF/STRIGF/STICKF, GIOLPT LPTSOT/LPOUT1, GIOCOM COMOPN/COMRND/COMSIN/COMSOT, GIOKYB TRPCHK and BIMISC ONTRP/OFFTRP/STPTRP/GOTRP/INITRP. Use the later manual and local PC-BASIC event-trapping section for PLAY/TIMER classes and queue and timer behavior. The [Microsoft event reference](https://gw-basic.netlify.app/files/tuts/gw-man/oncomn) discusses event registration, statement-boundary trapping and automatic rearming after RETURN.

For simultaneous pending requests after RESUME, the local PC-BASIC ON ERROR entry specifies KEY, TIMER, PLAY order. Combine this relative order with the earlier GWSTS/BIMISC event table to model PEN, KEY, COM, STRIG, TIMER and PLAY priority. Authentic priority among all six event classes remains a comparison question.

The [IBM Personal Computer Technical Reference (1981)](https://www.minuszerodegrees.net/manuals/IBM/IBM_5150_Technical_Reference_6025005_AUG81.pdf) documents keyboard and speaker ports (2-22–2-24), parallel registers (2-65–2-69), game-port bit assignment and resistance-to-pulse timing (2-117–2-122), and 8250 serial registers (2-129–2-147). The [PC and PS/2 programmer's reference](https://www.pcjs.org/documents/books/mspl13/msdos/norton/) describes BIOS device addresses, keyboard flags and ring pointers, and timer-tick fields. The IBM game-port layout takes precedence over the different ordering in the local PC-BASIC INP table.

The [IBM PC/XT Technical Reference (April 1984)](https://bitsavers.trailing-edge.com/pdf/ibm/pc/xt/6361459_PC_XT_Technical_Reference_Apr84.pdf#page=163) lists the BIOS M7 mode sets for CGA/MDA and initializes the 640-by-200 mode color select to 3Fh. The PC and PS/2 programmer's reference describes the equipment word, conventional memory size at 40:13h and writable BIOS video control fields. Use these tables for the register defaults and guest RAM shadows.

The searchable reproduction of the Microsoft guide supplements the scanned local manual for the SCREEN mode/adapter and memory tables, COLOR and PALETTE. [GW-BASIC User's Guide](https://gw-basic.netlify.app/files/tuts/gw-man/palette) · [SCREEN/COLOR reference PDF](https://www.abcelectronique.com/forum/attachment.php?attachmentid=59456#page=145)

For advanced graphics, inspect ADVGRP GPUTG/GTARRY, GENGRP SCANN/XDELT/YDELT, BIPTRG array descriptors and MACLNG SCNVAR. Microsoft's [graphics GET storage article (KB 51412)](https://legacyupdate.net/kb/article/51412/how-basics-graphics-get-statement-stores-graphics-in-an-array) describes the planar sprite row ordering. The [IBM EGA technical reference](https://www.minuszerodegrees.net/oa/OA%20-%20IBM%20Enhanced%20Graphics%20Adapter.pdf) describes the physical memory planes, 64 KiB paired maps, compatibility addressing, sequencer and graphics/attribute controllers. The Microsoft SCREEN table determines the BASIC-visible page counts and supported capacity configurations.

For DRAW and PLAY macro grammar, inspect MACLNG FETCHR/FETCHZ, VALSC3 and SCNVAR for space skipping, repeated signs, raw VARPTR$ values and the terminated 40-character reference buffer. GWSTS PLYNU3 calls VALSC2 for literal note lengths. The local PC-BASIC PLAY entry corroborates literal note lengths and specifies single semicolon command separators.

MACLNG VALSC2 accumulates decimal digits in a 16-bit register and reports function-call error on unsigned carry. VALSC3 applies successive signs with word negation. ADVGRP DRUP/DRLEFT and the diagonal routines negate the same word for directional movement, and DCOLR passes its low byte to SETATR. The DRAW movement and color tests now cover 32768, 65535, negative and repeated signs, and unsigned overflow at 65536. The later PC-BASIC DRAW entry describes larger, unpredictable arguments, which remain an authentic comparison question.

For physical keyboard controls, inspect GIOKYB POLKEY/CNTCCN and the local PC-BASIC keyboard editing/execution sections for Pause, resume-key consumption, Ctrl/Shift+PrintScreen and decimal Alt+numpad CP437 code-point entry. Its e-ASCII and scancode tables distinguish keypad navigation from ordinary character codes. The earlier GIOKYB KYBLOC/KYBLOF report the BASIC queue count and free space, while the later LOC reference specifies zero for KYBD:. The authentic comparison backlog retains the queue-count question.

The [compatibility forms inventory](compatibility-forms.json) records the source evidence, tested behavior and disposition for each syntax form. The [authentic comparison backlog](authentic-comparison.md) gives reproducible probes for historical behavior that requires a running 3.23 executable or original device.

For continued program lines and screen editing, inspect SCNEDT DSKCHI/OUTCH2, GWLIST LISPRT and SCNDRV LTABIL/LFEED/LFWRAP/CTLITB. Chapter 4 of the local Microsoft guide describes Insert+Tab and Ctrl+Enter. Its communications appendix describes full-queue errors and input retry. Searchable copies are available under the [screen editor chapter](https://gw-basic.netlify.app/files/tuts/gw-man/chapter%204) and [communications appendix](https://gw-basic.netlify.app/files/tuts/gw-man/appendix%20f).

The acceptance runner compares the exact statement and function heading identifiers in the local PC-BASIC HTML against the inventory when the reference is available. The committed inventory and linked tests also support verification on a checkout without the ignored downloads.

For assignment evaluation order, GWMAIN LET/LETCN2/COPNUM evaluates, converts and stores before returning to NEWSTT/GONZER for the statement terminator. BIMISC SWAP saves the first operand and ARYTAB before scanning the comma and second operand, then checks the operand types and scalar-table growth before transferring the raw payloads. The later SWAP reference corroborates allocation of an undefined first operand and an error after allocating an undefined second scalar. DSKCOM LSETA and BISTRS LHSMID resolve the destination before checking its string type. Their copy routines return after mutation to the same statement dispatcher.

For string mutation, BISTRS LHSMID/MID$LP detaches program literals before reading the positional arguments and copies live bytes forward. DSKCOM LSETA/COPLOP/BLKFIL/LRSTDN pads before copying for RSET and afterward for LSET. MADESC/MAKDSC reclaims the last temporary before literal replacement when the space is sufficient and keeps its descriptor rooted if collection is required. The hosted string copy keeps evaluated literals and computed temporary values independent, and reads mutable variable and FIELD sources from their current guest descriptor.

For input destination ordering, GWMAIN LINE calls QTINP, PTRGET and CHKSTR before SINLIN, then returns through LETCN2 after reading. GWMAIN LOPDAT resolves INPUT# destinations before SCNVAL/FILIND, and DSKCOM DLINE calls PTRGET and FRCSTR before INPDOR. These routines establish allocation and subscript/type errors before input consumption, including allocation before an EOF fault. Ordinary console INPUT retains its separate two-pass validation of entered fields.

For statement completion, BIMISC RESTORE/RESFIN and GWMAIN RANDOM/STRNDS install the DATA pointer and random seed before returning. GWMAIN POKE/POKEX and GWEVAL DEFNC2/FNOUT complete guest writes, while GWSTS DATES/PRSDAT/SETDAT and TIMES/PRSTIM/SETTIM parse and apply clock values before NEWSTT. GENGRP ATRENT/PSETC requires an attribute comma when the statement has more input, then plots after the attribute byte scan. ADVGRP CIRC1/CIRC2 draws after evaluating the explicit aspect. DRAW and PLAY enter MACLNG after evaluating their strings. GWMAIN ERRORS calls GETBYT, checks the terminator and then rejects zero or raises the requested error. GWSTS SOUNDS explicitly calls EOSCHK before scheduling sound.

For expression ordering, GWEVAL EVAL skips unary plus and DOMIN calls VNEG after evaluating the higher-precedence expression. MATH1 VABS and the later ABS, INT and string-operator reference establish string identity operations. GWEVAL EXPSTK, ANDORD and NUMREL prepare the left value before LPOPER evaluates the right expression. GWDATA OPTAB identifies the logical and integer-division precedence groups. The existing math precision selection also applies to the prepared power operand in /D mode.

For numeric fields, MATH1 FIN/FINDBL tests the radix prefix at FN30 before scanning a sign at FN40. BISTRS VAL and DSKCOM NUMIMK use these entry points for string and file conversion. GWMAIN SCNVAL/DOASIG assigns a READ value before STRDN2 checks the DATA terminator. Console INPUT uses a separate validation pass through VARLOP and SCNVAL. RESFIN commits the DATA pointer after the complete READ.

For completion faults, GWMAIN NEWSTT writes SAVTXT before GONZER validates the terminating character. ERROR copies it to ERRTXT and OLDTXT, and RESUME restores that position. The hosted token address retains the terminator-check state through renumbering and guest-byte projection. FIVEO FNWEND completes a true WHILE entry before NEWSTT, and FLSWHL restores the pointer immediately following its matching WEND. GWMAIN FOR calls DOCNVF before requiring TO and checking the converted value's type.

For registration ordering, GWMAIN ONGOTO/RESTRP resolves and installs ONELIN before returning to NEWSTT, and jumps to ERRESM when an active handler is disabled. ONGSB0/RSTRAP calls GWSTS SETGSB before checking the next character. The later ON calculated-jump reference requires parentheses for a selector beginning with TIMER, PLAY, PEN or STRIG. GWSTS KEYS, KEYON, KEYOF and KEYLST perform the macro or display operation before returning, while SEVSTT checks the terminator before switching a numbered event.

For FIELD and transfer ordering, DSKCOM FIELD/LOPFLD calls PTRGET and FRCSTR before checking the accumulated field length and returns to NEWSTT after the last binding. The completed binding and its evaluated width therefore survive terminator retry. GIO86 DPUTG requires the comma for an explicit record number and RELRN1 dispatches the transfer before returning. ADVGRP GPUTG calls CHKRNG after each scanned coordinate, and GET and PUT proceed through GTARRY and GOPGIN after valid arguments. A PUT action is parsed before the sprite transfer. Final statement validation occurs after the transfer.
