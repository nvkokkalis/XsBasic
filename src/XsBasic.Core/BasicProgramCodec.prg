USING System
USING System.IO
USING System.Text
USING System.Text.RegularExpressions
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
        // DOS ASCII files use CR/LF between stored lines; a bare LF can be
        // a Ctrl+Enter continuation. Modern LF and mixed-ending files are
        // also accepted when their physical lines are independently numbered.
        IF !source:Contains((CHAR)13) .OR. (eof < 0 .AND. IsNumberedPhysicalFile(source))
            USING VAR reader := StringReader{source}
            DO WHILE TRUE
                VAR line := reader:ReadLine()
                IF line == NULL
                    EXIT
                ENDIF
                LoadLine(program,line)
            ENDDO
        ELSE
            FOREACH part AS STRING IN source:Split((CHAR)13)
                LoadLine(program,IIF(part:StartsWith((CHAR)10),part:Substring(1),part))
            NEXT
        ENDIF
        RETURN program
    END METHOD

    PRIVATE STATIC METHOD IsNumberedPhysicalFile(source AS STRING) AS LOGIC
        USING VAR reader := StringReader{source}
        DO WHILE TRUE
            VAR line := reader:ReadLine()
            IF line == NULL
                RETURN TRUE
            ENDIF
            IF !String.IsNullOrWhiteSpace(line) .AND. !Regex.IsMatch(line,"^\s*[0-9]+\s*[A-Za-z?']")
                RETURN FALSE
            ENDIF
        ENDDO
    END METHOD

    PRIVATE STATIC METHOD LoadLine(program AS BasicProgram, line AS STRING) AS VOID
        IF !String.IsNullOrWhiteSpace(line) .AND. !program:TryEdit(line)
            THROW BasicRuntimeException{"Direct statement in file"}
        ENDIF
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
