USING System
USING System.Collections.Generic
USING System.Globalization
USING System.IO
USING System.Threading
NAMESPACE XsBasic.Core

INTERNAL SEALED PARTIAL CLASS BasicMachine
    PRIVATE METHOD DosInterrupt(processor AS Basic8086, cancellation AS CancellationToken) AS VOID
        VAR functionNumber := processor:AH
        IF functionNumber == 0x59
            processor:AX := _runtime:DosErrors:Extended(0)
            processor:BH := _runtime:DosErrors:Extended(1)
            processor:BL := _runtime:DosErrors:Extended(2)
            processor:CH := _runtime:DosErrors:Extended(3)
            SetInterruptFlag(processor,Basic8086.CarryFlag,FALSE)
            RETURN
        ENDIF
        _runtime:DosErrors:Clear()
        TRY
            IF functionNumber == 0x0C
                _runtime:Terminal:DiscardPendingKeys()
                IF _dosHandles:TryGetValue(0,OUT VAR inputHandle)
                    inputHandle:PendingScan := -1
                ENDIF
                functionNumber := processor:AL
                IF functionNumber != 1 .AND. functionNumber != 6 .AND. functionNumber != 7 .AND. functionNumber != 8 .AND. functionNumber != 0x0A
                    SetInterruptFlag(processor,Basic8086.CarryFlag,FALSE)
                    RETURN
                ENDIF
            ENDIF
            SWITCH functionNumber
            CASE 1
            CASE 7
            CASE 8
                VAR character := ReadDosCharacter(DosHandle(0),TRUE,TRUE,cancellation)
                processor:AL := IIF(character < 0,26,character)
                IF functionNumber == 1 .AND. processor:AL != 0
                    WriteDosHandle(1,<BYTE>{(BYTE)processor:AL},cancellation)
                ENDIF
            CASE 2
                WriteDosHandle(1,<BYTE>{(BYTE)processor:DL},cancellation)
                processor:AL := IIF(processor:DL == 9,32,processor:DL)
            CASE 3
                VAR character := ReadDosCharacter(DosHandle(3),TRUE,TRUE,cancellation)
                processor:AL := IIF(character < 0,26,character)
            CASE 4
                WriteDosHandle(3,<BYTE>{(BYTE)processor:DL},cancellation)
                processor:AL := processor:DL
            CASE 5
                WriteDosHandle(4,<BYTE>{(BYTE)processor:DL},cancellation)
                processor:AL := processor:DL
            CASE 6
                IF processor:DL == 255
                    VAR character := ReadDosCharacter(DosHandle(0),FALSE,TRUE,cancellation)
                    processor:AL := Math.Max(0,character)
                    SetInterruptFlag(processor,Basic8086.ZeroFlag,character < 0)
                ELSE
                    WriteDosHandle(1,<BYTE>{(BYTE)processor:DL},cancellation)
                    processor:AL := processor:DL
                ENDIF
            CASE 9
                VAR bytes := ReadTerminated(processor,processor:DS,processor:DX,0x24,65536,5,cancellation)
                WriteDosHandle(1,bytes,cancellation)
                processor:AL := 0x24
            CASE 0x0A
                DosBufferedInput(processor,cancellation)
            CASE 0x0B
                processor:AL := IIF(ReadDosCharacter(DosHandle(0),FALSE,FALSE,cancellation) < 0,0,255)
            CASE 0x0E
                processor:AL := _runtime:Files:FileSystem:SelectDrive(processor:DL)
            CASE 0x19
                processor:AL := (INT)_runtime:Files:FileSystem:DefaultDrive-(INT)'A'
            CASE 0x25
                VAR address := processor:AL*4
                processor:WriteWord(0,address,processor:DX)
                processor:WriteWord(0,address+2,processor:DS)
            CASE 0x2A
            CASE 0x2B
            CASE 0x2C
            CASE 0x2D
                DosDateTime(processor,functionNumber)
            CASE 0x30
                // The modeled service interface advertises MS-DOS 3.30.
                processor:AX := 0x1E03
                processor:BX := 0xFF00
                processor:CX := 0
            CASE 0x35
                VAR address := processor:AL*4
                processor:BX := processor:ReadWord(0,address)
                processor:ES := processor:ReadWord(0,address+2)
            CASE 0x3C
            CASE 0x3D
                DosOpen(processor,functionNumber == 0x3C,cancellation)
            CASE 0x3E
                DosClose(processor:BX)
            CASE 0x3F
                DosRead(processor,cancellation)
            CASE 0x40
                DosWrite(processor,cancellation)
            CASE 0x42
                DosSeek(processor)
            OTHERWISE
                UnsupportedService(processor,0x21)
            END SWITCH
            SetInterruptFlag(processor,Basic8086.CarryFlag,FALSE)
        CATCH ex AS BasicRuntimeException WHEN ex:Diagnostic == NULL .AND. ex:Code != 73
            DosFailure(processor,ex)
        CATCH ex AS Exception WHEN ex IS IOException .OR. ex IS UnauthorizedAccessException .OR. ex IS ArgumentException .OR. ex IS NotSupportedException
            DosFailure(processor,_runtime:DosErrors:Translate(ex))
        END TRY
    END METHOD

    PRIVATE METHOD DosBufferedInput(processor AS Basic8086, cancellation AS CancellationToken) AS VOID
        VAR maximum := processor:ReadByte(processor:DS,processor:DX)
        IF maximum == 0
            RETURN
        ENDIF
        VAR inputHandle := DosHandle(0)
        VAR buffer := List<BYTE>{}
        DO WHILE TRUE
            VAR character := ReadDosCharacter(inputHandle,TRUE,TRUE,cancellation)
            IF character < 0 .OR. character == 13 .OR. character == 10
                EXIT
            ENDIF
            IF character == 0
                // Consume an extended character's second byte without
                // adding a nonprinting scan code to the DOS line buffer.
                IF inputHandle:PendingScan >= 0
                    ReadDosCharacter(inputHandle,TRUE,TRUE,cancellation)
                ENDIF
                LOOP
            ENDIF
            IF character == 8
                IF buffer:Count > 0
                    buffer:RemoveAt(buffer:Count-1)
                    WriteDosHandle(1,<BYTE>{8,32,8},cancellation)
                ENDIF
            ELSEIF buffer:Count < maximum-1
                buffer:Add((BYTE)character)
                WriteDosHandle(1,<BYTE>{(BYTE)character},cancellation)
            ELSE
                WriteDosHandle(1,<BYTE>{7},cancellation)
            ENDIF
        ENDDO
        processor:WriteByte(processor:DS,processor:DX+1,buffer:Count)
        FOR VAR index := 0 UPTO buffer:Count-1
            processor:WriteByte(processor:DS,processor:DX+2+index,buffer[index])
        NEXT
        processor:WriteByte(processor:DS,processor:DX+2+buffer:Count,13)
        WriteDosHandle(1,<BYTE>{13,10},cancellation)
    END METHOD

    PRIVATE METHOD DosDateTime(processor AS Basic8086, functionNumber AS INT) AS VOID
        VAR guestClock := _runtime:Peripherals:Clock
        SWITCH functionNumber
        CASE 0x2A
            VAR current := guestClock:Now
            processor:CX := current.Year
            processor:DH := current.Month
            processor:DL := current.Day
            processor:AL := (INT)current.DayOfWeek
        CASE 0x2B
            TRY
                guestClock:SetDate(String.Format(CultureInfo.InvariantCulture,"{0:00}-{1:00}-{2:0000}",processor:DH,processor:DL,processor:CX))
                processor:AL := 0
            CATCH AS BasicRuntimeException
                processor:AL := 255
            END TRY
        CASE 0x2C
            VAR current := guestClock:Now
            processor:CH := current.Hour
            processor:CL := current.Minute
            processor:DH := current.Second
            processor:DL := current.Millisecond/10
        CASE 0x2D
            TRY
                guestClock:SetTime(String.Format(CultureInfo.InvariantCulture,"{0:00}:{1:00}:{2:00}.{3:00}",processor:CH,processor:CL,processor:DH,processor:DL))
                processor:AL := 0
            CATCH AS BasicRuntimeException
                processor:AL := 255
            END TRY
        END SWITCH
    END METHOD

    PRIVATE METHOD DosFailure(processor AS Basic8086, failure AS BasicRuntimeException) AS VOID
        VAR dosCode := _runtime:DosErrors:Extended(0)
        IF dosCode == 0
            SWITCH failure:Code
            CASE 5
                dosCode := 1
            CASE 7
                dosCode := 8
            CASE 52
                dosCode := 6
            CASE 53
                dosCode := 2
            CASE 54
                dosCode := 12
            CASE 55
                dosCode := 32
            CASE 58
                dosCode := 80
            CASE 61
                dosCode := 112
            CASE 63
                dosCode := 25
            CASE 64
                dosCode := 123
            CASE 67
                dosCode := 4
            CASE 68
                dosCode := 20
            CASE 70
            CASE 75
                dosCode := 5
            CASE 71
                dosCode := 21
            CASE 76
                dosCode := 3
            OTHERWISE
                dosCode := 31
            END SWITCH
            VAR errorClass := IIF(dosCode == 2 .OR. dosCode == 3,8,IIF(dosCode == 5,3,7))
            _runtime:DosErrors:Record(failure:Code,dosCode,errorClass,4)
        ENDIF
        processor:AX := dosCode
        SetInterruptFlag(processor,Basic8086.CarryFlag,TRUE)
    END METHOD
END CLASS
