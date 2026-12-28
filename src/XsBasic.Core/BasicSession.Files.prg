USING System
USING System.IO
USING System.Threading
NAMESPACE XsBasic.Core

PUBLIC PARTIAL CLASS BasicSession
    PRIVATE METHOD ExecuteOpen(parser AS BasicParser) AS VOID
        VAR text := parser:Expression(1):StringValue()
        LOCAL number AS INT
        LOCAL mode := BasicFileMode.Random AS BasicFileMode
        LOCAL requestedAccess AS FileAccess
        VAR sharing := BasicFileSharing.Compatibility
        VAR recordLength := BasicSessionOptions.DefaultRecordLength
        IF parser:Match(",")
            IF text:Length == 0
                THROW BasicRuntimeException{54}
            ENDIF
            SWITCH Char.ToUpperInvariant(text[0])
            CASE 'I'
                mode := BasicFileMode.@@Input
            CASE 'O'
                mode := BasicFileMode.Output
            CASE 'R'
                mode := BasicFileMode.Random
            CASE 'A'
                mode := BasicFileMode.Append
            OTHERWISE
                THROW BasicRuntimeException{54}
            END SWITCH
            number := ReadFileNumber(parser)
            parser:Require(",")
            text := parser:Expression(1):StringValue()
            requestedAccess := BasicFileTable.DefaultAccess(mode)
            IF parser:Match(",")
                recordLength := ReadRecordLength(parser)
            ENDIF
        ELSE
            IF parser:Match("FOR")
                SWITCH parser:Take():ToUpperInvariant()
                CASE "INPUT"
                    mode := BasicFileMode.@@Input
                CASE "OUTPUT"
                    mode := BasicFileMode.Output
                CASE "RANDOM"
                    mode := BasicFileMode.Random
                CASE "APPEND"
                    mode := BasicFileMode.Append
                OTHERWISE
                    THROW BasicRuntimeException{2}
                END SWITCH
            ENDIF
            requestedAccess := BasicFileTable.DefaultAccess(mode)
            IF parser:Match("ACCESS")
                requestedAccess := ReadFileAccess(parser)
            ENDIF
            IF parser:Match("SHARED")
                sharing := BasicFileSharing.Shared
            ELSEIF parser:Match("LOCK")
                sharing := (BasicFileSharing)(3 ~ (INT)ReadFileAccess(parser))
            ENDIF
            parser:Require("AS")
            number := ReadFileNumber(parser)
            IF parser:Match("LEN")
                parser:Require("=")
                recordLength := ReadRecordLength(parser)
            ENDIF
        ENDIF
        RequireEnd(parser)
        _runtime:Files:Open(number,text,mode,requestedAccess,sharing,recordLength)
    END METHOD

    PRIVATE METHOD ReadRecordLength(parser AS BasicParser) AS INT
        VAR length := ReadInteger(parser)
        IF length < 1 .OR. length > _variables:Memory:Options:MaxRecordLength
            THROW BasicRuntimeException{5}
        ENDIF
        RETURN length
    END METHOD

    PRIVATE STATIC METHOD ReadFileAccess(parser AS BasicParser) AS FileAccess
        IF parser:Match("READ")
            RETURN IIF(parser:Match("WRITE"),FileAccess.ReadWrite,FileAccess.Read)
        ENDIF
        parser:Require("WRITE")
        RETURN FileAccess.Write
    END METHOD

    PRIVATE STATIC METHOD ReadFileNumber(parser AS BasicParser) AS INT
        parser:Match("#")
        VAR number := ReadInteger(parser)
        BasicFileTable.CheckNumber(number)
        RETURN number
    END METHOD

    PRIVATE METHOD ExecuteClose(parser AS BasicParser) AS VOID
        IF AtEnd(parser)
            _runtime:Files:CloseAll()
            RETURN
        ENDIF
        REPEAT
            _runtime:Files:Close(ReadFileNumber(parser))
        UNTIL !parser:Match(",")
        RequireEnd(parser)
    END METHOD

    PRIVATE METHOD ReadOutputDevice(parser AS BasicParser) AS IBasicOutputDevice
        IF !parser:Match("#")
            RETURN _terminal:StandardOutput
        ENDIF
        VAR dataFile := _runtime:Files:GetFile(ReadInteger(parser))
        parser:Require(",")
        dataFile:RequireWrite()
        RETURN BasicFileOutput{dataFile,parser:Cancellation}
    END METHOD

    PRIVATE METHOD ReadFileInput(parser AS BasicParser, wholeLine AS LOGIC, cancellation AS CancellationToken) AS VOID
        VAR dataFile := _runtime:Files:GetFile(ReadInteger(parser))
        dataFile:RequireRead()
        parser:Require(",")
        REPEAT
            VAR reference := parser:ReadReference()
            VAR kind := PrepareInputTarget(reference,wholeLine)
            _variables:SetValue(reference,BasicFileFieldReader.Read(dataFile,kind,wholeLine,_runtime:Numeric,cancellation))
        UNTIL wholeLine .OR. !parser:Match(",")
        RequireEnd(parser)
    END METHOD

    PRIVATE METHOD ExecuteField(parser AS BasicParser) AS VOID
        VAR dataFile := _runtime:Files:GetFile(ReadFileNumber(parser))
        dataFile:RequireRandom()
        VAR offset := 0
        DO WHILE parser:Match(",")
            VAR width := (INT)ReadByteArgument(parser)
            parser:Require("AS")
            VAR reference := parser:ReadReference()
            // DSKCOM FIELD resolves PTRGET before FRCSTR and field size checks.
            _variables:EnsureReference(reference)
            IF !_variables:Key(reference:Name):EndsWith('$')
                THROW BasicRuntimeException{13}
            ENDIF
            IF offset+width > dataFile:RecordLength
                THROW BasicRuntimeException{50}
            ENDIF
            _variables:BindField(reference,dataFile:RecordAddress+offset,width)
            offset += width
        ENDDO
        // DSKCOM LOPFLD returns to NEWSTT after the last completed binding.
    END METHOD

    PRIVATE METHOD ExecuteRecordTransfer(parser AS BasicParser, writing AS LOGIC) AS VOID
        VAR dataFile := _runtime:Files:GetFile(ReadFileNumber(parser),54)
        dataFile:RequireRandom()
        LOCAL recordNumber := 0 AS INT64
        IF !AtEnd(parser)
            parser:Require(",")
            recordNumber := ReadRecordNumber(parser,BasicDataFile.MaximumRecord)
        ENDIF
        // GIO86 DPUTG dispatches a complete explicit record transfer
        // before returning to NEWSTT for its final terminator.
        dataFile:TransferRecord(writing,recordNumber,parser:Cancellation)
    END METHOD

    PRIVATE STATIC METHOD ReadRecordNumber(parser AS BasicParser, maximum AS INT64) AS INT64
        VAR value := parser:Expression(1):AsMbf(24,parser:NumericContext):AsDouble()
        VAR rounded := Math.Round(value,MidpointRounding.AwayFromZero)
        IF rounded < 1 .OR. rounded > maximum
            THROW BasicRuntimeException{63}
        ENDIF
        RETURN (INT64)rounded
    END METHOD

    PRIVATE METHOD ExecuteFileLock(parser AS BasicParser, locking AS LOGIC) AS VOID
        VAR dataFile := _runtime:Files:GetFile(ReadFileNumber(parser))
        LOCAL first := 1 AS INT64
        LOCAL last := 1 AS INT64
        VAR hasRecords := parser:Match(",")
        IF hasRecords
            IF parser:Peek() != "TO"
                first := ReadRecordNumber(parser,BasicDataFile.MaximumLockRecord)
            ENDIF
            last := first
            IF parser:Match("TO")
                last := ReadRecordNumber(parser,BasicDataFile.MaximumLockRecord)
            ENDIF
        ENDIF
        RequireEnd(parser)
        dataFile:SetLock(locking,first,last,hasRecords)
    END METHOD
END CLASS
