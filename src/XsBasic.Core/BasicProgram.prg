USING System
USING System.Collections.Generic
USING System.Text.RegularExpressions
NAMESPACE XsBasic.Core

PUBLIC SEALED CLASS BasicProgramLine
    PUBLIC PROPERTY Number AS INT AUTO GET
    PUBLIC PROPERTY Source AS STRING AUTO GET
    PUBLIC PROPERTY Tokens AS List<BasicToken> AUTO GET

    PUBLIC CONSTRUCTOR(number AS INT, source AS STRING)
        SELF:Number := number
        SELF:Source := source
        SELF:Tokens := BasicLexer.Tokenize(source)
    END CONSTRUCTOR
END CLASS

PUBLIC CLASS BasicProgram
    PRIVATE CONST NumberedLinePattern := "^\s*([0-9]+)(.*)$" AS STRING
    PRIVATE INITONLY _lines := SortedDictionary<INT,BasicProgramLine>{} AS SortedDictionary<INT,BasicProgramLine>
    PUBLIC PROPERTY LastLineNumber AS INT AUTO GET INTERNAL SET

    PUBLIC PROPERTY Lines AS IEnumerable<BasicProgramLine>
        GET
            RETURN _lines:Values
        END GET
    END PROPERTY

    PUBLIC METHOD GetLine(number AS INT) AS BasicProgramLine?
        IF _lines:TryGetValue(number,OUT VAR line)
            RETURN line
        ENDIF
        RETURN NULL
    END METHOD

    PUBLIC METHOD Following(number AS INT) AS BasicProgramLine?
        FOREACH line AS BasicProgramLine IN _lines:Values
            IF line:Number > number
                RETURN line
            ENDIF
        NEXT
        RETURN NULL
    END METHOD

    PUBLIC METHOD TryEdit(source AS STRING) AS LOGIC
        VAR matched := Regex.Match(source,NumberedLinePattern,RegexOptions.Singleline)
        IF !matched:Success
            RETURN FALSE
        ENDIF
        IF !Int32.TryParse(matched:Groups[1]:Value, OUT VAR number) .OR. number > 65529
            THROW BasicRuntimeException{"Syntax error"}
        ENDIF
        VAR body := matched:Groups[2]:Value:TrimStart()
        IF body:Length == 0
            IF !_lines:Remove(number)
                THROW BasicRuntimeException{"Undefined line number"}
            ENDIF
        ELSE
            _lines[number] := BasicProgramLine{number,body}
        ENDIF
        LastLineNumber := number
        RETURN TRUE
    END METHOD

    INTERNAL STATIC METHOD IsNumberedLine(source AS STRING) AS LOGIC
        RETURN Regex.IsMatch(source,NumberedLinePattern,RegexOptions.Singleline)
    END METHOD

    PUBLIC METHOD Clear() AS VOID
        _lines:Clear()
        LastLineNumber := 0
    END METHOD
END CLASS
