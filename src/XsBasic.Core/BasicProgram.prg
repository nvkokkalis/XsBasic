USING System
USING System.Collections.Generic
USING System.Globalization
USING System.Text.RegularExpressions
NAMESPACE XsBasic.Core

PUBLIC CLASS BasicProgram
    PRIVATE INITONLY _lines := SortedDictionary<INT,STRING>{} AS SortedDictionary<INT,STRING>

    PUBLIC PROPERTY Lines AS IEnumerable<KeyValuePair<INT,STRING>>
        GET
            RETURN _lines
        END GET
    END PROPERTY

    PUBLIC METHOD TryEdit(source AS STRING) AS LOGIC
        VAR matched := Regex.Match(source, "^\s*([0-9]+)(.*)$")
        IF !matched:Success
            RETURN FALSE
        ENDIF
        IF !Int32.TryParse(matched:Groups[1]:Value, OUT VAR number) .OR. number > 65529
            THROW InvalidOperationException{"Syntax error"}
        ENDIF
        VAR body := matched:Groups[2]:Value:TrimStart()
        IF body:Length == 0
            IF !_lines:Remove(number)
                THROW InvalidOperationException{"Undefined line number"}
            ENDIF
        ELSE
            _lines[number] := body
        ENDIF
        RETURN TRUE
    END METHOD

    PUBLIC METHOD Clear() AS VOID
        _lines:Clear()
    END METHOD
END CLASS
