USING System
USING System.Collections.Generic
USING System.Threading
NAMESPACE XsBasic.Core

// GWSTS PLYTAB/NOTTAB, PPAUS2, PLYDOT and PLYMET. The original
// integer frequency and duration tables are shared with the speaker queue.
INTERNAL SEALED CLASS BasicMusicPlayer
    PRIVATE STATIC INITONLY Frequencies := <INT>{4186,4435,4699,4978,5274,5588,5920,6272,6645,7040,7459,7902} AS INT[]
    PRIVATE INITONLY _sound AS BasicSoundEngine
    PRIVATE _octave := 4 AS INT
    PRIVATE _tempo := 120 AS INT
    PRIVATE _length := 4 AS INT
    PRIVATE _articulation := 3 AS INT

    INTERNAL CONSTRUCTOR(soundEngine AS BasicSoundEngine)
        _sound := soundEngine
    END CONSTRUCTOR

    INTERNAL METHOD Reset() AS VOID
        _octave := 4
        _tempo := 120
        _length := 4
        _articulation := 3
        _sound:Background := FALSE
        _sound:Stop()
    END METHOD

    INTERNAL METHOD Play(source AS STRING, runtime AS BasicRuntime, cancellation AS CancellationToken) AS VOID
        _sound:BeginPlay()
        VAR frames := Stack<BasicMacroReader>{}
        frames:Push(BasicMacroReader{source,runtime,cancellation,TRUE})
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
            CASE 'A'
            CASE 'B'
            CASE 'C'
            CASE 'D'
            CASE 'E'
            CASE 'F'
            CASE 'G'
                VAR pitch := LetterPitch(command,macro)
                Schedule(NoteFrequency(pitch,_octave),ReadNoteLength(macro),macro,cancellation)
            CASE 'N'
                VAR note := InRange(macro:ReadNumber(FALSE,0),0,84)
                VAR frequency := IIF(note == 0,0,NoteFrequency((note-1)%12,(note-1)/12))
                // PLYNUM joins PLYNU3 and accepts a note-length override
                // after the numeric note's terminated argument.
                Schedule(frequency,ReadNoteLength(macro),macro,cancellation)
            CASE 'P'
                VAR length := InRange(macro:ReadNumber(FALSE,0),0,64)
                IF length > 0
                    Schedule(0,length,macro,cancellation)
                ENDIF
            CASE 'O'
                _octave := InRange(macro:ReadNumber(FALSE,0),0,6)
            CASE '>'
                _octave := Math.Min(6,_octave+1)
            CASE '<'
                _octave := Math.Max(0,_octave-1)
            CASE 'L'
                _length := InRange(macro:ReadNumber(FALSE,0),1,64)
            CASE 'T'
                _tempo := InRange(macro:ReadNumber(FALSE,0),32,255)
            CASE 'M'
                SWITCH macro:Take()
                CASE 'L'
                    _articulation := 1
                CASE 'S'
                    _articulation := 2
                CASE 'N'
                    _articulation := 3
                CASE 'B'
                    _sound:Background := TRUE
                CASE 'F'
                    _sound:Background := FALSE
                OTHERWISE
                    THROW BasicRuntimeException{5}
                END SWITCH
            CASE 'X'
                VAR nested := macro:ReadVariable():StringValue()
                IF nested:Length > 0
                    runtime:RequireStack(frames:Count*4)
                    frames:Push(BasicMacroReader{nested,runtime,cancellation,TRUE})
                ENDIF
            OTHERWISE
                THROW BasicRuntimeException{5}
            END SWITCH
        ENDDO
        IF !_sound:Background
            _sound:WaitForDrain(cancellation)
        ENDIF
    END METHOD

    PRIVATE STATIC METHOD InRange(value AS INT, minimum AS INT, maximum AS INT) AS INT
        IF value < minimum .OR. value > maximum
            THROW BasicRuntimeException{5}
        ENDIF
        RETURN value
    END METHOD

    PRIVATE METHOD ReadNoteLength(macro AS BasicMacroReader) AS INT
        VAR following := macro:Peek()
        // PLYNU3 calls VALSC2 directly, which reads digits without VARGET
        // or sign processing. Use L with a variable for a default length.
        IF following >= '0' .AND. following <= '9'
            VAR specified := InRange(macro:ReadNumber(FALSE,0),0,64)
            RETURN IIF(specified == 0,_length,specified)
        ENDIF
        macro:Match(';')
        RETURN _length
    END METHOD

    PRIVATE STATIC METHOD LetterPitch(command AS CHAR, macro AS BasicMacroReader) AS INT
        VAR pitch := <INT>{9,11,0,2,4,5,7}[command-'A']
        IF macro:Match('#') .OR. macro:Match('+')
            pitch++
            IF command == 'B' .OR. command == 'E'
                THROW BasicRuntimeException{5}
            ENDIF
        ELSEIF macro:Match('-')
            pitch--
            IF command == 'C' .OR. command == 'F'
                THROW BasicRuntimeException{5}
            ENDIF
        ENDIF
        RETURN pitch
    END METHOD

    PRIVATE STATIC METHOD NoteFrequency(pitch AS INT, octave AS INT) AS INT
        VAR divisor := 1 << (6-octave)
        RETURN (Frequencies[pitch]+divisor/2)/divisor
    END METHOD

    PRIVATE METHOD Schedule(frequency AS INT, length AS INT, macro AS BasicMacroReader, cancellation AS CancellationToken) AS VOID
        // DONOTE's duration units are 2.5 ms. Repeated dots multiply the
        // integer duration by 3/2, just as PLYDOT does.
        VAR units := 96000/(_tempo*length)
        DO WHILE macro:Match('.')
            units := units*3/2
            IF units > 65535
                THROW BasicRuntimeException{5}
            ENDIF
        ENDDO
        IF units == 0
            RETURN
        ENDIF
        VAR sounding := units
        VAR gap := 0
        IF frequency != 0 .AND. _articulation != 1
            sounding := Math.Max(1,IIF(_articulation == 2,units*3/4,units*7/8))
            // PLYNO6/PLYNO7 shift the original duration independently
            // for the quiet interval. Both calculations truncate.
            gap := IIF(_articulation == 2,units/4,units/8)
        ENDIF
        _sound:Enqueue(BasicSpeakerTone{frequency,TimeSpan.FromMilliseconds(sounding*2.5)},cancellation)
        IF gap > 0
            _sound:Enqueue(BasicSpeakerTone{0,TimeSpan.FromMilliseconds(gap*2.5)},cancellation)
        ENDIF
    END METHOD
END CLASS
