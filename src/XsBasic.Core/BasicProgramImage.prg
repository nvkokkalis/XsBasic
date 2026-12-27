USING System.Collections.Generic
NAMESPACE XsBasic.Core

// The in-memory image has the same linked line records as an FF file,
// preceded by the zero byte at TXTTAB-1 and without the DOS EOF byte.
INTERNAL SEALED CLASS BasicProgramImage
    PUBLIC PROPERTY Bytes AS BYTE[] AUTO GET
    PUBLIC PROPERTY BodyAddresses AS Dictionary<INT,INT> AUTO GET

    PUBLIC CONSTRUCTOR(program AS BasicProgram, origin := BasicSessionOptions.DefaultOrigin AS INT)
        VAR encoded := List<BYTE>{}
        encoded:Add(0)
        BodyAddresses := Dictionary<INT,INT>{}
        FOREACH entry AS BasicProgramLine IN program:ExecutionLines
            VAR address := origin+encoded:Count
            VAR following := address+4+entry:Encoded:Length+1
            IF following > 65534
                THROW BasicRuntimeException{7}
            ENDIF
            BasicProgramTokens.WriteWord(encoded,following)
            BasicProgramTokens.WriteWord(encoded,entry:Number)
            BodyAddresses:Add(entry:Number,address+4)
            encoded:AddRange(entry:Encoded)
            encoded:Add(0)
        NEXT
        BasicProgramTokens.WriteWord(encoded,0)
        Bytes := encoded:ToArray()
    END CONSTRUCTOR
END CLASS
