USING System.IO
USING System.Threading
NAMESPACE XsBasic.Core

PUBLIC PARTIAL CLASS BasicSession
    PRIVATE METHOD ListProgram(parser AS BasicParser, device AS IBasicOutputDevice, cancellation AS CancellationToken) AS VOID
        LOCAL low := 0 AS INT
        LOCAL high := 65529 AS INT
        IF !AtEnd(parser)
            IF !parser:Match("-")
                low := ReadListingLineNumber(parser)
                IF !parser:Match("-")
                    high := low
                ELSEIF !AtEnd(parser)
                    high := ReadListingLineNumber(parser)
                ENDIF
            ELSEIF !AtEnd(parser)
                high := ReadListingLineNumber(parser)
            ENDIF
        ENDIF
        RequireEnd(parser)
        FOREACH entry AS BasicProgramLine IN _program:Lines
            cancellation.ThrowIfCancellationRequested()
            IF entry:Number >= low .AND. entry:Number <= high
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
