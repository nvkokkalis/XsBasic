USING System
USING System.Collections.Generic
USING System.Text
NAMESPACE XsBasic.Core

INTERNAL SEALED CLASS BasicDataItem
    PUBLIC PROPERTY LineNumber AS INT AUTO GET
    PUBLIC PROPERTY Text AS STRING AUTO GET
    PUBLIC PROPERTY StringAddress AS INT AUTO GET
    PUBLIC CONSTRUCTOR(lineNumber AS INT, text AS STRING, stringAddress AS INT)
        SELF:LineNumber := lineNumber
        SELF:Text := text
        SELF:StringAddress := stringAddress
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
                THROW BasicRuntimeException{"Syntax error"}
            ENDIF
            _variables:DefineType(first[0],last[0],kind)
        UNTIL !parser:Match(",")
    END METHOD

    PRIVATE METHOD DataItems() AS List<BasicDataItem>
        RefreshProgram(NULL)
        VAR items := List<BasicDataItem>{}
        FOREACH line AS BasicProgramLine IN _program:ExecutionLines
            VAR tokens := line:ExecutionTokens
            FOR VAR index := 0 UPTO tokens:Count-1
                IF tokens[index]:Kind == BasicTokenKind.Keyword .AND. tokens[index]:Text == "DATA" .AND. (index == 0 .OR. tokens[index-1]:Text == ":")
                    IF index+1 < tokens:Count .AND. tokens[index+1]:Kind == BasicTokenKind.DataText
                        VAR token := tokens[index+1]
                        AppendData(items,line,token:Text,token:Position)
                    ELSE
                        items:Add(BasicDataItem{line:Number,"",-1})
                    ENDIF
                ENDIF
            NEXT
        NEXT
        RETURN items
    END METHOD

    PRIVATE METHOD AppendData(items AS List<BasicDataItem>, entry AS BasicProgramLine, raw AS STRING, sourcePosition AS INT) AS VOID
        LOCAL quoted := FALSE AS LOGIC
        LOCAL start := 0 AS INT
        FOR VAR index := 0 UPTO raw:Length-1
            IF raw[index] == '"'
                quoted := !quoted
            ELSEIF raw[index] == ',' .AND. !quoted
                items:Add(DataItem(entry,raw:Substring(start,index-start),sourcePosition+start))
                start := index+1
            ENDIF
        NEXT
        items:Add(DataItem(entry,raw:Substring(start),sourcePosition+start))
    END METHOD

    PRIVATE METHOD DataItem(entry AS BasicProgramLine, raw AS STRING, sourcePosition AS INT) AS BasicDataItem
        VAR trimmed := raw:TrimStart()
        VAR contentPosition := sourcePosition+raw:Length-trimmed:Length+IIF(trimmed:StartsWith('"'),1,0)
        VAR offset := entry:EncodedOffsetAt(contentPosition)
        VAR address := IIF(offset >= 0,_variables:Memory:BodyAddress(entry:Number)+offset,-1)
        RETURN BasicDataItem{entry:Number,raw,address}
    END METHOD

    PRIVATE METHOD ReadData(parser AS BasicParser) AS VOID
        VAR items := DataItems()
        REPEAT
            VAR reference := parser:ReadReference()
            _variables:EnsureReference(reference)
            IF _dataIndex >= items:Count
                THROW BasicRuntimeException{"Out of DATA"}
            ENDIF
            VAR item := items[_dataIndex]
            VAR kind := _variables:GetValue(reference):Kind
            VAR savedLine := _lineNumber
            LOCAL value AS BasicValue
            TRY
                value := ParseData(item:Text,kind,item:StringAddress)
            CATCH AS InvalidOperationException
                _lineNumber := item:LineNumber
                THROW BasicRuntimeException{"Syntax error"}
            END TRY
            _lineNumber := savedLine
            _variables:SetValue(reference,value)
            _dataIndex++
        UNTIL !parser:Match(",")
    END METHOD

    PRIVATE STATIC METHOD ParseData(raw AS STRING, kind AS CHAR, stringAddress := -1 AS INT) AS BasicValue
        VAR text := raw:Trim()
        IF kind == '$'
            IF text:StartsWith(e"\"")
                VAR closing := text:IndexOf('"',1)
                IF closing < 0
                    RETURN BasicValue{text:Substring(1),stringAddress}
                ENDIF
                IF text:Substring(closing+1):Trim():Length != 0
                    THROW BasicRuntimeException{"Syntax error"}
                ENDIF
                RETURN BasicValue{text:Substring(1,closing-1),stringAddress}
            ENDIF
            RETURN BasicValue{text,stringAddress}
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
            THROW BasicRuntimeException{"Syntax error"}
        ENDIF
        VAR value := BasicArithmetic.ParseLiteral(parser:Take())
        IF parser:Peek() != ""
            THROW BasicRuntimeException{"Syntax error"}
        ENDIF
        RETURN IIF(sign == "",value,BasicArithmetic.Unary(sign,value))
    END METHOD

    PRIVATE METHOD RestoreData(parser AS BasicParser) AS VOID
        RefreshProgram(NULL)
        LOCAL target := -1 AS INT
        IF !AtEnd(parser)
            target := ReadLineNumber(parser)
            IF _program:FindLine(target) == NULL
                THROW BasicRuntimeException{"Undefined line number"}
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
