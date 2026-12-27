USING System
USING System.Collections.Generic
USING System.IO
USING System.Threading
NAMESPACE XsBasic.Core

INTERNAL SEALED CLASS BasicUserFunction
    PUBLIC PROPERTY Parameters AS STRING[] AUTO GET
    PUBLIC PROPERTY Body AS List<BasicToken> AUTO GET
    PUBLIC PROPERTY BodyAddress AS INT AUTO GET

    PUBLIC CONSTRUCTOR(parameters AS STRING[], body AS List<BasicToken>, bodyAddress AS INT)
        SELF:Parameters := parameters
        SELF:Body := body
        SELF:BodyAddress := bodyAddress
    END CONSTRUCTOR
END CLASS

PUBLIC SEALED CLASS BasicRuntime
    PUBLIC PROPERTY Variables AS BasicVariables AUTO GET
    PUBLIC PROPERTY Terminal AS BasicTextTerminal AUTO GET
    PUBLIC PROPERTY Printers AS BasicPrinters AUTO GET
    INTERNAL PROPERTY GuestMemory AS BasicGuestMemory AUTO GET
    INTERNAL PROPERTY Numeric AS BasicNumericContext AUTO GET
    INTERNAL PROPERTY ProgramProtected AS LOGIC AUTO GET SET
    INTERNAL PROPERTY DirectMode AS LOGIC AUTO GET SET := TRUE
    PUBLIC PROPERTY ErrorCode AS INT AUTO GET INTERNAL SET
    PUBLIC PROPERTY ErrorLine AS INT AUTO GET INTERNAL SET
    PUBLIC PROPERTY Random AS BasicRandom AUTO GET := BasicRandom{}
    INTERNAL PROPERTY PersistentStackBytes AS INT AUTO GET SET
    PRIVATE _transientStackBytes AS INT
    PRIVATE INITONLY _functions := Dictionary<STRING,BasicUserFunction>{StringComparer.OrdinalIgnoreCase} AS Dictionary<STRING,BasicUserFunction>
    PRIVATE INITONLY _active := HashSet<STRING>{StringComparer.OrdinalIgnoreCase} AS HashSet<STRING>

    PUBLIC CONSTRUCTOR(variables AS BasicVariables)
        SELF(variables,BasicTextTerminal{TextReader.Null,TextWriter.Null})
    END CONSTRUCTOR

    PUBLIC CONSTRUCTOR(variables AS BasicVariables, terminal AS BasicTextTerminal)
        SELF(variables,terminal,BasicPrinters{})
    END CONSTRUCTOR

    PUBLIC CONSTRUCTOR(variables AS BasicVariables, terminal AS BasicTextTerminal, printers AS BasicPrinters)
        SELF:Variables := variables
        SELF:Terminal := terminal
        SELF:Printers := printers
        GuestMemory := BasicGuestMemory{variables,terminal:Video}
        Numeric := BasicNumericContext{terminal}
        variables:NumericContext := Numeric
    END CONSTRUCTOR

    INTERNAL METHOD RequireMemoryAccess() AS VOID
        // GIODSK PRODIR disallows these commands in protected direct mode.
        IF ProgramProtected .AND. DirectMode
            THROW BasicRuntimeException{5}
        ENDIF
    END METHOD

    PUBLIC METHOD ClearLanguageState() AS VOID
        _functions:Clear()
        _active:Clear()
        PersistentStackBytes := 0
        _transientStackBytes := 0
        Random:Reset()
        Terminal:Graphics:ResetDrawing()
    END METHOD

    PUBLIC METHOD DefineFunction(name AS STRING, parameters AS STRING[], body AS List<BasicToken>) AS VOID
        DefineFunction(name,parameters,body,-1)
    END METHOD

    INTERNAL METHOD DefineFunction(name AS STRING, parameters AS STRING[], body AS List<BasicToken>, bodyAddress AS INT) AS VOID
        _functions[Variables:Key(name)] := BasicUserFunction{parameters,body,bodyAddress}
    END METHOD

    INTERNAL METHOD RefreshProgramFunctions(relocation AS BasicProgramRelocation) AS VOID
        VAR changed := List<STRING>{}
        FOREACH entry AS KeyValuePair<STRING,BasicUserFunction> IN _functions
            IF entry.Value:BodyAddress >= 0 .AND. !relocation:PreservesBody(entry.Value:BodyAddress)
                changed:Add(entry.Key)
            ENDIF
        NEXT
        FOREACH functionName AS STRING IN changed
            _functions:Remove(functionName)
        NEXT
    END METHOD

    INTERNAL METHOD RequireStack(additionalBytes AS INT) AS VOID
        Variables:Memory:RequireStack(PersistentStackBytes+_transientStackBytes+additionalBytes)
    END METHOD

    INTERNAL METHOD EnterStack(count AS INT) AS VOID
        RequireStack(count)
        _transientStackBytes += count
    END METHOD

    INTERNAL METHOD LeaveStack(count AS INT) AS VOID
        _transientStackBytes -= count
    END METHOD

    PUBLIC METHOD InvokeFunction(name AS STRING, arguments AS List<BasicValue>) AS BasicValue
        RETURN InvokeFunction(name,arguments,CancellationToken.None)
    END METHOD

    PUBLIC METHOD InvokeFunction(name AS STRING, arguments AS List<BasicValue>, cancellation AS CancellationToken) AS BasicValue
        VAR key := Variables:Key(name)
        IF !_functions:TryGetValue(key,OUT VAR definition)
            THROW BasicRuntimeException{18}
        ENDIF
        IF definition:Parameters:Length != arguments:Count
            THROW BasicRuntimeException{2}
        ENDIF
        IF !_active:Add(key)
            THROW BasicRuntimeException{7}
        ENDIF
        TRY
            VAR bindings := Dictionary<STRING,BasicValue>{StringComparer.OrdinalIgnoreCase}
            FOR VAR index := 0 UPTO arguments:Count-1
                VAR parameter := Variables:Key(definition:Parameters[index])
                bindings[parameter] := Coerce(arguments[index],parameter[parameter:Length-1])
            NEXT
            VAR parser := BasicParser{definition:Body,SELF,0,bindings,cancellation}
            parser:ProgramBodyAddress := definition:BodyAddress
            VAR value := parser:Expression(1)
            IF parser:Peek() != ""
                THROW BasicRuntimeException{2}
            ENDIF
            RETURN Coerce(value,key[key:Length-1])
        FINALLY
            _active:Remove(key)
        END TRY
    END METHOD

    PRIVATE METHOD Coerce(value AS BasicValue, kind AS CHAR) AS BasicValue
        IF kind == '$'
            value:StringValue()
            RETURN value
        ENDIF
        RETURN BasicArithmetic.NumberValue(value,kind,Numeric)
    END METHOD
END CLASS
