USING System
USING System.Globalization
USING System.IO
USING System.Threading
NAMESPACE XsBasic.Core

// DSKCOM distinguishes ordinary replacement, RUN, and the ,R forms.
// The transition carries the file-preservation policy for the Phase 6
// data-file service, while all replacements clear language state now.
INTERNAL ENUM BasicProgramTransition
    LoadProgram
    RunProgram
    RunKeepingFiles
    MergeProgram
END ENUM

PUBLIC PARTIAL CLASS BasicSession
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
                VAR filename := FilePath(parser:Expression(1):StringValue())
                RequireEnd(parser)
                ApplyProgramTransition(BasicProgramCodec.Merge(_program,filename),BasicProgramTransition.MergeProgram)
            CASE "NEW"
                RequireEnd(parser)
                ApplyProgramTransition(BasicProgram{},BasicProgramTransition.LoadProgram)
            CASE "LIST"
            CASE "LLIST"
                ListProgram(parser,keyword == "LLIST",cancellation)
                _stopped := TRUE
            CASE "DELETE"
                ReadProgramRange(parser,OUT VAR low,OUT VAR high)
                RequireEnd(parser)
                _program:DeleteRange(low,high)
                ClearExecution()
                _stopped := TRUE
            CASE "RENUM"
                RenumberProgram(parser)
                _stopped := TRUE
            CASE "EDIT"
                EditProgram(parser)
                _stopped := TRUE
            CASE "AUTO"
                BeginAuto(parser)
            END SWITCH
        CATCH AS UnauthorizedAccessException
            THROW BasicRuntimeException{70}
        CATCH AS ArgumentException
            THROW BasicRuntimeException{64}
        CATCH AS NotSupportedException
            THROW BasicRuntimeException{64}
        END TRY
    END METHOD

    PRIVATE METHOD RunProgram(parser AS BasicParser) AS VOID
        IF AtEnd(parser)
            ClearExecution()
            StartProgram(-1)
        ELSEIF parser:PeekKind() == BasicTokenKind.NumberLiteral .AND. Int32.TryParse(parser:Peek(),NumberStyles.None,CultureInfo.InvariantCulture,OUT NULL)
            VAR first := ReadLineNumber(parser)
            // RUN line_number ignores the remainder of the statement.
            ClearExecution()
            StartProgram(first)
        ELSE
            LoadProgram(parser,TRUE)
        ENDIF
    END METHOD

    PRIVATE METHOD LoadProgram(parser AS BasicParser, runImmediately AS LOGIC) AS VOID
        VAR filename := FilePath(parser:Expression(1):StringValue())
        VAR transition := IIF(runImmediately,BasicProgramTransition.RunProgram,BasicProgramTransition.LoadProgram)
        IF parser:Match(",")
            parser:Require("R")
            transition := BasicProgramTransition.RunKeepingFiles
        ENDIF
        RequireEnd(parser)
        ApplyProgramTransition(LoadProgramFile(filename),transition)
    END METHOD

    PRIVATE STATIC METHOD LoadProgramFile(filename AS STRING) AS BasicProgram
        TRY
            RETURN BasicProgramCodec.Load(filename)
        CATCH AS UnauthorizedAccessException
            THROW BasicRuntimeException{70}
        CATCH AS ArgumentException
            THROW BasicRuntimeException{64}
        CATCH AS NotSupportedException
            THROW BasicRuntimeException{64}
        END TRY
    END METHOD

    PRIVATE METHOD ApplyProgramTransition(program AS BasicProgram, transition AS BasicProgramTransition) AS VOID
        _program := program
        _destination := NULL
        IF transition != BasicProgramTransition.MergeProgram
            _traceEnabled := FALSE
            CancelAuto()
        ENDIF
        ClearExecution()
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
            ListToDestination(filename,0,65529,cancellation)
            // DSKCOM SAVE ,A enters LIST, which returns to direct mode.
            _stopped := TRUE
        ELSE
            BasicProgramCodec.Save(_program,FilePath(filename),format)
        ENDIF
    END METHOD

    PRIVATE STATIC METHOD FilePath(filename AS STRING) AS STRING
        filename := filename:Trim()
        IF filename:Length == 0
            THROW BasicRuntimeException{52}
        ENDIF
        IF filename:EndsWith(':')
            SWITCH filename:ToUpperInvariant()
            CASE "LPT1:"
            CASE "LPT2:"
            CASE "LPT3:"
            CASE "SCRN:"
            CASE "KYBD:"
                THROW BasicRuntimeException{54}
            CASE "COM1:"
            CASE "COM2:"
            CASE "CAS1:"
                THROW BasicRuntimeException{68}
            OTHERWISE
                THROW BasicRuntimeException{52}
            END SWITCH
        ENDIF
        IF filename:IndexOfAny(Path.GetInvalidPathChars()) >= 0
            THROW BasicRuntimeException{64}
        ENDIF
        VAR basename := Path.GetFileName(filename)
        IF String.IsNullOrEmpty(basename) .OR. basename:IndexOfAny(Path.GetInvalidFileNameChars()) >= 0 .OR. basename == "." .OR. basename == ".."
            THROW BasicRuntimeException{64}
        ENDIF
        // A trailing dot explicitly requests a DOS filename without extension.
        IF basename:EndsWith('.')
            RETURN filename:Substring(0,filename:Length-1)
        ENDIF
        RETURN IIF(basename:Contains('.'),filename,filename+".BAS")
    END METHOD
END CLASS
