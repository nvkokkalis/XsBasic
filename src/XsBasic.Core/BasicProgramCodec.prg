USING System
USING System.IO
USING System.Text
NAMESPACE XsBasic.Core

PUBLIC STATIC CLASS BasicProgramCodec
    PUBLIC STATIC METHOD Load(path AS STRING) AS BasicProgram
        VAR bytes := File.ReadAllBytes(path)
        IF bytes:Length > 0 .AND. (bytes[0] == 255 .OR. bytes[0] == 254)
            THROW BasicRuntimeException{"Unsupported program file format"}
        ENDIF
        VAR program := BasicProgram{}
        VAR source := BasicText.Decode(bytes)
        VAR eof := source:IndexOf((CHAR)26)
        IF eof >= 0
            source := source:Substring(0,eof)
        ENDIF
        // DOS ASCII files terminate stored lines with CR/LF. A bare LF can
        // also be part of a logical screen line entered with Ctrl+Enter.
        VAR separator := IIF(source:Contains((CHAR)13),(CHAR)13,(CHAR)10)
        FOREACH part AS STRING IN source:Split(separator)
            VAR line := IIF(separator == (CHAR)13 .AND. part:StartsWith((CHAR)10),part:Substring(1),part)
            IF !String.IsNullOrWhiteSpace(line) .AND. !program:TryEdit(line)
                THROW BasicRuntimeException{"Direct statement in file"}
            ENDIF
        NEXT
        RETURN program
    END METHOD

    PUBLIC STATIC METHOD SaveAscii(program AS BasicProgram, path AS STRING) AS VOID
        VAR contents := StringBuilder{}
        FOREACH entry AS BasicProgramLine IN program:Lines
            contents:Append(entry:Number):Append(' '):Append(entry:Source):Append(e"\r\n")
        NEXT
        contents:Append((CHAR)26)
        File.WriteAllBytes(path,BasicText.Encode(contents:ToString()))
    END METHOD
END CLASS
