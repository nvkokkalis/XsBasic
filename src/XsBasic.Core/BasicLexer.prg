USING System
USING System.Collections.Generic
USING System.Text.RegularExpressions
NAMESPACE XsBasic.Core

PUBLIC STATIC CLASS BasicLexer
    PRIVATE STATIC INITONLY Pattern := Regex{e"\\G(?:(?<space>[ \\t\\n]+)|(?<str>\"[^\"\\r\\x00]*\"?)|(?<go>GO[ \\t\\n]+(?:TO|SUB)(?![A-Za-z0-9.]))|(?<radix>&(?:H[0-9A-F]*|O?[0-7]*))|(?<num>(?:[0-9]+(?:\\.[0-9]*)?|\\.[0-9]*)(?:[ED][+-]?[0-9]+)?[!#%]?)|(?<word>[A-Z][A-Z0-9.]*[$%!#]?)|(?<rel><>|><|<=|=<|>=|=>)|(?<other>.))",RegexOptions.IgnoreCase | RegexOptions.CultureInvariant} AS Regex

    PUBLIC STATIC METHOD Tokenize(source AS STRING) AS List<BasicToken>
        RETURN Tokenize(source,NULL)
    END METHOD

    // Stored numeric values must survive listing even if their printed
    // decimal representation rounds away low MBF mantissa bits.
    INTERNAL STATIC METHOD Tokenize(source AS STRING, literals AS IReadOnlyDictionary<INT,BasicToken>?) AS List<BasicToken>
        VAR result := List<BasicToken>{}
        LOCAL position := 0 AS INT
        DO WHILE position < source:Length
            IF literals != NULL .AND. literals:TryGetValue(position,OUT VAR literal)
                result:Add(literal)
                position += literal:Length
                LOOP
            ENDIF
            IF source[position] == (CHAR)0 .OR. source[position] == (CHAR)26
                EXIT
            ENDIF
            VAR matched := Pattern:Match(source,position)
            IF !matched:Success
                EXIT
            ENDIF
            position += matched:Length
            IF matched:Groups["space"]:Success
                LOOP
            ENDIF
            VAR text := matched:Value
            VAR upper := text:ToUpperInvariant()
            LOCAL kind := BasicTokenKind.Unknown AS BasicTokenKind
            IF matched:Groups["str"]:Success
                kind := BasicTokenKind.StringLiteral
            ELSEIF matched:Groups["num"]:Success .OR. matched:Groups["radix"]:Success
                kind := BasicTokenKind.NumberLiteral
            ELSEIF matched:Groups["go"]:Success
                kind := BasicTokenKind.Keyword
                text := IIF(upper:EndsWith("TO"),"GOTO","GOSUB")
            ELSEIF matched:Groups["word"]:Success
                text := upper
                IF IsWordOperator(upper)
                    kind := BasicTokenKind.Operator
                ELSEIF BasicKeywords.Contains(upper)
                    kind := BasicTokenKind.Keyword
                ELSE
                    VAR prefix := IIF(upper:StartsWith("FN"),2,IIF(upper:StartsWith("USR"),3,0))
                    IF prefix > 0 .AND. prefix < text:Length
                        result:Add(BasicToken{BasicTokenKind.Keyword,text:Substring(0,prefix),matched:Index,prefix})
                        position := matched:Index+prefix
                        LOOP
                    ENDIF
                    VAR bare := upper:TrimEnd('$','%','!','#')
                    kind := IIF(BasicKeywords.Contains(bare),BasicTokenKind.Keyword,BasicTokenKind.Identifier)
                ENDIF
            ELSEIF text == "?"
                text := "PRINT"
                kind := BasicTokenKind.Keyword
            ELSEIF text == "'"
                kind := BasicTokenKind.Keyword
            ELSEIF matched:Groups["rel"]:Success .OR. "+-*/\^=<>":Contains(text)
                kind := BasicTokenKind.Operator
            ELSEIF ":;,()[]#":Contains(text)
                kind := BasicTokenKind.Separator
            ENDIF
            result:Add(BasicToken{kind,text,matched:Index,matched:Length})
            IF kind == BasicTokenKind.Keyword .AND. (text == "REM" .OR. text == "'")
                IF position < source:Length
                    result:Add(BasicToken{BasicTokenKind.Comment,source:Substring(position),position,source:Length-position})
                ENDIF
                EXIT
            ENDIF
            IF kind == BasicTokenKind.Keyword .AND. text == "DATA"
                VAR dataStart := position
                LOCAL quoted := FALSE AS LOGIC
                DO WHILE position < source:Length
                    VAR ch := source[position]
                    IF ch == '"'
                        quoted := !quoted
                    ELSEIF ch == ':' .AND. !quoted
                        EXIT
                    ELSEIF ch == (CHAR)0 .OR. (ch == (CHAR)26 .AND. literals == NULL)
                        EXIT
                    ENDIF
                    position++
                ENDDO
                IF position > dataStart
                    result:Add(BasicToken{BasicTokenKind.DataText,source:Substring(dataStart,position-dataStart),dataStart,position-dataStart})
                ENDIF
            ENDIF
        ENDDO
        RETURN result
    END METHOD

    PRIVATE STATIC METHOD IsWordOperator(s AS STRING) AS LOGIC
        RETURN s == "AND" .OR. s == "OR" .OR. s == "XOR" .OR. s == "EQV" .OR. s == "IMP" .OR. s == "NOT" .OR. s == "MOD"
    END METHOD
END CLASS
