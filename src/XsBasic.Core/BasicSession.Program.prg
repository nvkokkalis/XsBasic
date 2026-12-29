USING System
USING System.IO
USING System.Threading
NAMESPACE XsBasic.Core

// DSKCOM distinguishes ordinary replacement, RUN, and the ,R forms.
// The transition carries the file-retention policy for program replacement.
INTERNAL ENUM BasicProgramTransition
    LoadProgram
    RunProgram
    RunKeepingFiles
    MergeProgram
END ENUM

PUBLIC PARTIAL CLASS BasicSession
    INTERNAL METHOD CaptureSourceDocument() AS BasicSourceDocument
        ObjectDisposedException.ThrowIf(_disposed,SELF)
        RefreshProgram(NULL)
        RETURN BasicSourceDocument{_program}
    END METHOD

    INTERNAL METHOD ApplySourceDraft(draft AS BasicSourceDraft) AS LOGIC
        ObjectDisposedException.ThrowIf(_disposed,SELF)
        RefreshProgram(NULL)
        _program:RequireReadable()
        IF !Object.ReferenceEquals(draft:CodePage,CodePage)
            THROW ArgumentException{"The source document uses a different code page."}
        ENDIF
        IF BasicSourceDraft.SameTokens(_program,draft:Program)
            // Merely opening and applying an unchanged listing must retain
            // variables, open files and a stopped program's continuation.
            RETURN FALSE
        ENDIF
        ApplyProgramTransition(draft:Program:CopyProgram(),BasicProgramTransition.LoadProgram)
        _pendingEdit := NULL
        RETURN TRUE
    END METHOD

    PRIVATE METHOD ExecuteProgramCommand(keyword AS STRING, parser AS BasicParser, cancellation AS CancellationToken) AS VOID
        TRY
            SWITCH keyword
            CASE "RUN"
                RunProgram(parser)
            CASE "LOAD"
                LoadProgram(parser,FALSE)
            CASE "SAVE"
                SaveProgram(parser,cancellation)
            CASE "MERGE"
                RefreshProgram(NULL)
                VAR spec := ProgramSpec(parser:Expression(1):StringValue(),BasicFileMode.@@Input)
                RequireEnd(parser)
                _program:RequireReadable()
                ApplyProgramTransition(BasicProgramCodec.Merge(_program,_runtime:Files:ReadProgram(spec,cancellation,TRUE),_runtime:Numeric),BasicProgramTransition.MergeProgram)
            CASE "CHAIN"
                ExecuteChain(parser,cancellation)
            CASE "NEW"
                RequireEnd(parser)
                ApplyProgramTransition(BasicProgram{CodePage},BasicProgramTransition.LoadProgram)
            CASE "LIST"
            CASE "LLIST"
                ListProgram(parser,keyword == "LLIST",cancellation)
                _stopped := TRUE
            END SWITCH
        CATCH ex AS UnauthorizedAccessException
            THROW FileError(ex)
        CATCH AS ArgumentException
            THROW BasicRuntimeException{64}
        CATCH AS NotSupportedException
            THROW BasicRuntimeException{64}
        END TRY
    END METHOD

    PRIVATE METHOD RunProgram(parser AS BasicParser) AS VOID
        IF AtEnd(parser)
            RefreshProgram(NULL)
            ClearExecution()
            StartProgram(-1)
        ELSEIF parser:PeekKind() == BasicTokenKind.NumberLiteral .AND. parser:Peek():All({ character => character >= '0' .AND. character <= '9' })
            VAR first := ReadLineNumber(parser)
            RefreshProgram(NULL)
            // RUN line_number ignores the remainder of the statement.
            ClearExecution()
            StartProgram(first)
        ELSE
            LoadProgram(parser,TRUE)
        ENDIF
    END METHOD

    PRIVATE METHOD LoadProgram(parser AS BasicParser, runImmediately AS LOGIC) AS VOID
        VAR spec := ProgramSpec(parser:Expression(1):StringValue(),BasicFileMode.@@Input)
        VAR transition := IIF(runImmediately,BasicProgramTransition.RunProgram,BasicProgramTransition.LoadProgram)
        IF parser:Match(",")
            parser:Require("R")
            transition := BasicProgramTransition.RunKeepingFiles
        ENDIF
        RequireEnd(parser)
        ApplyProgramTransition(LoadProgramFile(spec,parser:Cancellation),transition)
    END METHOD

    PRIVATE METHOD LoadProgramFile(filename AS STRING, cancellation AS CancellationToken) AS BasicProgram
        RETURN LoadProgramFile(_runtime:Files:FileSystem:ResolveStartupProgram(filename),cancellation)
    END METHOD

    PRIVATE METHOD LoadProgramFile(spec AS BasicFileSpec, cancellation AS CancellationToken) AS BasicProgram
        TRY
            RETURN BasicProgramCodec.Load(_runtime:Files:ReadProgram(spec,cancellation),_runtime:Numeric,CodePage)
        CATCH ex AS UnauthorizedAccessException
            THROW FileError(ex)
        CATCH AS ArgumentException
            THROW BasicRuntimeException{64}
        CATCH AS NotSupportedException
            THROW BasicRuntimeException{64}
        END TRY
    END METHOD

    PRIVATE METHOD ApplyProgramTransition(program AS BasicProgram, transition AS BasicProgramTransition) AS VOID
        VAR prepared := _variables:Memory:PrepareProgram(program,FALSE)
        IF transition != BasicProgramTransition.RunKeepingFiles
            _runtime:Files:CloseAll()
        ENDIF
        _variables:Memory:InstallPrepared(prepared,FALSE)
        AcceptProgram(program)
        _destination := NULL
        IF transition != BasicProgramTransition.MergeProgram
            _traceEnabled := FALSE
            CancelAuto()
        ENDIF
        ClearExecution(TRUE)
        IF transition == BasicProgramTransition.RunProgram .OR. transition == BasicProgramTransition.RunKeepingFiles
            StartProgram(-1)
        ELSE
            _stopped := TRUE
        ENDIF
    END METHOD

    PRIVATE METHOD StartProgram(first AS INT) AS VOID
        _terminal:Graphics:ResetMode()
        IF first < 0
            VAR entry := _program:NextLine(-1)
            IF entry == NULL
                _stopped := TRUE
                RETURN
            ENDIF
            first := entry:Number
        ENDIF
        _stopped := FALSE
        JumpLine(first)
    END METHOD

    PRIVATE METHOD SaveProgram(parser AS BasicParser, cancellation AS CancellationToken) AS VOID
        RefreshProgram(NULL)
        VAR filename := parser:Expression(1):StringValue()
        VAR format := BasicProgramFormat.Tokenized
        IF parser:Match(",")
            IF parser:Match("A")
                format := BasicProgramFormat.Ascii
            ELSEIF parser:Match("P")
                format := BasicProgramFormat.@@Protected
            ELSE
                THROW BasicRuntimeException{2}
            ENDIF
        ENDIF
        RequireEnd(parser)
        IF format == BasicProgramFormat.Ascii
            ListToDestination(filename,0,65529,cancellation,TRUE)
            // DSKCOM SAVE ,A enters LIST, which returns to direct mode.
            _stopped := TRUE
        ELSE
            VAR content := BasicProgramCodec.EncodeBinary(_program,format,_variables:Memory:ProgramOrigin)
            _runtime:Files:WriteProgram(ProgramSpec(filename,BasicFileMode.Output),content,TRUE,cancellation)
        ENDIF
    END METHOD

    PRIVATE METHOD ProgramSpec(filename AS STRING, mode AS BasicFileMode) AS BasicFileSpec
        RETURN _runtime:Files:FileSystem:Resolve(filename,mode,TRUE)
    END METHOD
END CLASS
