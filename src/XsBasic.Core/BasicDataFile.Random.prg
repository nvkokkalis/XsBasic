USING System
USING System.IO
NAMESPACE XsBasic.Core

INTERNAL SEALED PARTIAL CLASS BasicDataFile
    INTERNAL CONST MaximumRecord := 33554432 AS INT64
    INTERNAL CONST MaximumLockRecord := MaximumRecord-2 AS INT64

    INTERNAL METHOD RequireRandom() AS VOID
        IF Mode != BasicFileMode.Random
            THROW BasicRuntimeException{54}
        ENDIF
    END METHOD

    INTERNAL METHOD TransferRecord(writing AS LOGIC, recordNumber := 0 AS INT64) AS VOID
        RequireRandom()
        VAR requestedAccess := IIF(writing,FileAccess.Write,FileAccess.Read)
        IF ((INT)GrantedAccess & (INT)requestedAccess) == 0
            THROW BasicRuntimeException{75}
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
            ENDIF
        ELSE
            // Read into a complete, zero-filled record before replacing the
            // shared field buffer, including on a short read at physical EOF.
            VAR record := BYTE[]{RecordLength}
            VAR amount := IIF(_disk == NULL,0,_disk:ReadAt(position,record,0,record:Length))
            Array.Copy(record,0,Bytes,RecordAddress,RecordLength)
            _randomEof := amount != RecordLength
        ENDIF
        IF _disk != NULL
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
