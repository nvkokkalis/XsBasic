USING System
USING System.IO
USING System.Threading
NAMESPACE XsBasic.Core

INTERNAL SEALED PARTIAL CLASS BasicDataFile
    INTERNAL CONST MaximumRecord := 33554432 AS INT64
    INTERNAL CONST MaximumLockRecord := MaximumRecord-2 AS INT64

    INTERNAL METHOD RequireRandom() AS VOID
        IF Mode != BasicFileMode.Random .OR. IsPrinter
            THROW BasicRuntimeException{54}
        ENDIF
    END METHOD

    INTERNAL METHOD TransferRecord(writing AS LOGIC, recordNumber AS INT64, cancellation AS CancellationToken) AS VOID
        RequireRandom()
        VAR requestedAccess := IIF(writing,FileAccess.Write,FileAccess.Read)
        IF ((INT)GrantedAccess & (INT)requestedAccess) == 0
            THROW BasicRuntimeException{75}
        ENDIF
        IF IsSerial
            TransferSerial(writing,recordNumber,cancellation)
            RETURN
        ENDIF
        IF recordNumber == 0
            recordNumber := _lastRecord+1
        ENDIF
        IF recordNumber < 1 .OR. recordNumber > MaximumRecord
            THROW BasicRuntimeException{63}
        ENDIF
        VAR position := (recordNumber-1)*RecordLength
        _errors:Begin(Spec)
        IF writing
            IF _disk != NULL
                _disk:WriteAt(position,Bytes,RecordAddress,RecordLength)
                UpdateSize()
            ELSEIF _characterDevice != NULL
                FOR VAR index := 0 UPTO RecordLength-1
                    cancellation.ThrowIfCancellationRequested()
                    _characterDevice:WriteByte(Bytes[RecordAddress+index],cancellation)
                NEXT
            ENDIF
            // GIODSK PGSUB1 initializes the transfer's EOF state for PUT
            // as well as GET. A successful write replaces a prior EOF.
            _randomEof := FALSE
        ELSE
            // Read into a complete, zero-filled record before replacing the
            // shared field buffer, including on a short read at physical EOF.
            VAR record := BYTE[]{RecordLength}
            LOCAL amount := 0 AS INT
            IF _disk != NULL
                amount := _disk:ReadAt(position,record,0,record:Length)
            ELSEIF _characterDevice != NULL
                DO WHILE amount < record:Length
                    cancellation.ThrowIfCancellationRequested()
                    VAR character := _characterDevice:ReadByte(cancellation)
                    IF character < 0
                        EXIT
                    ENDIF
                    record[amount] := (BYTE)character
                    amount++
                ENDDO
            ENDIF
            Array.Copy(record,0,Bytes,RecordAddress,RecordLength)
            _randomEof := amount != RecordLength
        ENDIF
        IF _disk != NULL .OR. _characterDevice != NULL
            _errors:Clear()
        ENDIF
        _lastRecord := recordNumber
        _recordPosition := 0
        _logicalEof := FALSE
        _lookahead := -1
        Bytes[Block+55] := (BYTE)(Bytes[Block+55] & 127)
        Bytes[Block+47] := SectorSize
        Bytes[Block+48] := SectorSize
        BasicValueBytes.WriteWord(Bytes,Block+185,RecordLength)
        BasicValueBytes.WriteWord(Bytes,Block+187,(INT)((position/SectorSize+1) & 65535))
        BasicValueBytes.WriteWord(Bytes,Block+189,(INT)(recordNumber & 65535))
        BasicValueBytes.WriteWord(Bytes,Block+192,0)
    END METHOD

    PRIVATE METHOD TransferSerial(writing AS LOGIC, count AS INT64, cancellation AS CancellationToken) AS VOID
        IF count == 0
            count := RecordLength
        ENDIF
        IF count < 1
            THROW BasicRuntimeException{63}
        ENDIF
        IF count > RecordLength
            THROW BasicRuntimeException{5}
        ENDIF
        _errors:Begin(Spec)
        FOR VAR index := 0 UPTO (INT)count-1
            cancellation.ThrowIfCancellationRequested()
            IF writing
                _serial:WriteByte(Bytes[RecordAddress+index],cancellation)
            ELSE
                VAR character := ReadByte(cancellation,TRUE)
                IF character < 0
                    THROW BasicRuntimeException{62}
                ENDIF
                Bytes[RecordAddress+index] := (BYTE)character
            ENDIF
        NEXT
        _recordPosition := 0
        BasicValueBytes.WriteWord(Bytes,Block+192,0)
        _errors:Clear()
    END METHOD

    INTERNAL METHOD SetLock(locking AS LOGIC, first AS INT64, last AS INT64, hasRecords AS LOGIC) AS VOID
        IF _disk == NULL
            THROW BasicRuntimeException{54}
        ENDIF
        LOCAL start := 0 AS INT64
        VAR length := Int64.MaxValue
        IF Mode == BasicFileMode.Random .AND. hasRecords
            IF first > last
                THROW BasicRuntimeException{63}
            ENDIF
            start := (first-1)*RecordLength
            length := (last-first+1)*RecordLength
        ENDIF
        _errors:Begin(Spec)
        _disk:SetLock(locking,start,length)
        _errors:Clear()
    END METHOD
END CLASS
