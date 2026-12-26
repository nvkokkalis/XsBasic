USING System
USING System.Collections.Generic
USING System.Text
NAMESPACE XsBasic.Core

INTERNAL SEALED CLASS BasicDataItem
    PUBLIC PROPERTY LineNumber AS INT AUTO GET
    PUBLIC PROPERTY Text AS STRING AUTO GET
    PUBLIC CONSTRUCTOR(lineNumber AS INT, text AS STRING)
        SELF:LineNumber := lineNumber
        SELF:Text := text
    END CONSTRUCTOR
END CLASS

PUBLIC PARTIAL CLASS BasicSession
    PRIVATE METHOD DefineTypes(parser AS BasicParser, keyword AS STRING) AS VOID
        VAR kind := IIF(keyword == "DEFINT",'%',IIF(keyword == "DEFSTR",'$',IIF(keyword == "DEFDBL",'#','!')))
        REPEAT
            VAR first := parser:Take()
            VAR last := first
            IF parser:Match("-")
                last := parser:Take()
            ENDIF
            IF first:Length != 1 .OR. last:Length != 1
                THROW InvalidOperationException{"Syntax error"}
            ENDIF
            _variables:DefineType(first[0],last[0],kind)
        UNTIL !parser:Match(",")
    END METHOD

    PRIVATE METHOD DataItems() AS List<BasicDataItem>
        VAR items := List<BasicDataItem>{}
        FOREACH line AS BasicProgramLine IN _program:Lines
            VAR tokens := line:Tokens
            FOR VAR index := 0 UPTO tokens:Count-1
                IF tokens[index]:Kind == BasicTokenKind.Keyword .AND. tokens[index]:Text == "DATA" .AND. (index == 0 .OR. tokens[index-1]:Text == ":")
                    VAR raw := IIF(index+1 < tokens:Count .AND. tokens[index+1]:Kind == BasicTokenKind.DataText,tokens[index+1]:Text,"")
                    AppendData(items,line:Number,raw)
                ENDIF
            NEXT
        NEXT
        RETURN items
    END METHOD

    PRIVATE STATIC METHOD AppendData(items AS List<BasicDataItem>, lineNumber AS INT, raw AS STRING) AS VOID
        LOCAL quoted := FALSE AS LOGIC
        LOCAL start := 0 AS INT
        FOR VAR index := 0 UPTO raw:Length-1
            IF raw[index] == '"'
                quoted := !quoted
            ELSEIF raw[index] == ',' .AND. !quoted
                items:Add(BasicDataItem{lineNumber,raw:Substring(start,index-start)})
                start := index+1
            ENDIF
        NEXT
        items:Add(BasicDataItem{lineNumber,raw:Substring(start)})
    END METHOD

    PRIVATE METHOD ReadData(parser AS BasicParser) AS VOID
        VAR items := DataItems()
        REPEAT
            VAR reference := parser:ReadReference()
            IF _dataIndex >= items:Count
                THROW InvalidOperationException{"Out of DATA"}
            ENDIF
            VAR item := items[_dataIndex]
            VAR kind := _variables:GetValue(reference):Kind
            VAR savedLine := _lineNumber
            LOCAL value AS BasicValue
            TRY
                value := ParseData(item:Text,kind)
            CATCH AS InvalidOperationException
                _lineNumber := item:LineNumber
                THROW InvalidOperationException{"Syntax error"}
            END TRY
            _lineNumber := savedLine
            _variables:SetValue(reference,value)
            _dataIndex++
        UNTIL !parser:Match(",")
    END METHOD

    PRIVATE STATIC METHOD ParseData(raw AS STRING, kind AS CHAR) AS BasicValue
        VAR text := raw:Trim()
        IF kind == '$'
            IF text:StartsWith(e"\"")
                VAR closing := text:IndexOf('"',1)
                IF closing < 0
                    RETURN BasicValue{text:Substring(1)}
                ENDIF
                IF text:Substring(closing+1):Trim():Length != 0
                    THROW InvalidOperationException{"Syntax error"}
                ENDIF
                RETURN BasicValue{text:Substring(1,closing-1)}
            ENDIF
            RETURN BasicValue{text}
        ENDIF
        IF text == ""
            RETURN BasicValue{0,'%'}
        ENDIF
        VAR tokens := BasicLexer.Tokenize(text)
        VAR parser := BasicParser{tokens,BasicVariables{},0}
        LOCAL sign := "" AS STRING
        IF parser:Peek() == "+" .OR. parser:Peek() == "-"
            sign := parser:Take()
        ENDIF
        IF parser:PeekKind() != BasicTokenKind.NumberLiteral
            THROW InvalidOperationException{"Syntax error"}
        ENDIF
        VAR value := BasicArithmetic.ParseLiteral(parser:Take())
        IF parser:Peek() != ""
            THROW InvalidOperationException{"Syntax error"}
        ENDIF
        RETURN IIF(sign == "",value,BasicArithmetic.Unary(sign,value))
    END METHOD

    PRIVATE METHOD RestoreData(parser AS BasicParser) AS VOID
        LOCAL target := -1 AS INT
        IF !AtEnd(parser)
            target := ReadLineNumber(parser)
            IF _program:GetLine(target) == NULL
                THROW InvalidOperationException{"Undefined line number"}
            ENDIF
        ENDIF
        RequireEnd(parser)
        VAR items := DataItems()
        _dataIndex := 0
        DO WHILE _dataIndex < items:Count .AND. items[_dataIndex]:LineNumber < target
            _dataIndex++
        ENDDO
    END METHOD
END CLASS
