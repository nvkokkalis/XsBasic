USING System
USING System.IO
USING System.Threading
NAMESPACE XsBasic.Core

INTERNAL SEALED PARTIAL CLASS BasicMachine
    PRIVATE METHOD DispatchInterrupt(processor AS Basic8086, vector AS INT, cancellation AS CancellationToken) AS VOID
        SWITCH vector
        CASE 0
            RaiseFault(processor,11,"8086 divide exception")
        CASE 0x10
            BiosVideo(processor,cancellation)
        CASE 0x11
            processor:AX := processor:ReadWord(0x40,0x10)
        CASE 0x12
            processor:AX := processor:ReadWord(0x40,0x13)
        CASE 0x16
            BiosKeyboard(processor,cancellation)
        CASE 0x17
            BiosPrinter(processor,cancellation)
        CASE 0x1A
            BiosClock(processor)
        CASE 0x21
            DosInterrupt(processor,cancellation)
        OTHERWISE
            RaiseFault(processor,73,"Unsupported interrupt "+vector:ToString("X2")+"h")
        END SWITCH
    END METHOD

    // A real INT and PUSHF/CALL FAR chaining both leave the flags at SP+4.
    // Update that word so the service's status survives IRET.
    PRIVATE STATIC METHOD SetInterruptFlag(processor AS Basic8086, mask AS INT, enabled AS LOGIC) AS VOID
        VAR savedFlags := processor:ReadWord(processor:SS,processor:SP+4)
        savedFlags := IIF(enabled,savedFlags | mask,savedFlags & ~mask)
        processor:WriteWord(processor:SS,processor:SP+4,savedFlags)
    END METHOD

    PRIVATE METHOD UnsupportedService(processor AS Basic8086, vector AS INT) AS VOID
        RaiseFault(processor,73,"Unsupported INT "+vector:ToString("X2")+"h function "+processor:AH:ToString("X2")+"h")
    END METHOD

    PRIVATE METHOD BiosVideo(processor AS Basic8086, cancellation AS CancellationToken) AS VOID
        VAR terminal := _runtime:Terminal
        VAR video := terminal:Video
        SWITCH processor:AH
        CASE 0x00
            video:BiosSelectMode(processor:AL)
        CASE 0x01
            video:BiosCursorShape(processor:CH,processor:CL)
        CASE 0x02
            video:BiosSetCursor(processor:BH,processor:DH,processor:DL)
        CASE 0x03
            video:BiosGetCursor(processor:BH,OUT VAR position,OUT VAR shape)
            processor:DX := position
            processor:CX := shape
        CASE 0x05
            video:BiosSelectPage(processor:AL)
        CASE 0x06
        CASE 0x07
            video:BiosScroll(video:VisiblePage,processor:CH,processor:CL,processor:DH,processor:DL,processor:AL,processor:AH == 7,(BYTE)processor:BH,cancellation)
        CASE 0x08
            processor:AX := video:BiosReadCharacter(processor:BH)
        CASE 0x09
        CASE 0x0A
            video:BiosWriteCharacters(processor:BH,(BYTE)processor:AL,(BYTE)processor:BL,processor:CX,processor:AH == 9,cancellation)
        CASE 0x0B
            video:BiosCgaPalette(processor:BH,processor:BL)
        CASE 0x0C
            video:BiosWritePixel(processor:BH,processor:CX,processor:DX,(BYTE)processor:AL)
        CASE 0x0D
            processor:AL := video:BiosReadPixel(processor:BH,processor:CX,processor:DX)
        CASE 0x0E
            terminal:WriteBiosTeletype(processor:BH,(BYTE)processor:AL,(BYTE)processor:BL,cancellation)
        CASE 0x0F
            processor:AL := processor:ReadByte(0x40,0x49)
            processor:AH := video:Width
            processor:BH := video:VisiblePage
        CASE 0x10
            SWITCH processor:AL
            CASE 0
                IF processor:BL > 15
                    THROW BasicRuntimeException{5}
                ENDIF
                video:BiosEgaAttribute(processor:BL,(BYTE)processor:BH)
            CASE 1
                video:BiosEgaAttribute(0x11,(BYTE)processor:BH)
            CASE 2
                FOR VAR index := 0 UPTO 15
                    video:BiosEgaAttribute(index,(BYTE)processor:ReadByte(processor:ES,processor:DX+index))
                NEXT
                video:BiosEgaAttribute(0x11,(BYTE)processor:ReadByte(processor:ES,processor:DX+16))
            CASE 3
                VAR modeControl := (INT)video:Ports:ModeControl
                modeControl := IIF((processor:BL & 1) != 0,modeControl | 8,modeControl & ~8)
                video:BiosEgaAttribute(0x10,(BYTE)modeControl)
            OTHERWISE
                UnsupportedService(processor,0x10)
            END SWITCH
        OTHERWISE
            UnsupportedService(processor,0x10)
        END SWITCH
        terminal:PublishSnapshot(FALSE)
    END METHOD

    PRIVATE METHOD BiosKeyboard(processor AS Basic8086, cancellation AS CancellationToken) AS VOID
        SWITCH processor:AH
        CASE 0
        CASE 1
            VAR blocking := processor:AH == 0
            VAR key := _runtime:Terminal:ReadMachineKey(blocking,blocking,FALSE,cancellation)
            IF !blocking
                SetInterruptFlag(processor,Basic8086.ZeroFlag,key == NULL)
            ELSEIF key == NULL
                THROW BasicRuntimeException{62}
            ENDIF
            IF key != NULL
                processor:AL := key:CharacterCode
                processor:AH := IIF(key:IsExtended,key:ExtendedCode,key:ScanCode)
            ENDIF
        CASE 2
            processor:AL := _runtime:Terminal:Keyboard:ReadBiosModifiers(cancellation)
        OTHERWISE
            UnsupportedService(processor,0x16)
        END SWITCH
    END METHOD

    PRIVATE METHOD BiosPrinter(processor AS Basic8086, cancellation AS CancellationToken) AS VOID
        IF processor:AH > 2
            UnsupportedService(processor,0x17)
        ENDIF
        IF processor:DX > 2
            processor:AH := 1
            RETURN
        ENDIF
        VAR baseAddress := processor:ReadWord(0x40,8+processor:DX*2)
        IF baseAddress == 0
            processor:AH := 1
            RETURN
        ENDIF
        TRY
            VAR ports := _runtime:Ports
            IF processor:AH == 0
                VAR control := ports:Read(baseAddress+2,cancellation) & ~1
                ports:Write(baseAddress,(BYTE)processor:AL,cancellation)
                ports:Write(baseAddress+2,(BYTE)control,cancellation)
                ports:Write(baseAddress+2,(BYTE)(control | 1),cancellation)
                ports:Write(baseAddress+2,(BYTE)control,cancellation)
            ELSEIF processor:AH == 1
                ports:Write(baseAddress+2,8,cancellation)
                ports:Write(baseAddress+2,12,cancellation)
            ENDIF
            // The PC BIOS inverts the hardware ACK and error status bits.
            processor:AH := ports:Read(baseAddress+1,cancellation) ~ 0x48
        CATCH ex AS IOException
            _runtime:DosErrors:Translate(ex)
            processor:AH := 9
        END TRY
    END METHOD

    PRIVATE METHOD BiosClock(processor AS Basic8086) AS VOID
        VAR guestClock := _runtime:Peripherals:Clock
        SWITCH processor:AH
        CASE 0
            VAR ticks := guestClock:ReadBiosTicks(OUT VAR midnight)
            processor:CX := (INT)(ticks >> 16)
            processor:DX := (INT)(ticks & 0xFFFF)
            processor:AL := midnight
        CASE 1
            guestClock:SetBiosTicks(((INT64)processor:CX << 16) | processor:DX)
        OTHERWISE
            UnsupportedService(processor,0x1A)
        END SWITCH
    END METHOD
END CLASS
