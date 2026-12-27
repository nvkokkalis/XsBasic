NAMESPACE XsBasic.Core

PUBLIC PARTIAL CLASS BasicSession
    PRIVATE METHOD ExecuteClear(parser AS BasicParser) AS VOID
        VAR memory := _variables:Memory
        VAR memoryLimit := memory:TopMemory
        VAR stackBytes := memory:StackSize
        VAR changedLimits := FALSE
        // The first argument is an obsolete nonnegative integer. The second
        // and third arguments use the unsigned-word conversion (BIMISC CLEAR).
        IF !AtEnd(parser) .AND. parser:Peek() != ","
            IF ReadInteger(parser) < 0
                THROW BasicRuntimeException{5}
            ENDIF
        ENDIF
        IF parser:Match(",")
            IF !AtEnd(parser) .AND. parser:Peek() != ","
                memoryLimit := BasicArithmetic.WordValue(parser:Expression(1))
                changedLimits := TRUE
            ENDIF
            IF parser:Match(",") .AND. !AtEnd(parser)
                stackBytes := BasicArithmetic.WordValue(parser:Expression(1))
                changedLimits := TRUE
            ENDIF
        ENDIF
        RequireEnd(parser)
        IF changedLimits
            memory:Configure(memoryLimit,stackBytes)
        ENDIF
        ClearExecution()
    END METHOD
END CLASS
