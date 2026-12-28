USING System
USING System.Collections.Generic
USING System.Threading
NAMESPACE XsBasic.Core

INTERNAL SEALED PARTIAL CLASS BasicGraphicsState
    PRIVATE _drawScale := 4 AS INT
    PRIVATE _drawAngle AS INT
    PRIVATE _drawColor := 7 AS INT

    PUBLIC METHOD SetDrawingColor(attribute AS INT) AS VOID
        _drawColor := attribute
    END METHOD

    PUBLIC METHOD Draw(source AS STRING, runtime AS BasicRuntime, cancellation AS CancellationToken) AS VOID
        RequireGraphics()
        VAR frames := Stack<BasicMacroReader>{}
        frames:Push(BasicMacroReader{source,runtime,cancellation})
        VAR blankMove := FALSE
        VAR returnAfter := FALSE
        DO WHILE frames:Count > 0
            cancellation.ThrowIfCancellationRequested()
            VAR macro := frames:Peek()
            IF macro:AtEnd()
                frames:Pop()
                LOOP
            ENDIF
            VAR command := macro:Take()
            SWITCH command
            CASE ';'
                LOOP
            CASE 'B'
                blankMove := TRUE
            CASE 'N'
                returnAfter := TRUE
            CASE 'S'
                VAR scale := macro:ReadNumber(FALSE,0)
                IF scale < 1 .OR. scale > 255
                    THROW BasicRuntimeException{5}
                ENDIF
                _drawScale := scale
            CASE 'A'
                VAR angle := macro:ReadNumber(FALSE,0)
                IF angle < 0 .OR. angle > 3
                    THROW BasicRuntimeException{5}
                ENDIF
                _drawAngle := angle*90
            CASE 'T'
                macro:Require('A')
                VAR angle := macro:ReadNumber(FALSE,0)
                IF angle < -360 .OR. angle > 360
                    THROW BasicRuntimeException{5}
                ENDIF
                _drawAngle := angle
            CASE 'C'
                // DCOLR passes the low byte of the macro's integer to SETATR.
                _drawColor := AttributeValue(macro:ReadNumber(FALSE,0,wordMagnitude := TRUE) & 255)
            CASE 'P'
                VAR fillColor := macro:ReadNumber(FALSE,0)
                macro:Require(',')
                VAR border := macro:ReadNumber(FALSE,0)
                PaintSolid(_current,fillColor,border,cancellation)
            CASE 'X'
                VAR nested := macro:ReadVariable():StringValue()
                IF nested:Length > 0
                    // MACLNG checks for a two-word continuation on the stack.
                    runtime:RequireStack(frames:Count*4)
                    frames:Push(BasicMacroReader{nested,runtime,cancellation})
                ENDIF
            CASE 'M'
                VAR relative := macro:Peek() == '+' .OR. macro:Peek() == '-'
                VAR horizontal := macro:ReadNumber(FALSE,0)
                macro:Require(',')
                VAR vertical := macro:ReadNumber(FALSE,0)
                VAR destination := IIF(relative,RelativeDrawPoint(horizontal,vertical),BasicPixelPoint{;
                    BasicArithmetic.IntegerValue((REAL8)horizontal+OriginX),BasicArithmetic.IntegerValue((REAL8)vertical+OriginY)})
                MoveDraw(destination,REF blankMove,REF returnAfter,cancellation)
            CASE 'U'
            CASE 'D'
            CASE 'L'
            CASE 'R'
            CASE 'E'
            CASE 'F'
            CASE 'G'
            CASE 'H'
                VAR distance := macro:ReadNumber(TRUE,1,wordMagnitude := TRUE)
                // DRUP/DRLEFT and the diagonal routines negate DX in a word.
                VAR opposite := BasicValueBytes.SignedWord((-distance) & 0xffff)
                VAR horizontal := IIF(command == 'R' .OR. command == 'E' .OR. command == 'F',distance,;
                    IIF(command == 'L' .OR. command == 'G' .OR. command == 'H',opposite,0))
                VAR vertical := IIF(command == 'D' .OR. command == 'F' .OR. command == 'G',distance,;
                    IIF(command == 'U' .OR. command == 'E' .OR. command == 'H',opposite,0))
                MoveDraw(RelativeDrawPoint(horizontal,vertical),REF blankMove,REF returnAfter,cancellation)
            OTHERWISE
                THROW BasicRuntimeException{5}
            END SWITCH
        ENDDO
    END METHOD

    PRIVATE METHOD RelativeDrawPoint(horizontal AS INT, vertical AS INT) AS BasicPixelPoint
        // DSCLDE truncates signed offsets toward zero after applying S/4.
        VAR x := (horizontal*_drawScale)/4
        VAR y := (vertical*_drawScale)/4
        VAR aspect := DefaultAspect
        VAR angle := (_drawAngle+360)%360
        LOCAL rotatedX AS REAL8
        LOCAL rotatedY AS REAL8
        SWITCH angle
        CASE 0
            rotatedX := x
            rotatedY := y
        CASE 90
            rotatedX := y/aspect
            rotatedY := -x*aspect
        CASE 180
            rotatedX := -x
            rotatedY := -y
        CASE 270
            rotatedX := -y/aspect
            rotatedY := x*aspect
        OTHERWISE
            VAR radians := angle*Math.PI/180.0
            VAR sine := Math.Sin(radians)
            VAR cosine := Math.Cos(radians)
            rotatedX := x*cosine+y*sine/aspect
            rotatedY := y*cosine-x*sine*aspect
        END SWITCH
        RETURN BasicPixelPoint{BasicArithmetic.IntegerValue(_current:X+Math.Round(rotatedX,MidpointRounding.AwayFromZero)),;
            BasicArithmetic.IntegerValue(_current:Y+Math.Round(rotatedY,MidpointRounding.AwayFromZero))}
    END METHOD

    PRIVATE METHOD MoveDraw(destination AS BasicPixelPoint, blankMove REF LOGIC, returnAfter REF LOGIC, cancellation AS CancellationToken) AS VOID
        IF !blankMove
            VAR start := ClampEndpoint(_current)
            VAR finish := ClampEndpoint(destination)
            VAR phase := 0
            DrawLinePixels(start:X,start:Y,finish:X,finish:Y,_drawColor,0xffff,REF phase,cancellation)
        ENDIF
        IF !returnAfter
            _current := destination
        ENDIF
        blankMove := FALSE
        returnAfter := FALSE
        Changed()
    END METHOD
END CLASS
