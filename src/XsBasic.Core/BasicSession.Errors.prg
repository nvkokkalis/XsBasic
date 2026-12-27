USING System
USING System.IO
NAMESPACE XsBasic.Core

PUBLIC PARTIAL CLASS BasicSession
    PRIVATE METHOD ResetErrors() AS VOID
        _runtime:ErrorCode := 0
        _runtime:ErrorLine := 0
        _errorHandlerLine := 0
        _runtime:Numeric:Trapping := FALSE
        _handlingError := FALSE
        _resumeAddress := NULL
        _resumeNext := NULL
        _trappedError := NULL
    END METHOD

    PRIVATE METHOD RecordError(ex AS BasicRuntimeException) AS VOID
        _runtime:ErrorCode := ex:Code
        VAR reported := IIF(ex:ReportedLine == -2,_lineNumber,ex:ReportedLine)
        _runtime:ErrorLine := IIF(reported < 0,65535,reported)
    END METHOD

    PRIVATE METHOD FinishUnhandledError(ex AS BasicRuntimeException) AS VOID
        RecordError(ex)
        VAR reported := IIF(ex:ReportedLine == -2,_lineNumber,ex:ReportedLine)
        IF reported < 0 .AND. ex:Code == 2
            _runtime:ErrorCode := 0
        ENDIF
        _handlingError := FALSE
        _resumeAddress := NULL
        _resumeNext := NULL
        _trappedError := NULL
        ReportError(ex:Message,reported)
        IF ex:Code == 2 .AND. reported > 0 .AND. !_program:IsProtected .AND. !_runtime:GuestMemory:ProgramDirty
            IF reported == _lineNumber
                RequestErrorEdit()
            ELSE
                RequestEdit(reported,0,TRUE)
            ENDIF
        ENDIF
    END METHOD

    PRIVATE STATIC METHOD FileError(ex AS IOException) AS BasicRuntimeException
        IF ex IS FileNotFoundException
            RETURN BasicRuntimeException{53}
        ELSEIF ex IS DirectoryNotFoundException
            RETURN BasicRuntimeException{76}
        ENDIF
        SWITCH ex:HResult & 0xFFFF
        CASE 5
        CASE 32
        CASE 33
            RETURN BasicRuntimeException{70}
        CASE 39
        CASE 112
            RETURN BasicRuntimeException{61}
        CASE 123
        CASE 206
            RETURN BasicRuntimeException{64}
        END SWITCH
        RETURN BasicRuntimeException{57}
    END METHOD

    PRIVATE METHOD TrapError(ex AS BasicRuntimeException) AS LOGIC
        RecordError(ex)
        IF ex:Code == 0 .OR. _errorHandlerLine == 0 .OR. _handlingError .OR. _currentStatement == NULL .OR. _runtime:GuestMemory:ProgramDirty
            RETURN FALSE
        ENDIF
        IF _program:FindLine(_errorHandlerLine) == NULL
            RETURN FALSE
        ENDIF
        _resumeAddress := _currentStatement
        _resumeNext := AfterStatement(_currentStatement)
        _trappedError := ex
        _handlingError := TRUE
        JumpLine(_errorHandlerLine)
        RETURN TRUE
    END METHOD

    PRIVATE METHOD OnError(parser AS BasicParser) AS VOID
        RefreshProgram(NULL)
        parser:Require("GOTO")
        VAR target := ReadLineNumber(parser)
        RequireEnd(parser)
        IF target != 0 .AND. _program:FindLine(target) == NULL
            THROW BasicRuntimeException{8}
        ENDIF
        _errorHandlerLine := target
        _runtime:Numeric:Trapping := target != 0
        IF target == 0 .AND. _handlingError .AND. _trappedError != NULL
            _lineNumber := IIF(_runtime:ErrorLine == 65535,-1,_runtime:ErrorLine)
            THROW _trappedError
        ENDIF
    END METHOD

    PRIVATE METHOD ResumeError(parser AS BasicParser) AS VOID
        IF !_handlingError .OR. _resumeAddress == NULL
            THROW BasicRuntimeException{20}
        ENDIF
        IF parser:Match("NEXT")
            _destination := _resumeNext
        ELSEIF AtEnd(parser)
            _destination := _resumeAddress
        ELSE
            VAR target := ReadLineNumber(parser)
            IF target == 0
                _destination := _resumeAddress
            ELSE
                JumpLine(target)
            ENDIF
        ENDIF
        RequireEnd(parser)
        _handlingError := FALSE
        _runtime:ErrorCode := 0
        _resumeAddress := NULL
        _resumeNext := NULL
        _trappedError := NULL
    END METHOD
END CLASS
