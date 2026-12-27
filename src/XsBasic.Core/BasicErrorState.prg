USING System
NAMESPACE XsBasic.Core

// The reported line (ERRLIN) can differ from the saved statement (ERRTXT),
// for example when READ encounters malformed data on another line.
INTERNAL SEALED CLASS BasicFaultFrame
    INTERNAL PROPERTY Exception AS BasicRuntimeException AUTO GET
    INTERNAL PROPERTY ReportedLine AS INT AUTO GET
    INTERNAL PROPERTY RetryAddress AS BasicAddress? AUTO GET
    INTERNAL PROPERTY SourceOffset AS INT AUTO GET

    INTERNAL CONSTRUCTOR(exception AS BasicRuntimeException, reportedLine AS INT, retryAddress AS BasicAddress?, sourceOffset AS INT)
        SELF:Exception := exception
        SELF:ReportedLine := reportedLine
        SELF:RetryAddress := retryAddress
        SELF:SourceOffset := sourceOffset
    END CONSTRUCTOR
END CLASS

INTERNAL SEALED CLASS BasicErrorState
    INTERNAL PROPERTY Code AS INT AUTO GET PRIVATE SET
    INTERNAL PROPERTY Line AS INT AUTO GET PRIVATE SET
    INTERNAL PROPERTY HandlerLine AS INT AUTO GET SET
    INTERNAL PROPERTY ActiveFault AS BasicFaultFrame? AUTO GET PRIVATE SET

    INTERNAL METHOD Record(fault AS BasicFaultFrame) AS VOID
        Code := fault:Exception:Code
        Line := IIF(fault:ReportedLine < 0,65535,fault:ReportedLine)
    END METHOD

    INTERNAL METHOD BeginTrap(fault AS BasicFaultFrame) AS VOID
        ActiveFault := fault
    END METHOD

    INTERNAL METHOD LeaveHandler(clearCode AS LOGIC) AS VOID
        ActiveFault := NULL
        IF clearCode
            Code := 0
        ENDIF
    END METHOD

    INTERNAL METHOD Reset() AS VOID
        HandlerLine := 0
        Line := 0
        LeaveHandler(TRUE)
    END METHOD

    INTERNAL METHOD Relocate(map AS Func<BasicAddress,BasicAddress?>) AS VOID
        IF HandlerLine != 0
            VAR handler := map(BasicAddress{HandlerLine,0})
            HandlerLine := IIF(handler == NULL,0,handler:LineNumber)
        ENDIF
        VAR fault := ActiveFault
        IF fault != NULL
            VAR retry := IIF(fault:RetryAddress == NULL,NULL,map(fault:RetryAddress))
            ActiveFault := IIF(retry == NULL,NULL,BasicFaultFrame{fault:Exception,fault:ReportedLine,retry,fault:SourceOffset})
        ENDIF
    END METHOD
END CLASS
