USING System
USING System.Collections.Generic
USING System.IO
USING System.Threading
NAMESPACE XsBasic.Core

INTERNAL SEALED CLASS BasicUserFunction
    PUBLIC PROPERTY Parameters AS STRING[] AUTO GET
    PUBLIC PROPERTY Body AS List<BasicToken> AUTO GET

    PUBLIC CONSTRUCTOR(parameters AS STRING[], body AS List<BasicToken>)
        SELF:Parameters := parameters
        SELF:Body := body
    END CONSTRUCTOR
END CLASS

PUBLIC SEALED CLASS BasicRuntime
    PUBLIC PROPERTY Variables AS BasicVariables AUTO GET
    PUBLIC PROPERTY Terminal AS BasicTextTerminal AUTO GET
    PUBLIC PROPERTY Printers AS BasicPrinters AUTO GET
    PUBLIC PROPERTY ErrorCode AS INT AUTO GET INTERNAL SET
    PUBLIC PROPERTY ErrorLine AS INT AUTO GET INTERNAL SET
    PUBLIC PROPERTY Random AS BasicRandom AUTO GET := BasicRandom{}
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
    END CONSTRUCTOR

    PUBLIC METHOD ClearLanguageState() AS VOID
        _functions:Clear()
        _active:Clear()
        Random:Reset()
        Terminal:Graphics:ResetDrawing()
    END METHOD

    PUBLIC METHOD DefineFunction(name AS STRING, parameters AS STRING[], body AS List<BasicToken>) AS VOID
        _functions[Variables:Key(name)] := BasicUserFunction{parameters,body}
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
            VAR value := parser:Expression(1)
            IF parser:Peek() != ""
                THROW BasicRuntimeException{2}
            ENDIF
            RETURN Coerce(value,key[key:Length-1])
        FINALLY
            _active:Remove(key)
        END TRY
    END METHOD

    PRIVATE STATIC METHOD Coerce(value AS BasicValue, kind AS CHAR) AS BasicValue
        IF kind == '$'
            value:StringValue()
            RETURN value
        ENDIF
        RETURN BasicArithmetic.NumberValue(value,kind)
    END METHOD
END CLASS
