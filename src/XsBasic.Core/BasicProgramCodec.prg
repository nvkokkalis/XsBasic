USING System
USING System.Collections.Generic
USING System.IO
USING System.Text
USING System.Text.RegularExpressions
USING System.Threading
NAMESPACE XsBasic.Core

PUBLIC ENUM BasicProgramFormat
    Ascii
    Tokenized
    @@Protected
END ENUM

PUBLIC STATIC CLASS BasicProgramCodec
    // Default BASIC program storage begins with a zero byte at 126D. The
    // first link is at 126E. Loading reconstructs links regardless of origin.
    PRIVATE CONST ProgramOrigin := 0x126E AS INT

    PUBLIC STATIC METHOD Load(path AS STRING) AS BasicProgram
        VAR bytes := File.ReadAllBytes(path)
        IF bytes:Length > 0
            IF bytes[0] == 0xFF
                RETURN ReadBinary(bytes,bytes)
            ELSEIF bytes[0] == 0xFE
                RETURN ReadBinary(BasicProtectedProgram.Decode(bytes),bytes)
            ENDIF
        ENDIF
        RETURN ReadAscii(bytes,BasicProgram{})
    END METHOD

    INTERNAL STATIC METHOD Merge(program AS BasicProgram, path AS STRING) AS BasicProgram
        program:RequireReadable()
        VAR bytes := File.ReadAllBytes(path)
        IF bytes:Length > 0 .AND. (bytes[0] == 0xFF .OR. bytes[0] == 0xFE)
            THROW BasicRuntimeException{54}
        ENDIF
        // Replay the ASCII edits on a copy, including numbered deletions.
        RETURN ReadAscii(bytes,program:CopyProgram())
    END METHOD

    PRIVATE STATIC METHOD ReadAscii(bytes AS BYTE[], program AS BasicProgram) AS BasicProgram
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
                LoadLine(program,line)
            ENDDO
        ELSE
            FOREACH part AS STRING IN source:Split((CHAR)13)
                LoadLine(program,IIF(part:StartsWith((CHAR)10),part:Substring(1),part))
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
            IF !String.IsNullOrWhiteSpace(line) .AND. !Regex.IsMatch(line,"^\s*[0-9]+\s*[A-Za-z?']")
                RETURN FALSE
            ENDIF
        ENDDO
    END METHOD

    PRIVATE STATIC METHOD LoadLine(program AS BasicProgram, line AS STRING) AS VOID
        IF !String.IsNullOrWhiteSpace(line) .AND. !program:TryEdit(line)
            THROW BasicRuntimeException{"Direct statement in file"}
        ENDIF
    END METHOD

    PUBLIC STATIC METHOD SaveAscii(program AS BasicProgram, path AS STRING) AS VOID
        Save(program,path,BasicProgramFormat.Ascii)
    END METHOD

    PUBLIC STATIC METHOD Save(program AS BasicProgram, path AS STRING, format AS BasicProgramFormat) AS VOID
        IF format != BasicProgramFormat.@@Protected
            program:RequireReadable()
        ENDIF
        SWITCH format
        CASE BasicProgramFormat.Ascii
            SaveListing(program,path,0,65529,CancellationToken.None)
        CASE BasicProgramFormat.Tokenized
            WriteFile(path,BuildBinary(program))
        CASE BasicProgramFormat.@@Protected
            WriteFile(path,BasicProtectedProgram.Encode(BuildBinary(program)))
        OTHERWISE
            THROW ArgumentOutOfRangeException{"format"}
        END SWITCH
    END METHOD

    INTERNAL STATIC METHOD SaveListing(program AS BasicProgram, path AS STRING, low AS INT, high AS INT, cancellation AS CancellationToken) AS VOID
        program:RequireReadable()
        VAR contents := StringBuilder{}
        VAR last := program:LastLineNumber
        FOREACH entry AS BasicProgramLine IN program:Lines
            cancellation.ThrowIfCancellationRequested()
            IF entry:Number >= low .AND. entry:Number <= high
                contents:Append(entry:Listing):Append(e"\r\n")
                last := entry:Number
            ENDIF
        NEXT
        contents:Append((CHAR)26)
        WriteFile(path,BasicText.Encode(contents:ToString()))
        program:LastLineNumber := last
    END METHOD

    PRIVATE STATIC METHOD BuildBinary(program AS BasicProgram) AS BYTE[]
        VAR bytes := List<BYTE>{}
        bytes:Add(0xFF)
        FOREACH entry AS BasicProgramLine IN program:ExecutionLines
            VAR nextAddress := ProgramOrigin+bytes:Count-1+4+entry:Encoded:Length+1
            IF nextAddress > 65534
                THROW BasicRuntimeException{7}
            ENDIF
            BasicProgramTokens.WriteWord(bytes,nextAddress)
            BasicProgramTokens.WriteWord(bytes,entry:Number)
            bytes:AddRange(entry:Encoded)
            bytes:Add(0)
        NEXT
        BasicProgramTokens.WriteWord(bytes,0)
        bytes:Add(0x1A)
        RETURN bytes:ToArray()
    END METHOD

    PRIVATE STATIC METHOD WriteFile(filename AS STRING, bytes AS BYTE[]) AS VOID
        // Construct and validate the complete representation before writing.
        // Replace the target only after a successful write in its directory.
        VAR destination := Path.GetFullPath(filename)
        VAR temporary := Path.Combine(Path.GetDirectoryName(destination) ?? "",".xsbasic-"+Guid.NewGuid():ToString("N")+".tmp")
        TRY
            File.WriteAllBytes(temporary,bytes)
            File.Move(temporary,destination,TRUE)
        FINALLY
            IF File.Exists(temporary)
                File.Delete(temporary)
            ENDIF
        END TRY
    END METHOD
END CLASS
