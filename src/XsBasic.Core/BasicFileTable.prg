USING System
USING System.IO
USING System.Threading
NAMESPACE XsBasic.Core

INTERNAL SEALED CLASS BasicFileTable
    PRIVATE INITONLY _memory AS BasicDataSegment
    PRIVATE INITONLY _slots AS BasicDataFile[]
    PRIVATE INITONLY _errors AS BasicDosErrors
    PRIVATE INITONLY _terminal AS BasicTextTerminal
    PRIVATE INITONLY _printers AS BasicPrinters
    PRIVATE INITONLY _serial AS BasicSerialPorts
    INTERNAL PROPERTY FileSystem AS BasicDosFileSystem AUTO GET

    INTERNAL CONSTRUCTOR(memory AS BasicDataSegment, errors AS BasicDosErrors, terminal AS BasicTextTerminal, printers AS BasicPrinters, serial AS BasicSerialPorts)
        _memory := memory
        _errors := errors
        _terminal := terminal
        _printers := printers
        _serial := serial
        _slots := BasicDataFile[]{memory:Options:MaxFiles+1}
        FileSystem := BasicDosFileSystem{memory:Options,errors}
    END CONSTRUCTOR

    INTERNAL STATIC METHOD DefaultAccess(mode AS BasicFileMode) AS FileAccess
        SWITCH mode
        CASE BasicFileMode.@@Input
            RETURN FileAccess.Read
        CASE BasicFileMode.Output
            RETURN FileAccess.Write
        END SWITCH
        RETURN FileAccess.ReadWrite
    END METHOD

    INTERNAL STATIC METHOD CheckNumber(number AS INT) AS VOID
        IF number < 0 .OR. number > 255
            THROW BasicRuntimeException{5}
        ENDIF
    END METHOD

    INTERNAL METHOD Open(number AS INT, text AS STRING, mode AS BasicFileMode, requestedAccess AS FileAccess, sharing AS BasicFileSharing, recordLength AS INT) AS VOID
        CheckNumber(number)
        IF number == 0 .OR. number >= _slots:Length
            THROW BasicRuntimeException{52}
        ENDIF
        IF mode != BasicFileMode.Random .AND. requestedAccess != DefaultAccess(mode)
            THROW BasicRuntimeException{IIF(mode == BasicFileMode.Append .AND. requestedAccess == FileAccess.Write,75,2)}
        ENDIF
        IF mode == BasicFileMode.Random .AND. (recordLength < 1 .OR. recordLength > _memory:Options:MaxRecordLength)
            THROW BasicRuntimeException{5}
        ENDIF
        VAR spec := FileSystem:Resolve(text,mode)
        OpenSlot(number,spec,mode,requestedAccess,sharing,recordLength)
    END METHOD

    PRIVATE METHOD OpenSlot(number AS INT, spec AS BasicFileSpec, mode AS BasicFileMode, requestedAccess AS FileAccess, sharing AS BasicFileSharing, recordLength AS INT) AS VOID
        IF _slots[number] != NULL
            THROW BasicRuntimeException{55}
        ENDIF
        SWITCH spec:Device
        CASE BasicFileDevice.Keyboard
            // GIOKYB KYBOPN converts the implicit/random mode to input.
            IF mode == BasicFileMode.Random .AND. (requestedAccess & FileAccess.Read) != 0
                mode := BasicFileMode.@@Input
                requestedAccess := FileAccess.Read
            ENDIF
            IF mode != BasicFileMode.@@Input
                THROW BasicRuntimeException{54}
            ENDIF
        CASE BasicFileDevice.Screen
            IF mode != BasicFileMode.Output
                THROW BasicRuntimeException{54}
            ENDIF
        CASE BasicFileDevice.ConsoleOutput
            mode := BasicFileMode.Output
            requestedAccess := FileAccess.Write
        CASE BasicFileDevice.Printer1
        CASE BasicFileDevice.Printer2
        CASE BasicFileDevice.Printer3
            IF mode != BasicFileMode.Output .AND. mode != BasicFileMode.Random
                THROW BasicRuntimeException{54}
            ENDIF
            requestedAccess := FileAccess.Write
        END SWITCH
        LOCAL disk := NULL AS BasicDiskHandle?
        LOCAL characterDevice := NULL AS IBasicCharacterDevice?
        LOCAL serialConnection := NULL AS BasicSerialConnection?
        _errors:Begin(spec)
        TRY
            IF spec:Device == BasicFileDevice.Disk
                disk := BasicDiskHandle.Open(SELF,spec:HostPath,mode,requestedAccess,sharing)
            ELSEIF spec:Device == BasicFileDevice.CustomDevice
                characterDevice := _memory:Options:Peripherals:CharacterDevices[spec:HostPath]:Invoke()
            ELSEIF spec:Device == BasicFileDevice.Serial1 .OR. spec:Device == BasicFileDevice.Serial2
                serialConnection := _serial:Open((INT)spec:Device-(INT)BasicFileDevice.Serial1+1,spec:DeviceOptions)
            ENDIF
            _slots[number] := BasicDataFile{_memory,number,spec,mode,requestedAccess,recordLength,disk,_terminal,_printers,_errors,characterDevice,serialConnection}
            _errors:Clear()
        CATCH ex AS BasicRuntimeException
            BasicFileControlBlock{_memory,number}:MarkClosed()
            disk?:Dispose()
            characterDevice?:Dispose()
            serialConnection?:Dispose()
            IF ex:Code == 70 .AND. spec:Device == BasicFileDevice.Disk
                THROW _errors:Record(70,32,10,2)
            ENDIF
            THROW
        CATCH
            BasicFileControlBlock{_memory,number}:MarkClosed()
            disk?:Dispose()
            characterDevice?:Dispose()
            serialConnection?:Dispose()
            THROW
        END TRY
    END METHOD

    INTERNAL METHOD GetFile(number AS INT, missingError := 52 AS INT) AS BasicDataFile
        CheckNumber(number)
        IF number == 0 .OR. number >= _slots:Length .OR. _slots[number] == NULL
            THROW BasicRuntimeException{missingError}
        ENDIF
        VAR dataFile := _slots[number]
        _errors:Begin(dataFile:Spec)
        RETURN dataFile
    END METHOD

    INTERNAL METHOD Close(number AS INT) AS VOID
        CheckNumber(number)
        IF number > 0 .AND. number < _slots:Length
            CloseSlot(number)
        ENDIF
    END METHOD

    PRIVATE METHOD CloseSlot(number AS INT) AS VOID
        VAR dataFile := _slots[number]
        _slots[number] := NULL
        dataFile?:Dispose()
    END METHOD

    INTERNAL METHOD CloseAll() AS VOID
        LOCAL failure := NULL AS Exception?
        FOR VAR number := 1 UPTO _slots:Length-1
            TRY
                CloseSlot(number)
            CATCH ex AS Exception WHEN ex IS IOException .OR. ex IS UnauthorizedAccessException .OR. ex IS BasicRuntimeException
                failure := failure ?? ex
            END TRY
        NEXT
        IF failure != NULL
            THROW failure
        ENDIF
    END METHOD

    INTERNAL METHOD ReadProgram(spec AS BasicFileSpec, cancellation AS CancellationToken, asciiOnly := FALSE AS LOGIC) AS BYTE[]
        cancellation.ThrowIfCancellationRequested()
        OpenSlot(0,spec,BasicFileMode.@@Input,FileAccess.Read,BasicFileSharing.Compatibility,128)
        TRY
            // The on-wire protected form can have two EOF bytes beyond
            // the stored program image. Bound non-disk binary loading by
            // the same workspace ceiling used to install the image.
            VAR maximumBinaryBytes := _memory:StringCeiling-_memory:ProgramOrigin+2
            RETURN _slots[0]:ReadProgramBytes(maximumBinaryBytes,cancellation,asciiOnly)
        FINALLY
            CloseSlot(0)
        END TRY
    END METHOD

    INTERNAL METHOD ReadMemoryImage(spec AS BasicFileSpec, cancellation AS CancellationToken) AS BasicMemoryImage
        OpenSlot(0,spec,BasicFileMode.@@Input,FileAccess.Read,BasicFileSharing.Compatibility,128)
        TRY
            VAR dataFile := _slots[0]
            dataFile:MarkBinary()
            RETURN BasicMemoryImage.Load({ => dataFile:ReadByte(cancellation,FALSE) })
        FINALLY
            CloseSlot(0)
        END TRY
    END METHOD

    INTERNAL METHOD WriteProgram(spec AS BasicFileSpec, content AS BYTE[], binary AS LOGIC, cancellation AS CancellationToken) AS VOID
        cancellation.ThrowIfCancellationRequested()
        IF spec:Device != BasicFileDevice.Disk
            WriteDevice(spec,{ device => device:WriteProgramBytes(content,binary,cancellation) })
            RETURN
        ENDIF
        IF _slots[0] != NULL
            THROW BasicRuntimeException{55}
        ENDIF
        _errors:Begin(spec)
        _slots[0] := BasicDataFile{_memory,0,spec,BasicFileMode.Output,FileAccess.Write,128,NULL,_terminal,_printers,_errors}
        TRY
            IF binary
                _slots[0]:MarkBinary()
            ENDIF
            BasicDiskHandle.WriteProgram(spec:HostPath,content)
            _errors:Clear()
        FINALLY
            CloseSlot(0)
        END TRY
    END METHOD

    INTERNAL METHOD WriteDevice(spec AS BasicFileSpec, action AS Action<BasicDataFile>, forceAscii := FALSE AS LOGIC) AS VOID
        OpenSlot(0,spec,BasicFileMode.Output,FileAccess.Write,BasicFileSharing.Compatibility,128)
        TRY
            IF forceAscii
                _slots[0]:MarkAscii()
            ENDIF
            action:Invoke(_slots[0])
        FINALLY
            CloseSlot(0)
        END TRY
    END METHOD
END CLASS
