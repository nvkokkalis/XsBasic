USING System
USING System.Collections.Generic
USING System.Globalization
NAMESPACE XsBasic.Core

PUBLIC SEALED CLASS BasicProgramLine
    PRIVATE INITONLY _body AS BasicProgramTokens
    PUBLIC PROPERTY Number AS INT AUTO GET
    PUBLIC PROPERTY Source AS STRING => _body:Source
    PUBLIC PROPERTY Tokens AS List<BasicToken> => List<BasicToken>{_body:Tokens}
    INTERNAL PROPERTY ExecutionTokens AS List<BasicToken> => _body:Tokens
    INTERNAL PROPERTY Encoded AS BYTE[] => _body:Bytes
    INTERNAL METHOD EncodedOffsetAt(sourcePosition AS INT) AS INT
        RETURN _body:EncodedOffsetAt(sourcePosition)
    END METHOD
    INTERNAL PROPERTY Listing AS STRING => Number:ToString(CultureInfo.InvariantCulture)+IIF(Source:StartsWith((CHAR)9),""," ")+Source

    PUBLIC CONSTRUCTOR(number AS INT, source AS STRING, codePage := NULL AS BasicCodePage?)
        SELF(number,BasicProgramTokens.FromSource(source,NULL,codePage))
    END CONSTRUCTOR

    INTERNAL CONSTRUCTOR(number AS INT, body AS BasicProgramTokens)
        SELF:Number := number
        _body := body
    END CONSTRUCTOR

    INTERNAL METHOD Renumber(numbers AS IReadOnlyDictionary<INT,INT>, diagnostics AS List<STRING>) AS BasicProgramLine
        RETURN BasicProgramLine{numbers[Number],_body:RenumberReferences(Number,numbers,diagnostics)}
    END METHOD
END CLASS

PUBLIC CLASS BasicProgram
    PRIVATE _lines := SortedDictionary<INT,BasicProgramLine>{} AS SortedDictionary<INT,BasicProgramLine>
    PUBLIC PROPERTY CodePage AS BasicCodePage AUTO GET
    PUBLIC PROPERTY LastLineNumber AS INT AUTO GET INTERNAL SET
    PUBLIC PROPERTY IsProtected AS LOGIC AUTO GET INTERNAL SET

    PUBLIC CONSTRUCTOR(codePage := NULL AS BasicCodePage?)
        SELF:CodePage := codePage ?? BasicCodePage.Default
    END CONSTRUCTOR

    PUBLIC PROPERTY Lines AS IEnumerable<BasicProgramLine>
        GET
            RequireReadable()
            RETURN ExecutionLines
        END GET
    END PROPERTY
    INTERNAL PROPERTY ExecutionLines AS IEnumerable<BasicProgramLine> => _lines:Values

    PUBLIC METHOD GetLine(number AS INT) AS BasicProgramLine?
        RequireReadable()
        RETURN FindLine(number)
    END METHOD

    INTERNAL METHOD FindLine(number AS INT) AS BasicProgramLine?
        IF _lines:TryGetValue(number,OUT VAR line)
            RETURN line
        ENDIF
        RETURN NULL
    END METHOD

    PUBLIC METHOD Following(number AS INT) AS BasicProgramLine?
        RequireReadable()
        RETURN NextLine(number)
    END METHOD

    INTERNAL METHOD NextLine(number AS INT) AS BasicProgramLine?
        FOREACH line AS BasicProgramLine IN _lines:Values
            IF line:Number > number
                RETURN line
            ENDIF
        NEXT
        RETURN NULL
    END METHOD

    PUBLIC METHOD TryEdit(source AS STRING) AS LOGIC
        RETURN TryEdit(source,NULL,FALSE,OUT NULL)
    END METHOD

    INTERNAL METHOD TryEdit(source AS STRING, context AS BasicNumericContext?, automatic AS LOGIC, emptyBody OUT LOGIC) AS LOGIC
        emptyBody := FALSE
        IF !TryReadNumberedLine(source,OUT VAR number,OUT VAR body,CodePage)
            RETURN FALSE
        ENDIF
        RequireReadable()
        IF CodePage:Encode(source):Length > BasicLexer.SourceLimit
            THROW BasicRuntimeException{23}
        ENDIF
        // MAINBX removes one space except for the special line-zero case.
        IF number != 0 .AND. body:StartsWith(' ')
            body := body:Substring(1)
        ENDIF
        // MAINBX/EDENT call CRUNCH and CHRGTR before testing for a blank
        // numbered line. Discarded high-bit bytes and normalized controls
        // can leave an empty body even when the source was nonempty.
        VAR tokens := BasicProgramTokens.FromSource(body,context,CodePage)
        emptyBody := tokens:Tokens:Count == 0
        LastLineNumber := number
        IF emptyBody
            IF !automatic .AND. !_lines:Remove(number)
                THROW BasicRuntimeException{"Undefined line number"}
            ENDIF
        ELSE
            _lines[number] := BasicProgramLine{number,tokens}
        ENDIF
        RETURN TRUE
    END METHOD

    INTERNAL STATIC METHOD TryReadNumberedLine(source AS STRING, number OUT INT, body OUT STRING, codePage := NULL AS BasicCodePage?) AS LOGIC
        number := 0
        body := ""
        IF !IsNumberedLine(source)
            RETURN FALSE
        ENDIF
        VAR page := codePage ?? BasicCodePage.Default
        VAR bytes := page:Encode(source)
        VAR start := BasicLexer.SkipSpace(bytes,0)
        VAR following := BasicLexer.DigitsEnd(bytes,start)
        VAR digits := BasicLexer.WithoutNumberSpaces(BasicLexer.Slice(bytes,start,following,page))
        IF !Int32.TryParse(digits,NumberStyles.None,CultureInfo.InvariantCulture,OUT number) .OR. number > 65529
            THROW BasicRuntimeException{2}
        ENDIF
        body := source:Substring(following)
        RETURN TRUE
    END METHOD

    INTERNAL METHOD RequireReadable() AS VOID
        IF IsProtected
            THROW BasicRuntimeException{5}
        ENDIF
    END METHOD

    INTERNAL METHOD StoreLine(entry AS BasicProgramLine) AS VOID
        _lines[entry:Number] := entry
    END METHOD

    INTERNAL METHOD CopyProgram() AS BasicProgram
        VAR result := BasicProgram{CodePage}
        FOREACH entry AS BasicProgramLine IN ExecutionLines
            result:StoreLine(entry)
        NEXT
        result:LastLineNumber := LastLineNumber
        result:IsProtected := IsProtected
        RETURN result
    END METHOD

    INTERNAL METHOD DeleteRange(low AS INT, high AS INT) AS VOID
        VAR numbers := List<INT>{}
        FOREACH entry AS BasicProgramLine IN ExecutionLines
            IF entry:Number >= low .AND. entry:Number <= high
                numbers:Add(entry:Number)
            ENDIF
        NEXT
        IF numbers:Count == 0
            THROW BasicRuntimeException{5}
        ENDIF
        FOREACH number AS INT IN numbers
            _lines:Remove(number)
        NEXT
    END METHOD

    INTERNAL METHOD Renumber(first AS INT, old AS INT, increment AS INT, diagnostics AS List<STRING>) AS Dictionary<INT,INT>
        VAR numbers := Dictionary<INT,INT>{}
        LOCAL nextNumber := first AS INT
        FOREACH entry AS BasicProgramLine IN ExecutionLines
            IF entry:Number < old
                IF entry:Number >= first
                    THROW BasicRuntimeException{5}
                ENDIF
                numbers:Add(entry:Number,entry:Number)
            ELSE
                IF nextNumber > 65529
                    THROW BasicRuntimeException{5}
                ENDIF
                numbers:Add(entry:Number,nextNumber)
                nextNumber += increment
            ENDIF
        NEXT
        VAR replacement := SortedDictionary<INT,BasicProgramLine>{}
        FOREACH entry AS BasicProgramLine IN ExecutionLines
            VAR updated := entry:Renumber(numbers,diagnostics)
            replacement:Add(updated:Number,updated)
        NEXT
        // Preserve the protected flag and DOT, as RESEQ does. The original
        // records remain intact until the complete new numbering is valid.
        _lines := replacement
        RETURN numbers
    END METHOD

    INTERNAL STATIC METHOD IsNumberedLine(source AS STRING) AS LOGIC
        VAR position := 0
        DO WHILE position < source:Length .AND. (source[position] == ' ' .OR. source[position] == (CHAR)9 .OR. source[position] == (CHAR)10)
            position++
        ENDDO
        RETURN position < source:Length .AND. source[position] >= '0' .AND. source[position] <= '9'
    END METHOD

    PUBLIC METHOD Clear() AS VOID
        _lines:Clear()
        LastLineNumber := 0
        IsProtected := FALSE
    END METHOD
END CLASS
