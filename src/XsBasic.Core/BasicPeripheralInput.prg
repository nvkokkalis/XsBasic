USING System
USING System.Threading
NAMESPACE XsBasic.Core

INTERNAL SEALED CLASS BasicPenSample
    INTERNAL PROPERTY X AS INT AUTO GET
    INTERNAL PROPERTY Y AS INT AUTO GET
    INTERNAL PROPERTY Row AS INT AUTO GET
    INTERNAL PROPERTY Column AS INT AUTO GET
    INTERNAL PROPERTY Down AS LOGIC AUTO GET

    INTERNAL CONSTRUCTOR(x AS INT, y AS INT, row AS INT, column AS INT, down AS LOGIC)
        SELF:X := x
        SELF:Y := y
        SELF:Row := row
        SELF:Column := column
        SELF:Down := down
    END CONSTRUCTOR
END CLASS

// Host callbacks post samples and latch down-edges. The interpreter alone
// reads and clears the latched bits, even when a press and release arrive
// between two statements.
PUBLIC SEALED CLASS BasicPeripheralInput
    PRIVATE INITONLY _gate := OBJECT{} AS OBJECT
    PRIVATE _pen := BasicPenSample{0,0,1,1,FALSE} AS BasicPenSample
    PRIVATE _lastPen := BasicPenSample{0,0,1,1,FALSE} AS BasicPenSample
    PRIVATE _penHit AS LOGIC
    PRIVATE INITONLY _axes := <INT>{128,128,128,128} AS INT[]
    PRIVATE INITONLY _buttons := LOGIC[]{4} AS LOGIC[]
    PRIVATE INITONLY _hits := LOGIC[]{4} AS LOGIC[]

    PUBLIC METHOD PostPen(x AS INT, y AS INT, row AS INT, column AS INT, down AS LOGIC) AS VOID
        Monitor.Enter(_gate)
        TRY
            VAR sample := BasicPenSample{Math.Max(0,x),Math.Max(0,y),Math.Max(1,row),Math.Max(1,column),down}
            IF down .AND. !_pen:Down
                _lastPen := sample
                _penHit := TRUE
            ENDIF
            _pen := sample
        FINALLY
            Monitor.Exit(_gate)
        END TRY
    END METHOD

    PUBLIC METHOD ReleasePen() AS VOID
        Monitor.Enter(_gate)
        TRY
            _pen := BasicPenSample{_pen:X,_pen:Y,_pen:Row,_pen:Column,FALSE}
        FINALLY
            Monitor.Exit(_gate)
        END TRY
    END METHOD

    PUBLIC METHOD PostJoystick(number AS INT, x AS INT, y AS INT, firstButton AS LOGIC, secondButton AS LOGIC) AS VOID
        IF number < 0 .OR. number > 1
            THROW ArgumentOutOfRangeException{"number"}
        ENDIF
        Monitor.Enter(_gate)
        TRY
            _axes[number*2] := Math.Clamp(x,1,254)
            _axes[number*2+1] := Math.Clamp(y,1,254)
            PostButton(number,firstButton)
            PostButton(number+2,secondButton)
        FINALLY
            Monitor.Exit(_gate)
        END TRY
    END METHOD

    PRIVATE METHOD PostButton(index AS INT, down AS LOGIC) AS VOID
        IF down .AND. !_buttons[index]
            _hits[index] := TRUE
        ENDIF
        _buttons[index] := down
    END METHOD

    INTERNAL METHOD TakePenHit() AS LOGIC
        Monitor.Enter(_gate)
        TRY
            VAR hit := _penHit
            _penHit := FALSE
            RETURN hit
        FINALLY
            Monitor.Exit(_gate)
        END TRY
    END METHOD

    INTERNAL METHOD ReadPen(selector AS INT) AS INT
        IF selector == 0
            RETURN IIF(TakePenHit(),-1,0)
        ENDIF
        Monitor.Enter(_gate)
        TRY
            SWITCH selector
            CASE 1
                RETURN _lastPen:X
            CASE 2
                RETURN _lastPen:Y
            CASE 3
                RETURN IIF(_pen:Down,-1,0)
            CASE 4
                RETURN _pen:X
            CASE 5
                RETURN _pen:Y
            CASE 6
                RETURN _lastPen:Row
            CASE 7
                RETURN _lastPen:Column
            CASE 8
                RETURN _pen:Row
            CASE 9
                RETURN _pen:Column
            END SWITCH
            THROW BasicRuntimeException{5}
        FINALLY
            Monitor.Exit(_gate)
        END TRY
    END METHOD

    INTERNAL METHOD ReadStick(axis AS INT) AS INT
        Monitor.Enter(_gate)
        TRY
            RETURN _axes[axis]
        FINALLY
            Monitor.Exit(_gate)
        END TRY
    END METHOD

    INTERNAL METHOD CopyAxes(destination AS INT[]) AS VOID
        Monitor.Enter(_gate)
        TRY
            Array.Copy(_axes,destination,_axes:Length)
        FINALLY
            Monitor.Exit(_gate)
        END TRY
    END METHOD

    INTERNAL METHOD GamePortButtons() AS INT
        Monitor.Enter(_gate)
        TRY
            // IBM Game Control Adapter: A1, A2, B1, B2 on bits 4–7.
            RETURN IIF(_buttons[0],0,16) | IIF(_buttons[2],0,32) | IIF(_buttons[1],0,64) | IIF(_buttons[3],0,128)
        FINALLY
            Monitor.Exit(_gate)
        END TRY
    END METHOD

    INTERNAL METHOD TakeTriggerHit(button AS INT) AS LOGIC
        Monitor.Enter(_gate)
        TRY
            VAR hit := _hits[button]
            _hits[button] := FALSE
            RETURN hit
        FINALLY
            Monitor.Exit(_gate)
        END TRY
    END METHOD

    INTERNAL METHOD ReadTrigger(selector AS INT) AS INT
        VAR button := selector/2
        IF selector%2 == 0
            RETURN IIF(TakeTriggerHit(button),-1,0)
        ENDIF
        Monitor.Enter(_gate)
        TRY
            RETURN IIF(_buttons[button],-1,0)
        FINALLY
            Monitor.Exit(_gate)
        END TRY
    END METHOD
END CLASS

PUBLIC INTERFACE IBasicJoystickSource
    METHOD Poll(deviceInput AS BasicPeripheralInput) AS VOID
END INTERFACE
