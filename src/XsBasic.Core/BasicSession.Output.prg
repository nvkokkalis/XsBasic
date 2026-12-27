USING System.IO
USING System.Threading
NAMESPACE XsBasic.Core

PUBLIC PARTIAL CLASS BasicSession
    PRIVATE METHOD ReadProgramRange(parser AS BasicParser, low OUT INT, high OUT INT) AS VOID
        low := 0
        high := 65529
        IF !AtEnd(parser) .AND. parser:Peek() != ","
            IF !parser:Match("-")
                low := ReadListingLineNumber(parser)
                IF !parser:Match("-")
                    high := low
                ELSEIF !AtEnd(parser) .AND. parser:Peek() != ","
                    high := ReadListingLineNumber(parser)
                ENDIF
            ELSEIF !AtEnd(parser) .AND. parser:Peek() != ","
                high := ReadListingLineNumber(parser)
            ENDIF
        ENDIF
    END METHOD

    PRIVATE METHOD ListProgram(parser AS BasicParser, printer AS LOGIC, cancellation AS CancellationToken) AS VOID
        ReadProgramRange(parser,OUT VAR low,OUT VAR high)
        IF !printer .AND. parser:Match(",")
            ListToDestination(parser:Expression(1):StringValue(),low,high,cancellation)
        ELSE
            RequireEnd(parser)
            VAR device := IIF(printer,(IBasicOutputDevice)_runtime:Printers:GetPort(1),(IBasicOutputDevice)_terminal)
            WriteListing(device,low,high,cancellation)
        ENDIF
    END METHOD

    PRIVATE METHOD ListToDestination(filename AS STRING, low AS INT, high AS INT, cancellation AS CancellationToken) AS VOID
        VAR deviceName := filename:Trim():ToUpperInvariant()
        SWITCH deviceName
        CASE "SCRN:"
            WriteListing(_terminal,low,high,cancellation)
        CASE "LPT1:"
        CASE "LPT2:"
        CASE "LPT3:"
            WriteListing(_runtime:Printers:GetPort(deviceName[3]-'0'),low,high,cancellation)
        OTHERWISE
            BasicProgramCodec.SaveListing(_program,FilePath(filename),low,high,cancellation)
        END SWITCH
    END METHOD

    PRIVATE METHOD WriteListing(device AS IBasicOutputDevice, low AS INT, high AS INT, cancellation AS CancellationToken) AS VOID
        FOREACH entry AS BasicProgramLine IN _program:Lines
            cancellation.ThrowIfCancellationRequested()
            IF entry:Number >= low .AND. entry:Number <= high
                _program:LastLineNumber := entry:Number
                device:WriteText(ListedLine(entry))
                device:NewLine()
            ENDIF
        NEXT
    END METHOD

    PRIVATE METHOD ExecuteLcopy(parser AS BasicParser) AS VOID
        // LCOPY is a retained no-op in the standard 3.23 reference.
        IF !AtEnd(parser)
            VAR parameter := ReadInteger(parser)
            IF parameter < 0 .OR. parameter > 255
                THROW BasicRuntimeException{5}
            ENDIF
        ENDIF
        RequireEnd(parser)
    END METHOD

    PRIVATE METHOD FinishPrinterAfterError() AS VOID
        TRY
            _runtime:Printers:FinishReady()
        CATCH ex AS IOException
            FinishUnhandledError(FileError(ex))
            _terminal:PublishSnapshot(TRUE)
        END TRY
    END METHOD
END CLASS
