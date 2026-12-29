USING System
USING System.IO
NAMESPACE XsBasic.Core

PUBLIC SEALED PARTIAL CLASS BasicRuntime
    PUBLIC PROPERTY Variables AS BasicVariables AUTO GET
    PUBLIC PROPERTY Terminal AS BasicTextTerminal AUTO GET
    PUBLIC PROPERTY Printers AS BasicPrinters AUTO GET
    PUBLIC PROPERTY CodePage AS BasicCodePage => Variables:Memory:Options:CodePage
    INTERNAL PROPERTY GuestMemory AS BasicGuestMemory AUTO GET
    INTERNAL PROPERTY Numeric AS BasicNumericContext AUTO GET
    INTERNAL PROPERTY Program AS BasicProgram AUTO GET SET
    INTERNAL PROPERTY ProgramProtected AS LOGIC AUTO GET SET
    INTERNAL PROPERTY DirectMode AS LOGIC AUTO GET SET := TRUE
    INTERNAL PROPERTY Errors AS BasicErrorState AUTO GET := BasicErrorState{}
    INTERNAL PROPERTY DosErrors AS BasicDosErrors AUTO GET := BasicDosErrors{}
    INTERNAL PROPERTY DosEnvironment AS BasicDosEnvironment AUTO GET
    INTERNAL PROPERTY Files AS BasicFileTable AUTO GET
    INTERNAL PROPERTY Peripherals AS BasicPeripheralServices AUTO GET
    INTERNAL PROPERTY Ports AS BasicPortBus AUTO GET
    INTERNAL PROPERTY Machine AS BasicMachine AUTO GET
    INTERNAL PROPERTY Events AS BasicEventTable AUTO GET
    PUBLIC PROPERTY ErrorCode AS INT => Errors:Code
    PUBLIC PROPERTY ErrorLine AS INT => Errors:Line
    PUBLIC PROPERTY Random AS BasicRandom AUTO GET := BasicRandom{}
    INTERNAL PROPERTY ExecutionStack AS BasicExecutionStack AUTO GET

    PUBLIC CONSTRUCTOR(variables AS BasicVariables)
        SELF(variables,BasicTextTerminal{TextReader.Null,TextWriter.Null,BasicVideoProfile.Ega,variables:Memory:Options:CodePage})
    END CONSTRUCTOR

    PUBLIC CONSTRUCTOR(variables AS BasicVariables, terminal AS BasicTextTerminal)
        SELF(variables,terminal,BasicPrinters{NULL,variables:Memory:Options:CodePage})
    END CONSTRUCTOR

    PUBLIC CONSTRUCTOR(variables AS BasicVariables, terminal AS BasicTextTerminal, printers AS BasicPrinters)
        SELF:Variables := variables
        SELF:Terminal := terminal
        SELF:Printers := printers
        IF !Object.ReferenceEquals(terminal:CodePage,CodePage) .OR. !Object.ReferenceEquals(printers:CodePage,CodePage)
            THROW ArgumentException{"The session, terminal and printers must use the same code page."}
        ENDIF
        Program := BasicProgram{CodePage}
        DosEnvironment := BasicDosEnvironment{CodePage}
        ExecutionStack := BasicExecutionStack{variables:Memory}
        Numeric := BasicNumericContext{terminal,Errors}
        Peripherals := BasicPeripheralServices{variables:Memory:Options:Peripherals,DosErrors}
        TRY
            VAR source := variables:Memory:Options:Peripherals:ClockSource
            Ports := BasicPortBus{terminal,Peripherals,printers,DosErrors,source}
            GuestMemory := BasicGuestMemory{variables,terminal:Video,Ports}
            Events := BasicEventTable{source,CodePage}
            ExecutionStack:EventFrameRemoved := { index => Events:ReturnFromHandler(index) }
            terminal:Keyboard:TrapKey := { key => !DirectMode .AND. Events:HandleKey(key) }
            Peripherals:Sound:QueueDecreased := { previous,current =>
                IF !DirectMode
                    Events:NotifyPlay(previous,current)
                ENDIF
            }
            Files := BasicFileTable{variables:Memory,DosErrors,terminal,printers,Peripherals:Serial}
            Machine := BasicMachine{SELF}
        CATCH
            terminal:Keyboard:TrapKey := NULL
            Peripherals:Dispose()
            THROW
        END TRY
        variables:NumericContext := Numeric
    END CONSTRUCTOR

    INTERNAL METHOD RequireMemoryAccess() AS VOID
        // GIODSK PRODIR disallows these commands in protected direct mode.
        IF ProgramProtected .AND. DirectMode
            THROW BasicRuntimeException{5}
        ENDIF
    END METHOD

    INTERNAL METHOD ReadPen(selector AS INT) AS INT
        VAR value := Peripherals:ReadPen(selector)
        IF selector == 0 .AND. Peripherals:PenEnabled .AND. Events:TakeRequest(BasicEventTable.PenSlot)
            RETURN -1
        ENDIF
        RETURN value
    END METHOD

    INTERNAL METHOD ReadTrigger(selector AS INT) AS INT
        VAR value := Peripherals:ReadTrigger(selector)
        IF selector%2 == 0 .AND. Events:TakeRequest(BasicEventTable.FirstTrigger+selector/2)
            RETURN -1
        ENDIF
        RETURN value
    END METHOD

    PUBLIC METHOD ClearLanguageState() AS VOID
        _hostedFunctions:Clear()
        ExecutionStack:Clear()
        Events:Reset()
        Errors:Reset()
        Random:Reset()
        Terminal:Graphics:ResetDrawing()
        Peripherals:Music:Reset()
        Peripherals:SetPen(FALSE)
    END METHOD

    INTERNAL METHOD RequireStack(additionalBytes AS INT) AS VOID
        ExecutionStack:Require(additionalBytes)
    END METHOD

    INTERNAL METHOD EnterStack(count AS INT) AS VOID
        ExecutionStack:EnterTransient(count)
    END METHOD

    INTERNAL METHOD LeaveStack(count AS INT) AS VOID
        ExecutionStack:LeaveTransient(count)
    END METHOD

END CLASS
