USING System
USING System.Collections.Generic
USING System.Threading
NAMESPACE XsBasic.Core

// The BIOS has sixteen two-byte entries, with one slot left empty.
// Additional host input is retained until the visible ring has room.
INTERNAL SEALED CLASS BasicKeyboardBuffer
    INTERNAL CONST BufferOffset := 0x1E AS INT
    PRIVATE CONST Capacity := 16 AS INT
    INTERNAL CONST BufferEnd := BufferOffset+Capacity*2 AS INT
    PRIVATE INITONLY _gate := OBJECT{} AS OBJECT
    PRIVATE INITONLY _keys := BasicKeyStroke[]{Capacity} AS BasicKeyStroke[]
    PRIVATE INITONLY _guestKeys := LOGIC[]{Capacity} AS LOGIC[]
    PRIVATE INITONLY _waiting := Queue<BasicKeyStroke>{} AS Queue<BasicKeyStroke>
    PRIVATE _head AS INT
    PRIVATE _tail AS INT

    INTERNAL PROPERTY Count AS INT
        GET
            Monitor.Enter(_gate)
            TRY
                RETURN (_tail-_head+Capacity)%Capacity+_waiting:Count
            FINALLY
                Monitor.Exit(_gate)
            END TRY
        END GET
    END PROPERTY

    PRIVATE STATIC METHOD NextSlot(index AS INT) AS INT
        RETURN (index+1)%Capacity
    END METHOD

    PRIVATE STATIC METHOD PreviousSlot(index AS INT) AS INT
        RETURN (index+Capacity-1)%Capacity
    END METHOD

    PRIVATE STATIC METHOD IsQueued(index AS INT, head AS INT, tail AS INT) AS LOGIC
        RETURN (index-head+Capacity)%Capacity < (tail-head+Capacity)%Capacity
    END METHOD

    PRIVATE METHOD FillRing() AS VOID
        DO WHILE _waiting:Count > 0 .AND. NextSlot(_tail) != _head
            _keys[_tail] := _waiting:Dequeue()
            _guestKeys[_tail] := FALSE
            _tail := NextSlot(_tail)
        ENDDO
    END METHOD

    INTERNAL METHOD Enqueue(key AS BasicKeyStroke) AS VOID
        Monitor.Enter(_gate)
        TRY
            _waiting:Enqueue(key)
            FillRing()
        FINALLY
            Monitor.Exit(_gate)
        END TRY
    END METHOD

    INTERNAL METHOD TrapGuestKeys(trap AS Func<BasicKeyStroke,LOGIC>?) AS VOID
        Monitor.Enter(_gate)
        TRY
            // Host keystrokes have already passed POLKEY's trap check.
            // A word newly exposed by a BIOS write must pass it once too.
            LOCAL trapped := 0 AS INT
            LOCAL slot := _head AS INT
            DO WHILE slot != _tail
                IF _guestKeys[slot]
                    _guestKeys[slot] := FALSE
                    VAR key := _keys[slot] ?? BasicKeyStroke{(BYTE)0}
                    IF trap != NULL .AND. trap:Invoke(key)
                        trapped := trapped | (1 << slot)
                    ENDIF
                ENDIF
                slot := NextSlot(slot)
            ENDDO
            IF trapped == 0
                RETURN
            ENDIF
            // Compact accepted entries towards the tail, advancing the
            // head for consumed traps while retaining the guest's tail.
            VAR destination := _tail
            slot := _tail
            DO WHILE slot != _head
                slot := PreviousSlot(slot)
                IF (trapped & (1 << slot)) == 0
                    destination := PreviousSlot(destination)
                    _keys[destination] := _keys[slot]
                    _guestKeys[destination] := FALSE
                ENDIF
            ENDDO
            _head := destination
            FillRing()
        FINALLY
            Monitor.Exit(_gate)
        END TRY
    END METHOD

    INTERNAL METHOD TryDequeue(key OUT BasicKeyStroke?) AS LOGIC
        Monitor.Enter(_gate)
        TRY
            FillRing()
            IF _head == _tail
                key := NULL
                RETURN FALSE
            ENDIF
            key := _keys[_head] ?? BasicKeyStroke{(BYTE)0}
            _head := NextSlot(_head)
            FillRing()
            RETURN TRUE
        FINALLY
            Monitor.Exit(_gate)
        END TRY
    END METHOD

    INTERNAL METHOD TryPeek(key OUT BasicKeyStroke?) AS LOGIC
        Monitor.Enter(_gate)
        TRY
            FillRing()
            IF _head == _tail
                key := NULL
                RETURN FALSE
            ENDIF
            key := _keys[_head] ?? BasicKeyStroke{(BYTE)0}
            RETURN TRUE
        FINALLY
            Monitor.Exit(_gate)
        END TRY
    END METHOD

    INTERNAL METHOD Clear() AS VOID
        Monitor.Enter(_gate)
        TRY
            _head := _tail
            _waiting:Clear()
        FINALLY
            Monitor.Exit(_gate)
        END TRY
    END METHOD

    INTERNAL STATIC METHOD ContainsAddress(address AS INT) AS LOGIC
        RETURN address >= 0x41A .AND. address <= 0x43D
    END METHOD

    INTERNAL METHOD ReadBiosByte(address AS INT) AS BYTE
        Monitor.Enter(_gate)
        TRY
            SWITCH address
            CASE 0x41A
                RETURN (BYTE)(BufferOffset+_head*2)
            CASE 0x41C
                RETURN (BYTE)(BufferOffset+_tail*2)
            CASE 0x41B
            CASE 0x41D
                RETURN 0
            END SWITCH
            VAR index := (address-0x41E)/2
            VAR key := _keys[index]
            IF key == NULL
                RETURN 0
            ENDIF
            RETURN IIF((address & 1) == 0,key:CharacterCode,BiosScan(key))
        FINALLY
            Monitor.Exit(_gate)
        END TRY
    END METHOD

    PRIVATE STATIC METHOD BiosScan(key AS BasicKeyStroke) AS BYTE
        RETURN IIF(key:IsExtended,key:ExtendedCode,key:ScanCode)
    END METHOD

    INTERNAL METHOD WriteBiosByte(address AS INT, value AS BYTE) AS VOID
        Monitor.Enter(_gate)
        TRY
            IF address == 0x41A .OR. address == 0x41C
                IF value < BufferOffset .OR. value >= BufferEnd .OR. (value & 1) != 0
                    RETURN
                ENDIF
                VAR index := (value-BufferOffset)/2
                VAR oldHead := _head
                VAR oldTail := _tail
                IF address == 0x41A
                    _head := index
                ELSE
                    _tail := index
                ENDIF
                FOR VAR queuedSlot := 0 UPTO Capacity-1
                    IF IsQueued(queuedSlot,_head,_tail) .AND. !IsQueued(queuedSlot,oldHead,oldTail)
                        _guestKeys[queuedSlot] := TRUE
                    ENDIF
                NEXT
                IF _head == _tail
                    _waiting:Clear()
                ENDIF
                RETURN
            ENDIF
            IF address < 0x41E
                RETURN
            ENDIF
            VAR slot := (address-0x41E)/2
            VAR key := _keys[slot] ?? BasicKeyStroke{(BYTE)0}
            VAR character := IIF((address & 1) == 0,value,key:CharacterCode)
            VAR scan := IIF((address & 1) != 0,value,BiosScan(key))
            _keys[slot] := BasicKeyStroke{character,scan,0}
            _guestKeys[slot] := TRUE
        FINALLY
            Monitor.Exit(_gate)
        END TRY
    END METHOD
END CLASS
