USING System
USING System.Collections.Generic
USING System.Globalization
USING System.IO
USING System.Linq
USING System.Security.Cryptography
USING System.Text
USING System.Threading
NAMESPACE XsBasic.Core

PUBLIC SEALED CLASS BasicSourceException INHERIT InvalidOperationException
    PUBLIC PROPERTY Row AS INT AUTO GET
    PUBLIC PROPERTY Column AS INT AUTO GET
    PUBLIC PROPERTY BasicLine AS INT AUTO GET

    PUBLIC CONSTRUCTOR(message AS STRING, row AS INT, column AS INT, basicLine := -1 AS INT)
        SUPER(message)
        SELF:Row := row
        SELF:Column := column
        SELF:BasicLine := basicLine
    END CONSTRUCTOR
END CLASS

PUBLIC SEALED CLASS BasicSourceCanonicalizationException INHERIT InvalidOperationException
    PUBLIC CONSTRUCTOR()
        SUPER("The ASCII listing changes stored token bytes. Save as a tokenized program to preserve them exactly, or confirm the canonical ASCII listing.")
    END CONSTRUCTOR
END CLASS

PUBLIC SEALED CLASS BasicSourceSpan
    PUBLIC PROPERTY Kind AS BasicTokenKind AUTO GET
    PUBLIC PROPERTY Position AS INT AUTO GET
    PUBLIC PROPERTY Length AS INT AUTO GET

    INTERNAL CONSTRUCTOR(kind AS BasicTokenKind, position AS INT, length AS INT)
        SELF:Kind := kind
        SELF:Position := position
        SELF:Length := length
    END CONSTRUCTOR
END CLASS

// The document is a detached, read-only snapshot. An exact match with an
// original display row retains its token record, including binary constants
// that cannot be reconstructed from their canonical decimal listing.
PUBLIC SEALED CLASS BasicSourceDocument
    PRIVATE CONST EscapeMarker := (CHAR)0x241B AS CHAR
    PRIVATE INITONLY _originalRows := Dictionary<STRING,BasicProgramLine>{StringComparer.Ordinal} AS Dictionary<STRING,BasicProgramLine>
    PUBLIC PROPERTY CodePage AS BasicCodePage AUTO GET
    PUBLIC PROPERTY Text AS STRING AUTO GET
    PUBLIC PROPERTY FilePath AS STRING? AUTO GET PRIVATE SET
    PUBLIC PROPERTY FileHash AS STRING? AUTO GET PRIVATE SET
    PUBLIC PROPERTY Format AS BasicProgramFormat AUTO GET PRIVATE SET := BasicProgramFormat.Ascii

    PUBLIC CONSTRUCTOR(program AS BasicProgram)
        program:RequireReadable()
        CodePage := program:CodePage
        VAR listing := StringBuilder{}
        FOREACH entry AS BasicProgramLine IN program:Lines
            VAR row := DisplayRow(entry:Listing)
            _originalRows:Add(row,entry)
            listing:Append(row):Append(e"\r\n")
        NEXT
        Text := listing:ToString()
    END CONSTRUCTOR

    PUBLIC STATIC METHOD Open(path AS STRING, codePage AS BasicCodePage) AS BasicSourceDocument
        VAR bytes := File.ReadAllBytes(path)
        VAR document := BasicSourceDocument{BasicProgramCodec.Load(bytes,NULL,codePage)}
        document:FilePath := System.IO.Path.GetFullPath(path)
        document:FileHash := Convert.ToHexString(SHA256.HashData(bytes))
        document:Format := IIF(bytes:Length > 0 .AND. bytes[0] == 255,BasicProgramFormat.Tokenized,BasicProgramFormat.Ascii)
        RETURN document
    END METHOD

    PRIVATE METHOD DisplayRow(source AS STRING) AS STRING
        VAR result := StringBuilder{}
        FOREACH character AS CHAR IN source
            // A soft LF belongs to its numbered record. Control bytes and
            // reversible private-use byte identities also need visible forms.
            IF character == EscapeMarker .OR. (Char.IsControl(character) .AND. character != (CHAR)9) .OR. ;
                character == (CHAR)0x2028 .OR. character == (CHAR)0x2029 .OR. ;
                (character >= (CHAR)0xE080 .AND. character <= (CHAR)0xE0FF)
                VAR code := CodePage:EncodeCharacter(character)
                result:Append(EscapeMarker):Append(code:ToString("X2",CultureInfo.InvariantCulture))
            ELSE
                result:Append(character)
            ENDIF
        NEXT
        RETURN result:ToString()
    END METHOD

    PRIVATE METHOD DecodeRow(row AS STRING, rowNumber AS INT, positions OUT INT[]) AS STRING
        VAR source := StringBuilder{}
        VAR offsets := List<INT>{}
        LOCAL index := 0 AS INT
        DO WHILE index < row:Length
            offsets:Add(index)
            VAR character := row[index]
            IF character == EscapeMarker
                IF index+2 >= row:Length .OR. !Byte.TryParse(row:Substring(index+1,2),NumberStyles.AllowHexSpecifier,CultureInfo.InvariantCulture,OUT VAR code)
                    THROW BasicSourceException{"A byte escape must contain two hexadecimal digits after "+EscapeMarker:ToString()+".",rowNumber,index+1}
                ENDIF
                source:Append(CodePage:DecodeCharacter(code))
                index += 3
            ELSE
                IF !CodePage:TryEncodeCharacter(character,OUT NULL)
                    THROW BasicSourceException{"Character U+"+((INT)character):ToString("X4",CultureInfo.InvariantCulture)+" is outside code page "+CodePage:Name+".",rowNumber,index+1}
                ENDIF
                source:Append(character)
                index++
            ENDIF
        ENDDO
        offsets:Add(row:Length)
        positions := offsets:ToArray()
        RETURN source:ToString()
    END METHOD

    PUBLIC METHOD Parse(text AS STRING) AS BasicSourceDraft
        VAR replacement := BasicProgram{CodePage}
        VAR seen := HashSet<INT>{}
        USING VAR reader := StringReader{text}
        LOCAL rowNumber := 0 AS INT
        DO WHILE TRUE
            VAR row := reader:ReadLine()
            IF row == NULL
                EXIT
            ENDIF
            rowNumber++
            IF row:Trim(' ',(CHAR)9):Length == 0
                LOOP
            ENDIF
            IF _originalRows:TryGetValue(row,OUT VAR original)
                RequireUnique(seen,original:Number,rowNumber)
                replacement:StoreLine(original)
                replacement:LastLineNumber := original:Number
                LOOP
            ENDIF
            VAR source := DecodeRow(row,rowNumber,OUT VAR positions)
            LOCAL number := -1 AS INT
            TRY
                IF !BasicProgram.TryReadNumberedLine(source,OUT number,OUT NULL,CodePage)
                    THROW BasicSourceException{"Expected a numbered BASIC program line.",rowNumber,1}
                ENDIF
                RequireUnique(seen,number,rowNumber)
                VAR terminator := source:IndexOfAny(<CHAR>{(CHAR)0,(CHAR)13,(CHAR)26})
                IF terminator >= 0
                    THROW BasicSourceException{"A changed source line cannot contain a BASIC source terminator. Use a string expression such as CHR$ when required.",rowNumber,positions[terminator]+1,number}
                ENDIF
                // A number with an empty body represents an absent line in
                // a full document. Use the existing normalized edit path.
                replacement:TryEdit(source,NULL,TRUE,OUT NULL)
            CATCH ex AS BasicRuntimeException
                THROW BasicSourceException{ex:Message,rowNumber,1,number}
            END TRY
        ENDDO
        RETURN BasicSourceDraft{replacement}
    END METHOD

    PRIVATE STATIC METHOD RequireUnique(seen AS HashSet<INT>, number AS INT, row AS INT) AS VOID
        IF !seen:Add(number)
            THROW BasicSourceException{"Duplicate BASIC line "+number:ToString(CultureInfo.InvariantCulture)+".",row,1,number}
        ENDIF
    END METHOD

    PUBLIC METHOD GetLineNumber(row AS STRING) AS INT
        TRY
            VAR source := DecodeRow(row,0,OUT NULL)
            IF BasicProgram.TryReadNumberedLine(source,OUT VAR number,OUT NULL,CodePage)
                RETURN number
            ENDIF
        CATCH AS BasicSourceException
            NOP
        CATCH AS BasicRuntimeException
            NOP
        END TRY
        RETURN -1
    END METHOD

    // The lexer works in guest-byte positions. Decode the editor's visible
    // byte escapes and map every token back to the displayed text range.
    PUBLIC METHOD SyntaxSpans(row AS STRING) AS List<BasicSourceSpan>
        VAR spans := List<BasicSourceSpan>{}
        TRY
            VAR source := DecodeRow(row,0,OUT VAR positions)
            FOREACH token AS BasicToken IN BasicLexer.Tokenize(source,CodePage)
                VAR start := positions[token:Position]
                VAR following := positions[token:Position+token:Length]
                spans:Add(BasicSourceSpan{token:Kind,start,following-start})
            NEXT
        CATCH AS BasicSourceException
            // Incomplete or unrepresentable draft text is editable. Parse
            // reports an actionable row and column when applying or saving.
            NOP
        CATCH AS BasicRuntimeException
            NOP
        END TRY
        RETURN spans
    END METHOD
END CLASS

// The validated candidate exposes file operations while keeping its mutable
// program object private to the core. Installation makes a separate copy.
PUBLIC SEALED CLASS BasicSourceDraft
    INTERNAL PROPERTY Program AS BasicProgram AUTO GET
    PUBLIC PROPERTY CodePage AS BasicCodePage => Program:CodePage

    INTERNAL CONSTRUCTOR(program AS BasicProgram)
        SELF:Program := program
    END CONSTRUCTOR

    INTERNAL STATIC METHOD SameTokens(first AS BasicProgram, second AS BasicProgram) AS LOGIC
        VAR left := first:Lines:ToArray()
        VAR right := second:Lines:ToArray()
        IF left:Length != right:Length .OR. !Object.ReferenceEquals(first:CodePage,second:CodePage)
            RETURN FALSE
        ENDIF
        FOR VAR index := 0 UPTO left:Length-1
            IF left[index]:Number != right[index]:Number .OR. !left[index]:Encoded:SequenceEqual(right[index]:Encoded)
                RETURN FALSE
            ENDIF
        NEXT
        RETURN TRUE
    END METHOD

    PRIVATE STATIC METHOD SameListing(first AS BasicProgram, second AS BasicProgram) AS LOGIC
        VAR left := first:Lines:ToArray()
        VAR right := second:Lines:ToArray()
        IF left:Length != right:Length
            RETURN FALSE
        ENDIF
        FOR VAR index := 0 UPTO left:Length-1
            IF left[index]:Number != right[index]:Number .OR. left[index]:Source != right[index]:Source
                RETURN FALSE
            ENDIF
        NEXT
        RETURN TRUE
    END METHOD

    PUBLIC METHOD Save(path AS STRING, format AS BasicProgramFormat, allowCanonicalListing := FALSE AS LOGIC) AS STRING
        LOCAL content AS BYTE[]
        SWITCH format
        CASE BasicProgramFormat.Ascii
            content := BasicProgramCodec.EncodeListing(Program,0,65529,CancellationToken.None,OUT NULL)
            LOCAL restored AS BasicProgram
            TRY
                restored := BasicProgramCodec.Load(content,NULL,CodePage)
            CATCH AS BasicRuntimeException
                THROW BasicSourceException{"This source cannot be reloaded from an ASCII listing. Save as a tokenized program.",0,0}
            END TRY
            IF !SameListing(Program,restored)
                THROW BasicSourceException{"An ASCII listing would lose program source. Save as a tokenized program.",0,0}
            ENDIF
            IF !allowCanonicalListing .AND. !SameTokens(Program,restored)
                THROW BasicSourceCanonicalizationException{}
            ENDIF
        CASE BasicProgramFormat.Tokenized
            content := BasicProgramCodec.EncodeBinary(Program,format,BasicSessionOptions.DefaultOrigin)
        OTHERWISE
            THROW ArgumentOutOfRangeException{"format"}
        END SWITCH
        BasicDiskFile.WriteBytes(path,content)
        RETURN Convert.ToHexString(SHA256.HashData(content))
    END METHOD
END CLASS
