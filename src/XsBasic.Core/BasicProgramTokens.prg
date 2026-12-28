USING System
USING System.Collections.Generic
USING System.Globalization
USING System.Text
NAMESPACE XsBasic.Core

// A program line owns its disk-format tokens. Listing and executable tokens
// are projections of those bytes, including the original numeric payloads.
INTERNAL SEALED CLASS BasicProgramTokens
    INTERNAL PROPERTY Bytes AS BYTE[] AUTO GET
    INTERNAL PROPERTY Source AS STRING AUTO GET
    INTERNAL PROPERTY Tokens AS List<BasicToken> AUTO GET
    PRIVATE INITONLY _encodedOffsets AS Dictionary<INT,INT>
    PRIVATE INITONLY _codePage AS BasicCodePage

    PRIVATE CONSTRUCTOR(bytes AS BYTE[], source AS STRING, tokens AS List<BasicToken>, offsets AS Dictionary<INT,INT>, codePage AS BasicCodePage)
        SELF:Bytes := bytes
        SELF:Source := source
        SELF:Tokens := tokens
        _encodedOffsets := offsets
        _codePage := codePage
    END CONSTRUCTOR

    INTERNAL METHOD EncodedOffsetAt(sourcePosition AS INT) AS INT
        RETURN IIF(_encodedOffsets:TryGetValue(sourcePosition,OUT VAR offset),offset,-1)
    END METHOD

    INTERNAL METHOD RenumberReferences(oldNumber AS INT, numbers AS IReadOnlyDictionary<INT,INT>, diagnostics AS List<STRING>) AS BasicProgramTokens
        VAR changed := BYTE[]{Bytes:Length+1}
        Array.Copy(Bytes,changed,Bytes:Length)
        LOCAL inChain := FALSE AS LOGIC
        LOCAL chainDelete := FALSE AS LOGIC
        LOCAL modified := FALSE AS LOGIC
        FOR VAR index := 0 UPTO Tokens:Count-1
            VAR token := Tokens[index]
            IF token:Kind == BasicTokenKind.Keyword .AND. token:Text == "CHAIN"
                inChain := TRUE
                chainDelete := FALSE
            ELSEIF inChain .AND. token:Kind == BasicTokenKind.Keyword .AND. token:Text == "DELETE"
                chainDelete := TRUE
            ELSEIF token:Text == ":" .OR. token:Text == "ELSE"
                inChain := FALSE
                chainDelete := FALSE
            ELSEIF inChain .AND. token:Text == ","
                chainDelete := FALSE
            ENDIF
            IF token:LineReferenceOffset < 0 .OR. (inChain .AND. !chainDelete)
                LOOP
            ENDIF
            VAR position := token:LineReferenceOffset+1
            VAR target := ReadWord(changed,position)
            IF target == 0 .AND. index >= 2 .AND. Tokens[index-1]:Text == "GOTO" .AND. Tokens[index-2]:Text == "ERROR"
                LOOP
            ENDIF
            IF numbers:TryGetValue(target,OUT VAR replacement)
                IF replacement != target
                    changed[position] := (BYTE)(replacement & 255)
                    changed[position+1] := (BYTE)(replacement >> 8)
                    modified := TRUE
                ENDIF
            ELSE
                diagnostics:Add("Undefined line "+target:ToString(CultureInfo.InvariantCulture)+" in "+oldNumber:ToString(CultureInfo.InvariantCulture))
            ENDIF
        NEXT
        RETURN IIF(modified,Read(changed,0,OUT NULL,_codePage),SELF)
    END METHOD

    INTERNAL STATIC METHOD FromSource(source AS STRING, context := NULL AS BasicNumericContext?, codePage := NULL AS BasicCodePage?) AS BasicProgramTokens
        VAR page := codePage ?? BasicCodePage.Default
        IF page:Encode(source):Length > BasicLexer.SourceLimit
            THROW BasicRuntimeException{23}
        ENDIF
        VAR encoded := List<BYTE>{}
        VAR endOfText := source:IndexOfAny(<CHAR>{(CHAR)0,(CHAR)13,(CHAR)26})
        IF endOfText >= 0
            source := source:Substring(0,endOfText)
        ENDIF
        VAR tokens := BasicLexer.Tokenize(source,page)
        LOCAL position := 0 AS INT
        LOCAL index := 0 AS INT
        DO WHILE index < tokens:Count
            VAR token := tokens[index]
            encoded:AddRange(page:Encode(source:Substring(position,token:Position-position)))
            position := token:Position+token:Length
            VAR spelling := token:Text:ToUpperInvariant()
            SWITCH token:Kind
            CASE BasicTokenKind.NumberLiteral
                EncodeNumber(encoded,spelling,token:IsLineReference,context)
            CASE BasicTokenKind.Keyword
            CASE BasicTokenKind.Operator
                IF (spelling == "TAB" .OR. spelling == "SPC") .AND. index+1 < tokens:Count .AND. tokens[index+1]:Text == "("
                    index++
                    position := tokens[index]:Position+tokens[index]:Length
                    spelling += "("
                ENDIF
                IF token:Kind == BasicTokenKind.Operator .AND. spelling:Length == 2 .AND. "<>=":Contains(spelling[0]) .AND. "<>=":Contains(spelling[1])
                    // CHRGET skips any whitespace between relational codes.
                    FOREACH character AS CHAR IN source:Substring(token:Position,token:Length)
                        IF BasicLexer.IsSpace((BYTE)character)
                            encoded:Add((BYTE)character)
                        ELSE
                            EncodeKeyword(encoded,character:ToString(),page)
                        ENDIF
                    NEXT
                ELSE
                    EncodeKeyword(encoded,spelling,page)
                ENDIF
            CASE BasicTokenKind.Identifier
                encoded:AddRange(page:Encode(spelling))
            CASE BasicTokenKind.DataText
            CASE BasicTokenKind.Comment
            CASE BasicTokenKind.StringLiteral
                encoded:AddRange(page:Encode(token:Text))
            OTHERWISE
                FOREACH character AS BYTE IN page:Encode(token:Text)
                    // CRUNCH ignores high-bit characters outside literals
                    // and normalizes miscellaneous control characters.
                    IF character < 128
                        encoded:Add(IIF(character < 32 .AND. character != 9 .AND. character != 10,(BYTE)32,character))
                    ENDIF
                NEXT
            END SWITCH
            index++
        ENDDO
        encoded:AddRange(page:Encode(source:Substring(position)))
        IF encoded:Count > BasicLexer.EncodedLimit
            THROW BasicRuntimeException{23}
        ENDIF
        encoded:Add(0)
        RETURN Read(encoded:ToArray(),0,OUT NULL,page)
    END METHOD

    PRIVATE STATIC METHOD EncodeKeyword(bytes AS List<BYTE>, spelling AS STRING, page AS BasicCodePage) AS VOID
        IF spelling == "TAB" .OR. spelling == "SPC"
            bytes:AddRange(page:Encode(spelling))
            RETURN
        ENDIF
        IF BasicKeywords.TryGetCode(spelling,OUT VAR code)
            IF spelling == "ELSE"
                bytes:Add(0x3A)
            ELSEIF spelling == "'"
                bytes:AddRange(<BYTE>{0x3A,0x8F})
            ENDIF
            IF code > 255
                bytes:Add((BYTE)(code >> 8))
            ENDIF
            bytes:Add((BYTE)(code & 255))
            IF spelling == "WHILE"
                bytes:Add(0xE9)
            ENDIF
        ELSEIF spelling:Length > 1 .AND. "!#$%":Contains(spelling[spelling:Length-1]) .AND. BasicKeywords.TryGetCode(spelling:Substring(0,spelling:Length-1),OUT VAR baseCode)
            IF baseCode > 255
                bytes:Add((BYTE)(baseCode >> 8))
            ENDIF
            bytes:Add((BYTE)(baseCode & 255))
            bytes:Add((BYTE)spelling[spelling:Length-1])
        ELSEIF spelling:Length == 2 .AND. "<>=":Contains(spelling[0]) .AND. "<>=":Contains(spelling[1])
            EncodeKeyword(bytes,spelling:Substring(0,1),page)
            EncodeKeyword(bytes,spelling:Substring(1,1),page)
        ELSE
            bytes:AddRange(page:Encode(spelling))
        ENDIF
    END METHOD

    PRIVATE STATIC METHOD EncodeNumber(bytes AS List<BYTE>, spelling AS STRING, lineReference AS LOGIC, context AS BasicNumericContext?) AS VOID
        IF lineReference .AND. spelling == "."
            bytes:Add(0x2E)
            RETURN
        ENDIF
        IF lineReference .AND. spelling:All({ character => character >= '0' .AND. character <= '9' })
            IF !Int32.TryParse(spelling,NumberStyles.None,CultureInfo.InvariantCulture,OUT VAR number) .OR. number > 65535
                THROW BasicRuntimeException{2}
            ENDIF
            bytes:Add(0x0E)
            WriteWord(bytes,number)
            RETURN
        ENDIF
        VAR value := BasicArithmetic.ParseLiteral(spelling,context)
        IF spelling:StartsWith("&")
            bytes:Add(IIF(spelling:StartsWith("&H"),(BYTE)0x0C,(BYTE)0x0B))
            WriteWord(bytes,(INT)value:Number & 0xFFFF)
        ELSEIF value:Floating != NULL
            bytes:Add(IIF(value:Kind == '#',(BYTE)0x1F,(BYTE)0x1D))
            bytes:AddRange(value:Floating:ToBytes())
        ELSEIF value:Number >= 0 .AND. value:Number <= 10
            bytes:Add((BYTE)(0x11+(INT)value:Number))
        ELSEIF value:Number >= 0 .AND. value:Number <= 255
            bytes:Add(0x0F)
            bytes:Add((BYTE)value:Number)
        ELSE
            bytes:Add(0x1C)
            WriteWord(bytes,(INT)value:Number & 0xFFFF)
        ENDIF
    END METHOD

    INTERNAL STATIC METHOD WriteWord(bytes AS List<BYTE>, number AS INT) AS VOID
        bytes:Add((BYTE)(number & 255))
        bytes:Add((BYTE)((number >> 8) & 255))
    END METHOD

    INTERNAL STATIC METHOD ReadWord(bytes AS BYTE[], position AS INT) AS INT
        IF position < 0 .OR. position > bytes:Length-2
            THROW BasicRuntimeException{54}
        ENDIF
        RETURN (INT)bytes[position]+((INT)bytes[position+1] << 8)
    END METHOD

    INTERNAL STATIC METHOD Read(bytes AS BYTE[], start AS INT, following OUT INT, codePage := NULL AS BasicCodePage?) AS BasicProgramTokens
        VAR page := codePage ?? BasicCodePage.Default
        VAR listing := StringBuilder{}
        VAR tokens := List<BasicToken>{}
        VAR offsets := Dictionary<INT,INT>{}
        LOCAL position := start AS INT
        LOCAL lineReference := FALSE AS LOGIC
        // GWLIST TEMPA: special character, alphanumeric, or reserved word.
        LOCAL previous := 0 AS INT
        DO WHILE position < bytes:Length .AND. position-start <= BasicLexer.EncodedLimit
            VAR code := (INT)bytes[position]
            IF code == 0
                VAR body := BYTE[]{position-start}
                Array.Copy(bytes,start,body,0,body:Length)
                following := position+1
                RETURN BasicProgramTokens{body,listing:ToString(),tokens,offsets,page}
            ENDIF
            IF code == 0x3A
                IF HasByte(bytes,position+1,0xA1)
                    position++
                    previous := 0
                    LOOP
                ENDIF
                IF HasByte(bytes,position+1,0x8F) .AND. HasByte(bytes,position+2,0xD9)
                    position += 2
                    previous := 0
                    LOOP
                ENDIF
            ENDIF
            IF code >= 0x0B .AND. code <= 0x1F
                VAR offset := position-start
                VAR value := ReadNumber(bytes,REF position,OUT VAR spelling)
                IF previous == -1
                    listing:Append(' ')
                ENDIF
                offsets[listing:Length] := offset
                VAR literal := BasicToken{BasicTokenKind.NumberLiteral,spelling,listing:Length,spelling:Length,value,IIF(code == 0x0E,offset,-1)}
                literal:EncodedOffset := offset
                literal:IsLineReference := code == 0x0E
                tokens:Add(literal)
                listing:Append(spelling)
                previous := 1
            ELSEIF code >= 0x80
                VAR offset := position-start
                position++
                IF code >= 0xFD
                    IF position >= bytes:Length
                        THROW BasicRuntimeException{54}
                    ENDIF
                    code := (code << 8)+bytes[position]
                    position++
                ENDIF
                IF !BasicKeywords.TryGetName(code,OUT VAR keywordText) .OR. keywordText == NULL
                    THROW BasicRuntimeException{54}
                ENDIF
                IF Char.IsLetter(keywordText[0])
                    IF previous != 0
                        listing:Append(' ')
                    ENDIF
                    previous := IIF(keywordText == "FN" .OR. keywordText == "USR" .OR. keywordText:EndsWith("("),0,-1)
                ELSE
                    previous := 0
                ENDIF
                offsets[listing:Length] := offset
                VAR tokenStart := listing:Length
                listing:Append(keywordText)
                VAR kind := IIF(BasicLexer.IsWordOperator(keywordText) .OR. "+-*/\^=<>":Contains(keywordText),BasicTokenKind.Operator,BasicTokenKind.Keyword)
                IF code >= 0xE6 .AND. code <= 0xE8
                    VAR nextPosition := BasicLexer.SkipSpace(bytes,position)
                    VAR nextCode := (INT)BasicLexer.At(bytes,nextPosition)
                    IF nextCode >= 0xE6 .AND. nextCode <= 0xE8 .AND. nextCode != code
                        AppendRawRange(bytes,position,nextPosition,start,listing,offsets,REF previous,page)
                        BasicKeywords.TryGetName(nextCode,OUT VAR second)
                        offsets[listing:Length] := nextPosition-start
                        listing:Append(second)
                        keywordText += second
                        position := nextPosition+1
                    ENDIF
                ENDIF
                IF keywordText:EndsWith("(")
                    AddToken(tokens,kind,keywordText:Substring(0,keywordText:Length-1),tokenStart,keywordText:Length-1,offset)
                    AddToken(tokens,BasicTokenKind.Separator,"(",listing:Length-1,1,offset)
                ELSE
                    AddToken(tokens,kind,keywordText,tokenStart,listing:Length-tokenStart,offset)
                ENDIF
                IF keywordText == "WHILE" .AND. HasByte(bytes,position,0xE9)
                    position++
                ENDIF
                lineReference := BasicKeywords.HasLineReference(keywordText)
                IF keywordText == "DATA" .OR. keywordText == "REM" .OR. keywordText == "'"
                    VAR rawStart := position
                    IF keywordText == "DATA"
                        position := BasicLexer.DataEnd(bytes,position,FALSE)
                    ELSE
                        DO WHILE BasicLexer.At(bytes,position) != 0
                            position++
                        ENDDO
                    ENDIF
                    IF position > rawStart
                        VAR sourceStart := listing:Length
                        AppendRawRange(bytes,rawStart,position,start,listing,offsets,REF previous,page)
                        VAR rawText := listing:ToString(sourceStart,listing:Length-sourceStart)
                        AddToken(tokens,IIF(keywordText == "DATA",BasicTokenKind.DataText,BasicTokenKind.Comment),rawText,sourceStart,rawText:Length,rawStart-start)
                    ENDIF
                ENDIF
            ELSEIF BasicLexer.IsSpace((BYTE)code)
                AppendRawRange(bytes,position,position+1,start,listing,offsets,REF previous,page)
                position++
            ELSE
                VAR rawStart := position
                VAR rawToken := BasicLexer.ReadToken(bytes,REF position,FALSE,lineReference,page)
                AppendRawRange(bytes,rawStart,position,start,listing,offsets,REF previous,page)
                VAR sourceStart := listing:Length-(position-rawStart)
                AddToken(tokens,rawToken:Kind,rawToken:Text,sourceStart,position-rawStart,rawStart-start)
                IF rawToken:Kind == BasicTokenKind.Identifier .OR. rawToken:Text == ":"
                    lineReference := FALSE
                ENDIF
            ENDIF
        ENDDO
        THROW BasicRuntimeException{54}
    END METHOD

    PRIVATE STATIC METHOD AddToken(tokens AS List<BasicToken>, kind AS BasicTokenKind, spelling AS STRING, sourceStart AS INT, length AS INT, encodedOffset AS INT) AS VOID
        VAR token := BasicToken{kind,spelling,sourceStart,length}
        token:EncodedOffset := encodedOffset
        tokens:Add(token)
    END METHOD

    PRIVATE STATIC METHOD AppendRawRange(bytes AS BYTE[], first AS INT, following AS INT, lineStart AS INT, listing AS StringBuilder, offsets AS Dictionary<INT,INT>, previous REF INT, page AS BasicCodePage) AS VOID
        FOR VAR index := first UPTO following-1
            AppendRaw(listing,bytes[index],REF previous,page)
            offsets[listing:Length-1] := index-lineStart
        NEXT
    END METHOD

    PRIVATE STATIC METHOD HasByte(bytes AS BYTE[], position AS INT, code AS INT) AS LOGIC
        RETURN position < bytes:Length .AND. bytes[position] == code
    END METHOD

    PRIVATE STATIC METHOD AppendRaw(listing AS StringBuilder, code AS BYTE, previous REF INT, page AS BasicCodePage) AS VOID
        VAR alphanumeric := (code >= 48 .AND. code <= 57) .OR. (code >= 65 .AND. code <= 90) .OR. (code >= 97 .AND. code <= 122) .OR. code == 46
        IF alphanumeric .AND. previous == -1
            listing:Append(' ')
        ENDIF
        listing:Append(page:DecodeCharacter(code))
        previous := IIF(alphanumeric,1,0)
    END METHOD

    PRIVATE STATIC METHOD ReadNumber(bytes AS BYTE[], position REF INT, spelling OUT STRING) AS BasicValue
        VAR code := (INT)bytes[position]
        position++
        LOCAL number AS INT
        SWITCH code
        CASE 0x0B
        CASE 0x0C
        CASE 0x0E
        CASE 0x1C
            number := ReadWord(bytes,position)
            position += 2
        CASE 0x0F
            IF position >= bytes:Length
                THROW BasicRuntimeException{54}
            ENDIF
            number := bytes[position]
            position++
        CASE 0x1D
        CASE 0x1F
            VAR length := IIF(code == 0x1D,4,8)
            IF position > bytes:Length-length
                THROW BasicRuntimeException{54}
            ENDIF
            VAR payload := BYTE[]{length}
            Array.Copy(bytes,position,payload,0,length)
            position += length
            VAR mbf := BasicMbf.FromBytes(payload)
            spelling := mbf:FormatGeneral()
            IF code == 0x1F .AND. !spelling:Contains('D')
                spelling += "#"
            ELSEIF code == 0x1D .AND. !spelling:Contains('E') .AND. !spelling:Contains('.')
                spelling += "!"
            ENDIF
            RETURN BasicValue{mbf}
        OTHERWISE
            IF code < 0x11 .OR. code > 0x1B
                THROW BasicRuntimeException{54}
            ENDIF
            number := code-0x11
        END SWITCH
        SWITCH code
        CASE 0x0B
            spelling := "&O"+Convert.ToString(number,8)
        CASE 0x0C
            spelling := "&H"+number:ToString("X",CultureInfo.InvariantCulture)
        CASE 0x1C
            spelling := IIF(number > 32767,number-65536,number):ToString(CultureInfo.InvariantCulture)
        OTHERWISE
            spelling := number:ToString(CultureInfo.InvariantCulture)
        END SWITCH
        IF code == 0x0E
            RETURN BasicValue{number,IIF(number > 32767,'!','%')}
        ENDIF
        RETURN BasicValue{IIF(number > 32767,number-65536,number),'%'}
    END METHOD
END CLASS
