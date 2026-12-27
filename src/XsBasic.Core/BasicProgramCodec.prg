USING System
USING System.Collections.Generic
USING System.IO
USING System.Text
USING System.Threading
NAMESPACE XsBasic.Core

PUBLIC ENUM BasicProgramFormat
    Ascii
    Tokenized
    @@Protected
END ENUM

PUBLIC STATIC CLASS BasicProgramCodec
    PUBLIC STATIC METHOD Load(path AS STRING) AS BasicProgram
        RETURN Load(path,NULL)
    END METHOD

    INTERNAL STATIC METHOD Load(path AS STRING, context AS BasicNumericContext?) AS BasicProgram
        RETURN Load(File.ReadAllBytes(path),context)
    END METHOD

    INTERNAL STATIC METHOD Load(bytes AS BYTE[], context AS BasicNumericContext?) AS BasicProgram
        IF bytes:Length > 0
            IF bytes[0] == 0xFF
                RETURN ReadBinary(bytes,bytes)
            ELSEIF bytes[0] == 0xFE
                RETURN ReadBinary(BasicProtectedProgram.Decode(bytes),bytes)
            ENDIF
        ENDIF
        RETURN ReadAscii(bytes,BasicProgram{},context)
    END METHOD

    INTERNAL STATIC METHOD Merge(program AS BasicProgram, path AS STRING, context := NULL AS BasicNumericContext?) AS BasicProgram
        RETURN Merge(program,File.ReadAllBytes(path),context)
    END METHOD

    INTERNAL STATIC METHOD Merge(program AS BasicProgram, bytes AS BYTE[], context AS BasicNumericContext?) AS BasicProgram
        program:RequireReadable()
        IF bytes:Length > 0 .AND. (bytes[0] == 0xFF .OR. bytes[0] == 0xFE)
            THROW BasicRuntimeException{54}
        ENDIF
        // Replay the ASCII edits on a copy, including numbered deletions.
        RETURN ReadAscii(bytes,program:CopyProgram(),context)
    END METHOD

    PRIVATE STATIC METHOD ReadAscii(bytes AS BYTE[], program AS BasicProgram, context AS BasicNumericContext?) AS BasicProgram
        VAR source := BasicText.Decode(bytes)
        VAR eof := source:IndexOf((CHAR)26)
        IF eof >= 0
            source := source:Substring(0,eof)
        ENDIF
        // DOS ASCII files use CR/LF between stored lines; a bare LF can be
        // a Ctrl+Enter continuation. Modern LF and mixed-ending files are
        // also accepted when their physical lines are independently numbered.
        IF !source:Contains((CHAR)13) .OR. (eof < 0 .AND. IsNumberedPhysicalFile(source))
            USING VAR reader := StringReader{source}
            DO WHILE TRUE
                VAR line := reader:ReadLine()
                IF line == NULL
                    EXIT
                ENDIF
                LoadLine(program,line,context)
            ENDDO
        ELSE
            FOREACH part AS STRING IN source:Split((CHAR)13)
                LoadLine(program,IIF(part:StartsWith((CHAR)10),part:Substring(1),part),context)
            NEXT
        ENDIF
        RETURN program
    END METHOD

    PRIVATE STATIC METHOD ReadBinary(bytes AS BYTE[], originalBytes AS BYTE[]) AS BasicProgram
        VAR program := BasicProgram{}
        LOCAL position := 1 AS INT
        LOCAL previous := -1 AS INT
        DO WHILE TRUE
            VAR link := BasicProgramTokens.ReadWord(bytes,position)
            position += 2
            IF link == 0
                EXIT
            ENDIF
            // The on-disk links are absolute addresses from another session.
            // Find record boundaries by reading complete tokens (LINKER).
            VAR number := BasicProgramTokens.ReadWord(bytes,position)
            position += 2
            IF number <= previous .OR. number > 65529
                THROW BasicRuntimeException{54}
            ENDIF
            VAR body := BasicProgramTokens.Read(bytes,position,OUT VAR following)
            program:StoreLine(BasicProgramLine{number,body})
            previous := number
            position := following
        ENDDO
        IF originalBytes[0] == 0xFF
            IF !IsEofPadding(bytes,position)
                THROW BasicRuntimeException{54}
            ENDIF
        ELSE
            // Accept both the original encrypted body with a plain DOS EOF
            // and the later documented encrypted EOF plus optional plain EOF.
            IF position < bytes:Length .AND. bytes[position] == 0x1A
                position++
            ENDIF
            IF !IsEofPadding(originalBytes,position)
                THROW BasicRuntimeException{54}
            ENDIF
            program:IsProtected := TRUE
        ENDIF
        RETURN program
    END METHOD

    PRIVATE STATIC METHOD IsEofPadding(bytes AS BYTE[], position AS INT) AS LOGIC
        FOR VAR index := position UPTO bytes:Length-1
            IF bytes[index] != 0x1A
                RETURN FALSE
            ENDIF
        NEXT
        RETURN TRUE
    END METHOD

    PRIVATE STATIC METHOD IsNumberedPhysicalFile(source AS STRING) AS LOGIC
        USING VAR reader := StringReader{source}
        DO WHILE TRUE
            VAR line := reader:ReadLine()
            IF line == NULL
                RETURN TRUE
            ENDIF
            IF !String.IsNullOrWhiteSpace(line)
                IF !BasicProgram.IsNumberedLine(line)
                    RETURN FALSE
                ENDIF
                BasicProgram.TryReadNumberedLine(line,OUT NULL,OUT VAR body)
                body := body:TrimStart(' ',(CHAR)9)
                IF body:Length == 0 .OR. !(Char.IsAsciiLetter(body[0]) .OR. body[0] == '?' .OR. body[0] == (CHAR)39)
                    RETURN FALSE
                ENDIF
            ENDIF
        ENDDO
    END METHOD

    PRIVATE STATIC METHOD LoadLine(program AS BasicProgram, line AS STRING, context AS BasicNumericContext?) AS VOID
        IF !String.IsNullOrWhiteSpace(line) .AND. !program:TryEdit(line,context)
            THROW BasicRuntimeException{"Direct statement in file"}
        ENDIF
    END METHOD

    PUBLIC STATIC METHOD SaveAscii(program AS BasicProgram, path AS STRING) AS VOID
        Save(program,path,BasicProgramFormat.Ascii)
    END METHOD

    PUBLIC STATIC METHOD Save(program AS BasicProgram, path AS STRING, format AS BasicProgramFormat) AS VOID
        Save(program,path,format,BasicSessionOptions.DefaultOrigin)
    END METHOD

    INTERNAL STATIC METHOD Save(program AS BasicProgram, path AS STRING, format AS BasicProgramFormat, origin AS INT) AS VOID
        IF format == BasicProgramFormat.Ascii
            SaveListing(program,path,0,65529,CancellationToken.None)
        ELSE
            BasicDiskFile.WriteBytes(path,EncodeBinary(program,format,origin))
        ENDIF
    END METHOD

    INTERNAL STATIC METHOD EncodeBinary(program AS BasicProgram, format AS BasicProgramFormat, origin AS INT) AS BYTE[]
        IF format != BasicProgramFormat.@@Protected
            program:RequireReadable()
        ENDIF
        SWITCH format
        CASE BasicProgramFormat.Tokenized
            RETURN BuildBinary(program,origin)
        CASE BasicProgramFormat.@@Protected
            RETURN BasicProtectedProgram.Encode(BuildBinary(program,origin))
        OTHERWISE
            THROW ArgumentOutOfRangeException{"format"}
        END SWITCH
    END METHOD

    INTERNAL STATIC METHOD SaveListing(program AS BasicProgram, path AS STRING, low AS INT, high AS INT, cancellation AS CancellationToken) AS VOID
        VAR content := EncodeListing(program,low,high,cancellation,OUT VAR last)
        BasicDiskFile.WriteBytes(path,content)
        program:LastLineNumber := last
    END METHOD

    INTERNAL STATIC METHOD EncodeListing(program AS BasicProgram, low AS INT, high AS INT, cancellation AS CancellationToken, last OUT INT) AS BYTE[]
        program:RequireReadable()
        VAR contents := StringBuilder{}
        last := program:LastLineNumber
        FOREACH entry AS BasicProgramLine IN program:Lines
            cancellation.ThrowIfCancellationRequested()
            IF entry:Number >= low .AND. entry:Number <= high
                contents:Append(entry:Listing):Append(e"\r\n")
                last := entry:Number
            ENDIF
        NEXT
        contents:Append((CHAR)26)
        RETURN BasicText.Encode(contents:ToString())
    END METHOD

    PRIVATE STATIC METHOD BuildBinary(program AS BasicProgram, origin AS INT) AS BYTE[]
        VAR imageBytes := BasicProgramImage{program,origin}:Bytes
        VAR bytes := List<BYTE>{imageBytes}
        bytes[0] := 0xFF
        bytes:Add(0x1A)
        RETURN bytes:ToArray()
    END METHOD

END CLASS
