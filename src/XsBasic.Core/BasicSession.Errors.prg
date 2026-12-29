USING System
USING System.IO
NAMESPACE XsBasic.Core

PUBLIC PARTIAL CLASS BasicSession
    PRIVATE METHOD ValidateStatementCompletion(parser AS BasicParser) AS VOID
        IF !AtEnd(parser)
            // GWMAIN NEWSTT saves SAVTXT at the offending terminator
            // after the preceding statement has completed its effects.
            _currentParser := parser
            _restartStatement := BasicAddress{_lineNumber,parser:Position,0,FALSE,TRUE}
            THROW BasicRuntimeException{2}
        ENDIF
    END METHOD

    PRIVATE METHOD CaptureFault(ex AS BasicRuntimeException) AS BasicFaultFrame
        VAR active := _runtime:Errors:ActiveFault
        IF active != NULL .AND. _runtime:Errors:HandlerLine == 0 .AND. Object.ReferenceEquals(active:Exception,ex)
            // ON ERROR GOTO 0 reissues the original fault.
            RETURN active
        ENDIF
        VAR reported := IIF(ex:ReportedLine == -2,_lineNumber,ex:ReportedLine)
        LOCAL offset := 0 AS INT
        IF reported == _lineNumber .AND. reported >= 0 .AND. _currentParser != NULL
            VAR entry := _program:FindLine(reported)
            IF entry != NULL
                VAR position := _currentParser:Position
                offset := IIF(position < _currentParser:Tokens:Count,_currentParser:Tokens[position]:Position,entry:Source:Length)
            ENDIF
        ENDIF
        RETURN BasicFaultFrame{ex,reported,_restartStatement ?? _currentStatement,offset}
    END METHOD

    PRIVATE METHOD RecordFault(fault AS BasicFaultFrame) AS VOID
        VAR errors := _runtime:Errors
        IF fault:Exception:ClearsControlStack .AND. !Object.ReferenceEquals(errors:ActiveFault,fault)
            // BIMISC OMERR resets SAVSTK to the bottom of the control stack.
            _runtime:ExecutionStack:Truncate(0)
        ENDIF
        errors:Record(fault)
        IF fault:ReportedLine >= 0
            _program:LastLineNumber := fault:ReportedLine
        ENDIF
        RememberContinuation(fault:RetryAddress)
    END METHOD

    PRIVATE METHOD FinishUnhandledError(ex AS BasicRuntimeException) AS VOID
        VAR fault := CaptureFault(ex)
        RecordFault(fault)
        VAR directSyntax := fault:ReportedLine < 0 .AND. ex:Code == 2
        _runtime:Errors:LeaveHandler(directSyntax)
        ReportError(fault:Exception:Message,fault:ReportedLine)
        IF ex:Diagnostic != NULL
            _terminal:WriteDiagnostic(ex:Diagnostic)
        ENDIF
        IF ex:Code == 2 .AND. fault:ReportedLine > 0 .AND. !_program:IsProtected .AND. !_runtime:GuestMemory:ProgramDirty
            IF _program:FindLine(fault:ReportedLine) != NULL
                RequestEdit(fault:ReportedLine,fault:SourceOffset,TRUE)
            ENDIF
        ENDIF
    END METHOD

    PRIVATE METHOD FileError(ex AS Exception) AS BasicRuntimeException
        RETURN _runtime:DosErrors:Translate(ex)
    END METHOD

    PRIVATE METHOD TrapError(ex AS BasicRuntimeException) AS LOGIC
        VAR errors := _runtime:Errors
        IF ex:Code == 0 .OR. errors:HandlerLine == 0 .OR. errors:ActiveFault != NULL .OR. _restartStatement == NULL .OR. _runtime:GuestMemory:ProgramDirty
            RETURN FALSE
        ENDIF
        IF _program:FindLine(errors:HandlerLine) == NULL
            RETURN FALSE
        ENDIF
        VAR fault := CaptureFault(ex)
        RecordFault(fault)
        errors:BeginTrap(fault)
        JumpLine(errors:HandlerLine)
        RETURN TRUE
    END METHOD

    PRIVATE METHOD OnError(parser AS BasicParser) AS VOID
        RefreshProgram(NULL)
        parser:Require("GOTO")
        VAR target := ReadJumpTarget(parser)
        // GWMAIN ONGOTO/RESTRP locates and installs the handler before
        // NEWSTT validates the final character.
        IF target != 0 .AND. _program:FindLine(target) == NULL
            THROW BasicRuntimeException{8}
        ENDIF
        VAR errors := _runtime:Errors
        errors:HandlerLine := target
        VAR fault := errors:ActiveFault
        IF target == 0 .AND. fault != NULL
            THROW fault:Exception
        ENDIF
    END METHOD

    PRIVATE METHOD ResumeError(parser AS BasicParser) AS VOID
        VAR fault := _runtime:Errors:ActiveFault
        IF fault == NULL .OR. fault:RetryAddress == NULL
            THROW BasicRuntimeException{20}
        ENDIF
        IF parser:Match("NEXT")
            RequireEnd(parser)
            _destination := AfterStatement(fault:RetryAddress)
        ELSEIF AtEnd(parser)
            _destination := fault:RetryAddress
        ELSE
            VAR target := ReadJumpTarget(parser)
            RequireEnd(parser)
            IF target == 0
                _destination := fault:RetryAddress
            ELSE
                JumpLine(target)
            ENDIF
        ENDIF
        _runtime:Errors:LeaveHandler(TRUE)
    END METHOD

    PRIVATE METHOD RememberContinuation(address AS BasicAddress?) AS VOID
        // GWMAIN ERROR and BIMISC ENDCON update OLDTXT/OLDLIN only for
        // stored execution. Direct commands can inspect a stopped program.
        IF address != NULL .AND. address:LineNumber >= 0
            _continuation := address
        ENDIF
    END METHOD

    PRIVATE METHOD StopExecution(parser AS BasicParser, isBreak AS LOGIC) AS VOID
        RequireEnd(parser)
        RememberContinuation(BasicAddress{_lineNumber,parser:Position})
        IF isBreak
            ReportError("Break")
        ELSE
            _runtime:Files:CloseAll()
            _runtime:Errors:LeaveHandler(FALSE)
        ENDIF
        _stopped := TRUE
    END METHOD

    PRIVATE METHOD ContinueExecution() AS VOID
        IF _lineNumber >= 0
            THROW BasicRuntimeException{17}
        ENDIF
        RefreshProgram(NULL)
        IF _continuation == NULL
            THROW BasicRuntimeException{17}
        ENDIF
        _destination := _continuation
    END METHOD
END CLASS
