USING System
USING System.IO
USING System.Text
NAMESPACE XsBasic.Core

PUBLIC STATIC CLASS BasicProgramCodec
    PRIVATE STATIC METHOD DosEncoding() AS Encoding
        Encoding.RegisterProvider(CodePagesEncodingProvider.Instance)
        RETURN Encoding.GetEncoding(437, EncoderFallback.ExceptionFallback, DecoderFallback.ExceptionFallback)
    END METHOD

    PUBLIC STATIC METHOD Load(path AS STRING) AS BasicProgram
        VAR bytes := File.ReadAllBytes(path)
        IF bytes:Length > 0 .AND. (bytes[0] == 255 .OR. bytes[0] == 254)
            THROW InvalidOperationException{"Unsupported program file format"}
        ENDIF
        VAR program := BasicProgram{}
        VAR source := DosEncoding():GetString(bytes)
        VAR eof := source:IndexOf((CHAR)26)
        IF eof >= 0
            source := source:Substring(0,eof)
        ENDIF
        USING VAR reader := StringReader{source}
        DO WHILE TRUE
            VAR line := reader:ReadLine()
            IF line == NULL
                EXIT
            ENDIF
            IF !String.IsNullOrWhiteSpace(line) .AND. !program:TryEdit(line)
                THROW InvalidOperationException{"Direct statement in file"}
            ENDIF
        ENDDO
        RETURN program
    END METHOD

    PUBLIC STATIC METHOD SaveAscii(program AS BasicProgram, path AS STRING) AS VOID
        VAR contents := StringBuilder{}
        FOREACH entry AS KeyValuePair<INT,STRING> IN program:Lines
            contents:Append(entry:Key):Append(' '):Append(entry:Value):Append(e"\r\n")
        NEXT
        contents:Append((CHAR)26)
        File.WriteAllBytes(path,DosEncoding():GetBytes(contents:ToString()))
    END METHOD
END CLASS
