USING System
USING System.Text
NAMESPACE XsBasic.Core

PUBLIC STATIC CLASS BasicText
    PRIVATE STATIC INITONLY _encoding := CreateEncoding() AS Encoding
    PRIVATE STATIC INITONLY _hostEncoding := Encoding.GetEncoding(437,EncoderFallback.ReplacementFallback,DecoderFallback.ExceptionFallback) AS Encoding
    PUBLIC STATIC PROPERTY DosEncoding AS Encoding => _encoding

    PRIVATE STATIC METHOD CreateEncoding() AS Encoding
        Encoding.RegisterProvider(CodePagesEncodingProvider.Instance)
        RETURN Encoding.GetEncoding(437,EncoderFallback.ExceptionFallback,DecoderFallback.ExceptionFallback)
    END METHOD

    PUBLIC STATIC METHOD Encode(value AS STRING) AS BYTE[]
        TRY
            RETURN _encoding:GetBytes(value)
        CATCH AS EncoderFallbackException
            THROW BasicRuntimeException{"Illegal function call"}
        END TRY
    END METHOD

    PUBLIC STATIC METHOD Decode(bytes AS BYTE[]) AS STRING
        RETURN _encoding:GetString(bytes)
    END METHOD

    INTERNAL STATIC METHOD EncodeHostText(value AS STRING) AS BYTE[]
        RETURN _hostEncoding:GetBytes(value)
    END METHOD

    PUBLIC STATIC METHOD Compare(left AS STRING, right AS STRING) AS INT
        VAR first := Encode(left)
        VAR second := Encode(right)
        FOR VAR index := 0 UPTO Math.Min(first:Length,second:Length)-1
            VAR difference := (INT)first[index]-(INT)second[index]
            IF difference != 0
                RETURN difference
            ENDIF
        NEXT
        RETURN first:Length-second:Length
    END METHOD
END CLASS
