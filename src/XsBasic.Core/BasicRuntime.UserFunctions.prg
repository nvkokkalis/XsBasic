USING System
USING System.Collections.Generic
USING System.Runtime.CompilerServices
USING System.Threading
NAMESPACE XsBasic.Core

PUBLIC SEALED PARTIAL CLASS BasicRuntime
    // The existing public runtime API can supply a token list without a
    // program image. Keep such definitions in a reserved pointer entry.
    PRIVATE CONST HostedFunctionPointer := 65535 AS INT
    PRIVATE INITONLY _hostedFunctions := Dictionary<INT,List<BasicToken>>{} AS Dictionary<INT,List<BasicToken>>

    PUBLIC METHOD DefineFunction(name AS STRING, parameters AS STRING[], body AS List<BasicToken>) AS VOID
        VAR slot := Variables:FunctionSlot(name)
        VAR prefix := IIF(parameters:Length == 0,"=","("+String.Join(",",parameters)+")=")
        VAR definition := BasicLexer.Tokenize(prefix,CodePage)
        definition:AddRange(body)
        _hostedFunctions[slot] := definition
        BasicValueBytes.WriteWord(Variables:Memory:Bytes,slot,HostedFunctionPointer)
    END METHOD

    PRIVATE METHOD ResolveFunction(key AS STRING, cancellation AS CancellationToken) AS BasicParser
        VAR slot := Variables:FunctionSlot(key)
        VAR pointer := BasicValueBytes.ReadWord(Variables:Memory:Bytes,slot)
        IF pointer == 0
            THROW BasicRuntimeException{18}
        ENDIF
        IF pointer == HostedFunctionPointer .AND. _hostedFunctions:TryGetValue(slot,OUT VAR hosted)
            RETURN BasicParser{hosted,SELF,0,cancellation}
        ENDIF
        // A definition is a physical program pointer, so RENUM preserves
        // it and guest writes change the actual formula being evaluated.
        VAR dirty := GuestMemory:ProgramDirty
        VAR source := IIF(dirty,Variables:Memory:ProjectProgram(Program),Program)
        VAR image := IIF(dirty,BasicProgramImage{source,Variables:Memory:ProgramOrigin},NULL)
        FOREACH line AS BasicProgramLine IN source:ExecutionLines
            VAR body := IIF(image == NULL,Variables:Memory:BodyAddress(line:Number),image:BodyAddresses[line:Number])
            VAR offset := pointer-body
            IF offset < 0 .OR. offset > line:Encoded:Length
                LOOP
            ENDIF
            VAR tokens := line:ExecutionTokens
            FOR VAR index := 0 UPTO tokens:Count
                VAR tokenOffset := IIF(index == tokens:Count,line:Encoded:Length,tokens[index]:EncodedOffset)
                IF offset == tokenOffset
                    VAR definition := BasicParser{tokens,SELF,index,cancellation}
                    definition:ProgramBodyAddress := body
                    RETURN definition
                ENDIF
            NEXT
            EXIT
        NEXT
        THROW BasicRuntimeException{18}
    END METHOD

    PUBLIC METHOD InvokeFunction(name AS STRING, arguments AS List<BasicValue>) AS BasicValue
        RETURN InvokeFunction(name,arguments,CancellationToken.None)
    END METHOD

    PUBLIC METHOD InvokeFunction(name AS STRING, arguments AS List<BasicValue>, cancellation AS CancellationToken) AS BasicValue
        RETURN InvokeFunctionCore(name,NULL,arguments,cancellation)
    END METHOD

    INTERNAL METHOD InvokeFunction(name AS STRING, caller AS BasicParser, cancellation AS CancellationToken) AS BasicValue
        RETURN InvokeFunctionCore(name,caller,NULL,cancellation)
    END METHOD

    PRIVATE METHOD InvokeFunctionCore(name AS STRING, caller AS BasicParser?, supplied AS List<BasicValue>?, cancellation AS CancellationToken) AS BasicValue
        cancellation.ThrowIfCancellationRequested()
        TRY
            RuntimeHelpers.EnsureSufficientExecutionStack()
        CATCH AS InsufficientExecutionStackException
            THROW BasicRuntimeException{7}
        END TRY
        VAR key := Variables:Key(name)
        VAR definition := ResolveFunction(key,cancellation)
        VAR parameters := List<STRING>{}
        VAR arguments := List<BasicValue>{}
        LOCAL reserved := 6 AS INT
        LOCAL saved := NULL AS BasicSavedParameters?
        ExecutionStack:EnterTransient(reserved)
        TRY
            IF definition:Match("(")
                IF caller != NULL
                    caller:Require("(")
                ENDIF
                DO WHILE TRUE
                    IF definition:PeekKind() != BasicTokenKind.Identifier
                        THROW BasicRuntimeException{2}
                    ENDIF
                    VAR parameter := Variables:Key(definition:Take())
                    Variables:EnsureReference(BasicVariableReference{parameter,Array.Empty<INT>()})
                    VAR index := arguments:Count
                    LOCAL argument AS BasicValue
                    IF caller != NULL
                        argument := caller:Expression(1)
                    ELSE
                        IF supplied == NULL .OR. index >= supplied:Count
                            THROW BasicRuntimeException{2}
                        ENDIF
                        argument := supplied[index]
                    ENDIF
                    arguments:Add(Coerce(argument,parameter[parameter:Length-1]))
                    parameters:Add(parameter)
                    // ASGMOR saves each eight-byte FAC value and its type
                    // before proceeding to the next argument.
                    ExecutionStack:EnterTransient(10)
                    reserved += 10
                    VAR finished := IIF(caller != NULL,caller:Match(")"),arguments:Count == supplied:Count)
                    IF finished
                        definition:Require(")")
                        EXIT
                    ENDIF
                    IF caller != NULL
                        caller:Require(",")
                    ENDIF
                    definition:Require(",")
                ENDDO
            ELSEIF supplied != NULL .AND. supplied:Count != 0
                THROW BasicRuntimeException{2}
            ENDIF

            // POPASG builds the parameter table from the most recent
            // argument first. String descriptors in both parameter tables
            // and saved blocks remain roots through allocation/collection.
            FOR VAR index := arguments:Count-1 DOWNTO 0
                ExecutionStack:LeaveTransient(10)
                reserved -= 10
                VAR parameter := parameters[index]
                VAR address := Variables:Parameters:Append(parameter)
                Variables:StoreValue(address,parameter[parameter:Length-1],arguments[index])
            NEXT
            saved := Variables:Parameters:Activate(ExecutionStack)
            definition:Require("=")
            VAR result := Coerce(definition:Expression(1),key[key:Length-1])
            IF !definition:AtStatementEnd()
                THROW BasicRuntimeException{2}
            ENDIF
            // A variable descriptor in PARM1 or the scalar table cannot
            // serve as the result descriptor after restoring the caller.
            IF result:Kind == '$' .AND. result:StringDescriptorAddress >= 0
                result := BasicValue{result:Text}
            ENDIF
            RETURN Variables:FinishResult(result,arguments)
        FINALLY
            IF saved != NULL
                Variables:Parameters:Restore(saved,ExecutionStack)
            ELSE
                Variables:Parameters:DiscardBuild()
            ENDIF
            ExecutionStack:LeaveTransient(reserved)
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
