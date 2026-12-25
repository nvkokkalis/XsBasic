USING System
USING System.Collections.Generic
USING System.Globalization
USING System.Text.RegularExpressions
NAMESPACE XsBasic.Core

PUBLIC CLASS BasicLexer
    PRIVATE STATIC INITONLY Pattern := Regex{e"\\s+|\"[^\"\\r\\n]*\"?|[0-9]+(?:\\.[0-9]*)?(?:[EeDd][+-]?[0-9]+)?[!#%]?|\\.[0-9]+|[A-Za-z][A-Za-z0-9.]*[$%!#]?|<>|<=|>=|.", RegexOptions.CultureInvariant} AS Regex
    PUBLIC STATIC METHOD Tokenize(source AS STRING) AS List<STRING>
        VAR result := List<STRING>{}
        FOREACH m AS Match IN Pattern:Matches(source)
            IF !String.IsNullOrWhiteSpace(m:Value)
                result:Add(m:Value)
                IF m:Value == "'" .OR. m:Value:Equals("REM", StringComparison.OrdinalIgnoreCase)
                    EXIT
                ENDIF
            ENDIF
        NEXT
        RETURN result
    END METHOD
END CLASS
