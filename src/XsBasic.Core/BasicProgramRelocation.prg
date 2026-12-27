USING System.Linq
NAMESPACE XsBasic.Core

// Raw edits can change token counts or line numbers. Retained interpreter
// addresses refer to the same guest byte when it remains a token boundary.
INTERNAL SEALED CLASS BasicProgramRelocation
    PRIVATE INITONLY _before AS BasicProgram
    PRIVATE INITONLY _after AS BasicProgram
    PRIVATE INITONLY _oldImage AS BasicProgramImage
    PRIVATE INITONLY _newImage AS BasicProgramImage

    PUBLIC CONSTRUCTOR(before AS BasicProgram, after AS BasicProgram)
        _before := before
        _after := after
        _oldImage := BasicProgramImage{before}
        _newImage := BasicProgramImage{after}
    END CONSTRUCTOR

    PUBLIC METHOD Map(address AS BasicAddress?) AS BasicAddress?
        IF address == NULL .OR. address:LineNumber < 0
            RETURN address
        ENDIF
        VAR entry := _before:FindLine(address:LineNumber)
        IF entry == NULL .OR. address:TokenIndex > entry:ExecutionTokens:Count
            RETURN NULL
        ENDIF
        VAR offset := IIF(address:TokenIndex == entry:ExecutionTokens:Count,entry:Encoded:Length,entry:ExecutionTokens[address:TokenIndex]:EncodedOffset)
        IF offset < 0
            RETURN NULL
        ENDIF
        VAR pointer := _oldImage:BodyAddresses[entry:Number]+offset
        FOREACH candidate AS BasicProgramLine IN _after:ExecutionLines
            VAR relative := pointer-_newImage:BodyAddresses[candidate:Number]
            IF relative >= 0 .AND. relative <= candidate:Encoded:Length
                IF relative == candidate:Encoded:Length
                    RETURN BasicAddress{candidate:Number,candidate:ExecutionTokens:Count,address:NextItemsToSkip,address:EntersLine}
                ENDIF
                FOR VAR index := 0 UPTO candidate:ExecutionTokens:Count-1
                    IF candidate:ExecutionTokens[index]:EncodedOffset == relative
                        RETURN BasicAddress{candidate:Number,index,address:NextItemsToSkip,address:EntersLine}
                    ENDIF
                NEXT
                RETURN NULL
            ENDIF
        NEXT
        RETURN NULL
    END METHOD

    PUBLIC METHOD PreservesBody(bodyAddress AS INT) AS LOGIC
        FOREACH entry AS BasicProgramLine IN _before:ExecutionLines
            IF _oldImage:BodyAddresses[entry:Number] == bodyAddress
                FOREACH candidate AS BasicProgramLine IN _after:ExecutionLines
                    IF _newImage:BodyAddresses[candidate:Number] == bodyAddress
                        RETURN entry:Encoded:SequenceEqual(candidate:Encoded)
                    ENDIF
                NEXT
                RETURN FALSE
            ENDIF
        NEXT
        RETURN FALSE
    END METHOD
END CLASS
