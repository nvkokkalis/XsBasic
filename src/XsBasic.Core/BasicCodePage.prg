USING System
USING System.Collections.Generic
USING System.Collections.Immutable
USING System.Globalization
USING System.IO
USING System.Text
NAMESPACE XsBasic.Core

// Every guest byte occupies one UTF-16 code unit. The display mapping can
// differ from the reversible string mapping for undefined or duplicate bytes.
PUBLIC SEALED CLASS BasicCodePage
    PRIVATE CONST PrivateByteBase := 0xE000 AS INT
    PRIVATE INITONLY _characters := CHAR[]{256} AS CHAR[]
    PRIVATE INITONLY _glyphs := CHAR[]{256} AS CHAR[]
    PRIVATE INITONLY _reverse := Dictionary<CHAR,BYTE>{} AS Dictionary<CHAR,BYTE>
    PUBLIC PROPERTY Number AS INT AUTO GET
    PUBLIC PROPERTY Name AS STRING AUTO GET
    PUBLIC PROPERTY Description AS STRING AUTO GET
    PUBLIC PROPERTY Aliases AS ImmutableArray<STRING> AUTO GET
    PUBLIC PROPERTY DosEncoding AS Encoding AUTO GET

    PRIVATE STATIC INITONLY _catalog := CreateCatalog() AS SortedDictionary<INT,BasicCodePage>
    PUBLIC STATIC PROPERTY Default AS BasicCodePage => _catalog[437]
    PUBLIC STATIC PROPERTY Available AS ImmutableArray<BasicCodePage> AUTO GET := ImmutableArray.CreateRange<BasicCodePage>(_catalog:Values)

    PUBLIC STATIC METHOD CatalogText() AS STRING
        VAR listing := StringBuilder{}
        listing:AppendLine("Code page  Name                  Description / aliases")
        FOREACH page AS BasicCodePage IN Available
            listing:Append(page:Number:ToString(CultureInfo.InvariantCulture):PadLeft(5)):Append("      "):Append(page:Name:PadRight(22))
            listing:Append(page:Description):Append(" ["):Append(String.Join(", ",page:Aliases)):Append(']')
            IF page:Number == 437
                listing:Append(" (default)")
            ENDIF
            listing:AppendLine()
        NEXT
        listing:AppendLine():AppendLine("Use --codepage-file <path> for a custom UCP mapping.")
        RETURN listing:ToString()
    END METHOD

    PRIVATE CONSTRUCTOR(number AS INT, name AS STRING, description AS STRING, aliases AS STRING[], mapping AS INT[], nativeEncoding AS Encoding?)
        SELF:Number := number
        SELF:Name := name
        SELF:Description := description
        SELF:Aliases := ImmutableArray.CreateRange<STRING>(aliases)
        FOR VAR index := 0 UPTO 255
            VAR character := (CHAR)IIF(mapping[index] < 0,0xFFFD,mapping[index])
            _glyphs[index] := IIF(index >= 128 .AND. Char.IsControl(character),(CHAR)0xFFFD,character)
            IF mapping[index] < 0 .OR. _reverse:ContainsKey(character)
                character := (CHAR)(PrivateByteBase+index)
            ENDIF
            _characters[index] := character
            _reverse:Add(character,(BYTE)index)
        NEXT
        SELF:DosEncoding := nativeEncoding ?? BasicCodePageEncoding{SELF}
    END CONSTRUCTOR

    PUBLIC STATIC METHOD Get(number AS INT) AS BasicCodePage
        IF _catalog:TryGetValue(number,OUT VAR page)
            RETURN page
        ENDIF
        THROW Unsupported(number:ToString(CultureInfo.InvariantCulture))
    END METHOD

    PUBLIC STATIC METHOD Parse(spelling AS STRING) AS BasicCodePage
        VAR numericName := IIF(spelling:StartsWith("cp",StringComparison.OrdinalIgnoreCase),spelling:Substring(2),spelling)
        IF Int32.TryParse(numericName,NumberStyles.None,CultureInfo.InvariantCulture,OUT VAR number)
            RETURN Get(number)
        ENDIF
        FOREACH page AS BasicCodePage IN Available
            IF String.Equals(page:Name,spelling,StringComparison.OrdinalIgnoreCase)
                RETURN page
            ENDIF
            FOREACH aliasName AS STRING IN page:Aliases
                IF String.Equals(aliasName,spelling,StringComparison.OrdinalIgnoreCase)
                    RETURN page
                ENDIF
            NEXT
        NEXT
        TRY
            RETURN Get(Encoding.GetEncoding(spelling):CodePage)
        CATCH ex AS Exception WHEN ex IS ArgumentException .OR. ex IS NotSupportedException
            THROW Unsupported(spelling)
        END TRY
    END METHOD

    PRIVATE STATIC METHOD Unsupported(spelling AS STRING) AS ArgumentException
        RETURN ArgumentException{"Unsupported single-byte code page '"+spelling+"'. Use --list-codepages."}
    END METHOD

    PUBLIC STATIC METHOD LoadMap(path AS STRING) AS BasicCodePage
        USING VAR reader := StreamReader{path,UTF8Encoding{FALSE,TRUE}}
        VAR mapping := ReadMapping(reader,path)
        RETURN BasicCodePage{0,System.IO.Path.GetFileNameWithoutExtension(path),"Custom single-byte mapping",Array.Empty<STRING>(),mapping,NULL}
    END METHOD

    PUBLIC METHOD Encode(value AS STRING) AS BYTE[]
        TRY
            RETURN DosEncoding:GetBytes(value)
        CATCH AS EncoderFallbackException
            THROW BasicRuntimeException{5}
        END TRY
    END METHOD

    PUBLIC METHOD Decode(bytes AS BYTE[]) AS STRING
        RETURN DosEncoding:GetString(bytes)
    END METHOD

    INTERNAL METHOD DecodeCharacter(value AS BYTE) AS CHAR
        RETURN _characters[value]
    END METHOD

    INTERNAL METHOD EncodeCharacter(value AS CHAR) AS BYTE
        IF _reverse:TryGetValue(value,OUT VAR code)
            RETURN code
        ENDIF
        THROW EncoderFallbackException{"Character is outside the selected code page."}
    END METHOD

    PUBLIC METHOD TryEncodeCharacter(value AS CHAR, code OUT BYTE) AS LOGIC
        RETURN _reverse:TryGetValue(value,OUT code)
    END METHOD

    INTERNAL METHOD TryEncode(value AS STRING, bytes OUT BYTE[]) AS LOGIC
        TRY
            bytes := DosEncoding:GetBytes(value)
            RETURN Decode(bytes) == value
        CATCH AS EncoderFallbackException
            bytes := Array.Empty<BYTE>()
            RETURN FALSE
        END TRY
    END METHOD

    INTERNAL METHOD EncodeHostText(value AS STRING) AS BYTE[]
        IF Number == 437
            RETURN BasicText.EncodeHostText(value)
        ENDIF
        VAR bytes := List<BYTE>{value:Length}
        FOR VAR index := 0 UPTO value:Length-1
            VAR character := value[index]
            IF TryEncodeCharacter(character,OUT VAR code)
                bytes:Add(code)
            ELSE
                bytes:Add((BYTE)'?')
                IF Char.IsHighSurrogate(character) .AND. index+1 < value:Length .AND. Char.IsLowSurrogate(value[index+1])
                    index++
                ENDIF
            ENDIF
        NEXT
        RETURN bytes:ToArray()
    END METHOD

    PUBLIC METHOD GlyphCharacter(value AS BYTE) AS CHAR
        RETURN _glyphs[value]
    END METHOD

    PUBLIC METHOD DecodeDisplay(bytes AS BYTE[]) AS STRING
        VAR result := CHAR[]{bytes:Length}
        FOR VAR index := 0 UPTO bytes:Length-1
            result[index] := GlyphCharacter(bytes[index])
        NEXT
        RETURN String{result}
    END METHOD

    PUBLIC METHOD Compare(left AS STRING, right AS STRING) AS INT
        VAR first := Encode(left)
        VAR second := Encode(right)
        FOR VAR index := 0 UPTO Math.Min(first:Length,second:Length)-1
            VAR difference := (INT)first[index]-(INT)second[index]
            IF difference != 0
                RETURN difference
            ENDIF
        NEXT
        RETURN first:Length-second:Length
    END METHOD

    PRIVATE STATIC METHOD CreateCatalog() AS SortedDictionary<INT,BasicCodePage>
        Encoding.RegisterProvider(CodePagesEncodingProvider.Instance)
        VAR pages := SortedDictionary<INT,BasicCodePage>{}
        FOREACH info AS EncodingInfo IN Encoding.GetEncodings()
            VAR codec := Encoding.GetEncoding(info:CodePage,EncoderFallback.ExceptionFallback,DecoderFallback.ExceptionFallback)
            IF !codec:IsSingleByte
                LOOP
            ENDIF
            IF !TryProviderMapping(codec,OUT VAR mapping)
                LOOP
            ENDIF
            VAR aliases := List<STRING>{}
            aliases:Add("cp"+info:CodePage:ToString(CultureInfo.InvariantCulture))
            IF info:CodePage == 737
                aliases:Add("437G")
                aliases:Add("437GR")
            ELSEIF info:CodePage == 28597
                aliases:Add("ELOT-928")
            ENDIF
            VAR page := BasicCodePage{info:CodePage,codec:WebName,codec:EncodingName,aliases:ToArray(),mapping,IIF(info:CodePage == 437,codec,NULL)}
            pages:Add(info:CodePage,page)
        NEXT
        AddSupplement(pages,851,"IBM DOS Greek 1")
        AddSupplement(pages,853,"DOS Latin 3")
        AddSupplement(pages,856,"DOS Hebrew")
        AddSupplement(pages,868,"DOS Urdu")
        RETURN pages
    END METHOD

    PRIVATE STATIC METHOD TryProviderMapping(codec AS Encoding, mapping OUT INT[]) AS LOGIC
        mapping := INT[]{256}
        FOR VAR index := 0 UPTO 255
            TRY
                VAR decoded := codec:GetString(<BYTE>{(BYTE)index})
                IF decoded:Length != 1 .OR. Char.IsSurrogate(decoded[0]) .OR. (index < 128 .AND. decoded[0] != (CHAR)index)
                    RETURN FALSE
                ENDIF
                mapping[index] := (INT)decoded[0]
                IF mapping[index] >= PrivateByteBase+128 .AND. mapping[index] <= PrivateByteBase+255
                    RETURN FALSE
                ENDIF
            CATCH AS DecoderFallbackException
                IF index < 128
                    RETURN FALSE
                ENDIF
                mapping[index] := -1
            END TRY
        NEXT
        RETURN TRUE
    END METHOD

    PRIVATE STATIC METHOD AddSupplement(pages AS SortedDictionary<INT,BasicCodePage>, number AS INT, description AS STRING) AS VOID
        VAR name := number:ToString(CultureInfo.InvariantCulture)
        USING VAR resource := typeof(BasicCodePage):Assembly:GetManifestResourceStream("XsBasic.Core.CodePages."+name)
        IF resource == NULL
            THROW InvalidOperationException{"Missing code-page mapping "+name}
        ENDIF
        USING VAR reader := StreamReader{resource,UTF8Encoding{FALSE,TRUE}}
        pages[number] := BasicCodePage{number,"ibm"+name,description,<STRING>{"cp"+name},ReadMapping(reader,name),NULL}
    END METHOD

    PRIVATE STATIC METHOD ReadMapping(reader AS TextReader, name AS STRING) AS INT[]
        VAR values := INT[]{256}
        VAR seen := LOGIC[]{256}
        FOR VAR index := 0 UPTO 255
            values[index] := IIF(index < 128,index,-1)
        NEXT
        LOCAL lineNumber := 0 AS INT
        DO WHILE TRUE
            VAR line := reader:ReadLine()
            IF line == NULL
                EXIT
            ENDIF
            lineNumber++
            VAR comment := line:IndexOf('#')
            VAR entry := IIF(comment < 0,line,line:Substring(0,comment)):Trim()
            IF entry:Length == 0
                LOOP
            ENDIF
            VAR parts := entry:Split(':')
            IF parts:Length != 2 .OR. parts[0]:Length != 2 .OR. parts[1]:Length != 4 .OR. ;
                !Int32.TryParse(parts[0],NumberStyles.AllowHexSpecifier,CultureInfo.InvariantCulture,OUT VAR code) .OR. ;
                !Int32.TryParse(parts[1],NumberStyles.AllowHexSpecifier,CultureInfo.InvariantCulture,OUT VAR character) .OR. ;
                seen[code] .OR. Char.IsSurrogate((CHAR)character) .OR. ;
                (character >= PrivateByteBase+128 .AND. character <= PrivateByteBase+255) .OR. ;
                (code < 128 .AND. character != code .AND. !IsControlGlyph(code,character))
                THROW ArgumentException{"Invalid code-page mapping "+name+" at line "+lineNumber:ToString(CultureInfo.InvariantCulture)+"."}
            ENDIF
            seen[code] := TRUE
            IF code >= 128
                values[code] := character
            ENDIF
        ENDDO
        RETURN values
    END METHOD

    PRIVATE STATIC METHOD IsControlGlyph(code AS INT, character AS INT) AS LOGIC
        // PC-BASIC UCP files use these IBM glyphs at control positions.
        // The text codec retains the actual control bytes for BASIC syntax.
        IF code == 127
            RETURN character == 0x2302
        ENDIF
        IF code >= 32
            RETURN FALSE
        ENDIF
        VAR glyphs := <INT>{0,0x263A,0x263B,0x2665,0x2666,0x2663,0x2660,0x2022,0x25D8,0x25CB,0x25D9,0x2642,0x2640,0x266A,0x266B,0x263C,0x25BA,0x25C4,0x2195,0x203C,0x00B6,0x00A7,0x25AC,0x21A8,0x2191,0x2193,0x2192,0x2190,0x221F,0x2194,0x25B2,0x25BC}
        RETURN glyphs[code] == character
    END METHOD
END CLASS

// StreamReader/StreamWriter use the same reversible table as the language.
// Its strict encoder preserves all bytes, including unmapped table positions.
INTERNAL SEALED CLASS BasicCodePageEncoding INHERIT Encoding
    PRIVATE INITONLY _page AS BasicCodePage

    INTERNAL CONSTRUCTOR(page AS BasicCodePage)
        SUPER(page:Number)
        _page := page
    END CONSTRUCTOR

    PUBLIC OVERRIDE PROPERTY IsSingleByte AS LOGIC => TRUE
    PUBLIC OVERRIDE PROPERTY WebName AS STRING => _page:Name
    PUBLIC OVERRIDE PROPERTY EncodingName AS STRING => _page:Description

    PUBLIC OVERRIDE METHOD GetByteCount(characters AS CHAR[], index AS INT, count AS INT) AS INT
        ValidateRange(characters:Length,index,count)
        FOR VAR offset := index UPTO index+count-1
            _page:EncodeCharacter(characters[offset])
        NEXT
        RETURN count
    END METHOD

    PUBLIC OVERRIDE METHOD GetBytes(characters AS CHAR[], charIndex AS INT, charCount AS INT, bytes AS BYTE[], byteIndex AS INT) AS INT
        ValidateRange(characters:Length,charIndex,charCount)
        ValidateRange(bytes:Length,byteIndex,charCount)
        FOR VAR offset := 0 UPTO charCount-1
            bytes[byteIndex+offset] := _page:EncodeCharacter(characters[charIndex+offset])
        NEXT
        RETURN charCount
    END METHOD

    PUBLIC OVERRIDE METHOD GetCharCount(bytes AS BYTE[], index AS INT, count AS INT) AS INT
        ValidateRange(bytes:Length,index,count)
        RETURN count
    END METHOD

    PUBLIC OVERRIDE METHOD GetChars(bytes AS BYTE[], byteIndex AS INT, byteCount AS INT, characters AS CHAR[], charIndex AS INT) AS INT
        ValidateRange(bytes:Length,byteIndex,byteCount)
        ValidateRange(characters:Length,charIndex,byteCount)
        FOR VAR offset := 0 UPTO byteCount-1
            characters[charIndex+offset] := _page:DecodeCharacter(bytes[byteIndex+offset])
        NEXT
        RETURN byteCount
    END METHOD

    PUBLIC OVERRIDE METHOD GetMaxByteCount(charCount AS INT) AS INT
        ArgumentOutOfRangeException.ThrowIfNegative(charCount)
        RETURN charCount
    END METHOD

    PUBLIC OVERRIDE METHOD GetMaxCharCount(byteCount AS INT) AS INT
        ArgumentOutOfRangeException.ThrowIfNegative(byteCount)
        RETURN byteCount
    END METHOD

    PRIVATE STATIC METHOD ValidateRange(length AS INT, index AS INT, count AS INT) AS VOID
        IF index < 0 .OR. count < 0 .OR. index > length-count
            THROW ArgumentOutOfRangeException{"index or count"}
        ENDIF
    END METHOD
END CLASS
