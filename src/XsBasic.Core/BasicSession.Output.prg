USING System.IO
USING System.Threading
NAMESPACE XsBasic.Core

PUBLIC PARTIAL CLASS BasicSession
    PRIVATE METHOD ListProgram(parser AS BasicParser, printer AS LOGIC, cancellation AS CancellationToken) AS VOID
        RefreshProgram(NULL)
        ReadProgramRange(parser,OUT VAR low,OUT VAR high)
        IF !printer .AND. parser:Match(",")
            ListToDestination(parser:Expression(1):StringValue(),low,high,cancellation)
        ELSE
            RequireEnd(parser)
            IF printer
                _runtime:DosErrors:Begin(BasicFileSpec{BasicFileDevice.Printer1})
            ENDIF
            VAR device := IIF(printer,(IBasicOutputDevice)_runtime:Printers:GetPort(1),_terminal:StandardOutput)
            WriteListing(device,low,high,cancellation,printer)
        ENDIF
    END METHOD

    PRIVATE METHOD ListToDestination(filename AS STRING, low AS INT, high AS INT, cancellation AS CancellationToken, forceAscii := FALSE AS LOGIC) AS VOID
        VAR spec := ProgramSpec(filename,BasicFileMode.Output)
        IF spec:Device == BasicFileDevice.Disk
            VAR content := BasicProgramCodec.EncodeListing(_program,low,high,cancellation,OUT VAR last)
            _runtime:Files:WriteProgram(spec,content,FALSE,cancellation)
            _program:LastLineNumber := last
        ELSE
            _runtime:Files:WriteDevice(spec,{ device => WriteListing(BasicFileOutput{device,cancellation},low,high,cancellation,TRUE) },forceAscii)
        ENDIF
    END METHOD

    PRIVATE METHOD WriteListing(device AS IBasicOutputDevice, low AS INT, high AS INT, cancellation AS CancellationToken, fileListing AS LOGIC) AS VOID
        FOREACH entry AS BasicProgramLine IN _program:Lines
            cancellation.ThrowIfCancellationRequested()
            IF entry:Number >= low .AND. entry:Number <= high
                _program:LastLineNumber := entry:Number
                device:WriteText(IIF(fileListing,BasicProgramCodec.FileListing(entry),entry:Listing))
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
            _runtime:DosErrors:Begin(BasicFileSpec{BasicFileDevice.Printer1})
            FinishUnhandledError(FileError(ex))
            _terminal:PublishSnapshot(TRUE)
        END TRY
    END METHOD

    PRIVATE METHOD FinishPrinterReady() AS VOID
        TRY
            _runtime:Printers:FinishReady()
        CATCH ex AS IOException
            _runtime:DosErrors:Begin(BasicFileSpec{BasicFileDevice.Printer1})
            THROW FileError(ex)
        END TRY
    END METHOD
END CLASS
