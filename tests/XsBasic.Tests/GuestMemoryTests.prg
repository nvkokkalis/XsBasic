USING System
USING System.IO
USING System.Threading
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

PUBLIC CLASS GuestMemoryTests
    [Fact];
    PUBLIC METHOD PokeSharesScalarArrayAndStringPayloadBytes() AS VOID
        VAR session := BasicSession{TextWriter.Null}
        VAR cancel := CancellationToken.None
        Assert.True(session:SubmitLine("A%=&H1234:IF PEEK(VARPTR(A%))<>&H34 OR PEEK(VARPTR(A%)+1)<>&H12 THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("POKE VARPTR(A%),&H78:POKE VARPTR(A%)+1,&H56:IF A%<>&H5678 THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("DEF SEG=&H13AE:IF PEEK(VARPTR(A%)-16)<>&H78 THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("DEF SEG:DIM AR%(1,1):POKE VARPTR(AR%(1,0)),9:IF AR%(1,0)<>9 OR AR%(0,1)<>0 THEN ERROR 5",cancel))
        // Verify rank, reverse dimension lengths and type/name descriptor.
        Assert.True(session:SubmitLine("IF PEEK(VARPTR(AR%(0,0))-5)<>2 OR PEEK(VARPTR(AR%(0,0))-4)<>2 OR PEEK(VARPTR(AR%(0,0))-2)<>2 THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine(e"S$=\"AB\":IF PEEK(VARPTR(S$))<>2 THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("POKE PEEK(VARPTR(S$)+1)+256!*PEEK(VARPTR(S$)+2),90:IF S$<>CHR$(90)+CHR$(66) THEN ERROR 5",cancel))
        // A valid guest name edit changes the derived table index.
        Assert.True(session:SubmitLine("POKE VARPTR(A%)-3,67:IF C%<>&H5678 OR A%<>0 THEN ERROR 5",cancel))
    END METHOD

    [Fact];
    PUBLIC METHOD CompletedMemoryAndPortWritesSurviveInvalidTerminators() AS VOID
        // GWMAIN POKE/POKEX and GWEVAL DEFNC2/FNOUT apply the effect
        // after their operands and return to the statement dispatcher.
        USING VAR session := BasicSession{TextWriter.Null}
        VAR cancel := CancellationToken.None
        Assert.True(session:SubmitLine("A%=1:P=VARPTR(A%)",cancel))
        Assert.False(session:SubmitLine(e"POKE P,7 \"X\"",cancel))
        Assert.True(session:SubmitLine("IF A%<>7 OR ERR<>0 THEN ERROR 5",cancel))
        Assert.False(session:SubmitLine(e"POKE P,256 \"X\"",cancel))
        Assert.True(session:SubmitLine("IF ERR<>5 OR A%<>7 THEN ERROR 5",cancel))
        Assert.False(session:SubmitLine(e"DEF SEG=&H40 \"X\"",cancel))
        Assert.True(session:SubmitLine("IF PEEK(&H13)+256!*PEEK(&H14)<>640 THEN ERROR 5",cancel))
        Assert.False(session:SubmitLine(e"DEF SEG \"X\"",cancel))
        Assert.True(session:SubmitLine("IF PEEK(&H13)+256!*PEEK(&H14)<>640 THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("DEF SEG:IF PEEK(P)<>7 THEN ERROR 5",cancel))
        Assert.False(session:SubmitLine(e"OUT &H61,1 \"X\"",cancel))
        Assert.True(session:SubmitLine("IF (INP(&H61) AND 3)<>1 THEN ERROR 5",cancel))
        Assert.False(session:SubmitLine(e"OUT &H61,256 \"X\"",cancel))
        Assert.True(session:SubmitLine("IF ERR<>5 OR (INP(&H61) AND 3)<>1 THEN ERROR 5",cancel))
    END METHOD

    [Fact];
    PUBLIC METHOD StoredProgramBytesCanBeEditedAndInvalidLinksRepaired() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        VAR cancel := CancellationToken.None
        Assert.True(session:SubmitLine(e"10 PRINT \"A\":END",cancel))
        Assert.True(session:SubmitLine("IF PEEK(&H1275)<>65 OR PEEK(&H1270)<>10 THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("POKE &H1275,66:LIST",cancel))
        Assert.Contains(e"PRINT \"B\"",output:ToString())
        Assert.False(session:SubmitLine(e"POKE &H1275,67 \"X\"",cancel))
        Assert.True(session:SubmitLine("LIST",cancel))
        Assert.Contains(e"PRINT \"C\"",output:ToString())
        Assert.True(session:SubmitLine("POKE &H1275,66",cancel))
        Assert.True(session:SubmitLine("L%=PEEK(&H126E):POKE &H126E,0",cancel))
        Assert.False(session:SubmitLine("LIST",cancel))
        Assert.True(session:SubmitLine("IF PEEK(&H126E)<>0 THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("POKE &H126E,L%:RUN",cancel))
        Assert.EndsWith("B"+Environment.NewLine,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD StoredPokeRefreshesTheFollowingStatementOnTheSameLine() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        VAR cancel := CancellationToken.None
        Assert.True(session:SubmitLine(e"10 POKE P%,90:PRINT \"A\":END",cancel))
        Assert.True(session:SubmitLine("P%=&H127D:IF PEEK(P%)<>65 THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("GOTO 10",cancel))
        Assert.Equal("Z"+Environment.NewLine,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD MemoryImagesHaveExactHeaderAndUseSegmentOverrideRules() AS VOID
        VAR filename := Path.Combine(Path.GetTempPath(),"xsbasic-memory-"+Guid.NewGuid():ToString("N")+".bin")
        TRY
            VAR session := BasicSession{TextWriter.Null}
            VAR cancel := CancellationToken.None
            VAR quoted := e"\""+filename+e"\""
            Assert.True(session:SubmitLine("DEF SEG=&H3000:POKE -1,26:POKE 0,123:BSAVE "+quoted+",-1,2",cancel))
            Assert.Equal(<BYTE>{0xFD,0,0x30,255,255,2,0,26,123,26},File.ReadAllBytes(filename))
            Assert.True(session:SubmitLine("POKE -1,0:POKE 0,0:DEF SEG=&H4000:BLOAD "+quoted+",5:IF PEEK(5)<>26 OR PEEK(6)<>123 THEN ERROR 5",cancel))
            Assert.True(session:SubmitLine("BLOAD "+quoted+":IF PEEK(5)<>26 THEN ERROR 5",cancel))
            Assert.True(session:SubmitLine("DEF SEG=&H3000:IF PEEK(-1)<>26 OR PEEK(0)<>123 THEN ERROR 5",cancel))
            // GIO86 INPBLK consumes the declared block and ignores any
            // remaining bytes, including ordinary data after the payload.
            File.WriteAllBytes(filename,<BYTE>{0xFD,0,0x30,0,0,3,0,65,26,66,99,100})
            Assert.True(session:SubmitLine("BLOAD "+quoted+":IF PEEK(0)<>65 OR PEEK(1)<>26 OR PEEK(2)<>66 THEN ERROR 5",cancel))
            File.WriteAllBytes(filename,<BYTE>{0xFD,0,0x30,0,0,3,0,99})
            Assert.False(session:SubmitLine("BLOAD "+quoted,cancel))
            Assert.True(session:SubmitLine("IF ERR<>54 OR PEEK(0)<>65 OR PEEK(1)<>26 OR PEEK(2)<>66 THEN ERROR 5",cancel))
        FINALLY
            File.Delete(filename)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD SpriteDiskImageCanBeRestoredIntoAnotherNumericArrayType() AS VOID
        VAR filename := Path.Combine(Path.GetTempPath(),"xsbasic-sprite-"+Guid.NewGuid():ToString("N")+".bin")
        TRY
            VAR session := BasicSession{TextWriter.Null}
            VAR cancel := CancellationToken.None
            VAR quoted := e"\""+filename+e"\""
            Assert.True(session:SubmitLine("SCREEN 7:KEY OFF:DIM A!(20),B%(40):LINE(0,0)-(15,7),4,BF:GET(0,0)-(15,7),A!",cancel))
            Assert.True(session:SubmitLine("BSAVE "+quoted+",VARPTR(A!(0)),68",cancel))
            Assert.True(session:SubmitLine("BLOAD "+quoted+",VARPTR(B%(0))",cancel))
            VAR bytes := File.ReadAllBytes(filename)
            Assert.Equal(76,bytes:Length)
            Assert.Equal((BYTE)16,bytes[7])
            Assert.Equal((BYTE)8,bytes[9])
            Assert.Equal((BYTE)255,bytes[15])
            Assert.True(session:SubmitLine("PUT (40,40),B%,PSET:IF POINT(40,40)<>4 OR POINT(55,47)<>4 OR POINT(56,47)<>0 THEN ERROR 5",cancel))
        FINALLY
            File.Delete(filename)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD MacroPointersConsumeBinaryBytesWithoutCaseConversion() AS VOID
        VAR session := BasicSession{TextWriter.Null}
        VAR cancel := CancellationToken.None
        // VARPTR(D%) has low byte 74h in an empty session. SCNVAR must
        // consume that byte as an address (a textual fetch would uppercase it).
        Assert.True(session:SubmitLine(e"D%=4:S$=\"D2\":SCREEN 7:KEY OFF:PSET(0,0),15:DRAW \"R=\"+VARPTR$(D%)+\"X\"+VARPTR$(S$)",cancel))
        Assert.True(session:SubmitLine("IF POINT(0)<>4 OR POINT(1)<>2 OR POINT(4,0)<>15 OR POINT(4,2)<>15 THEN ERROR 5",cancel))
    END METHOD

    [Fact];
    PUBLIC METHOD ProtectedDirectModeCannotAccessGuestBytes() AS VOID
        VAR filename := Path.Combine(Path.GetTempPath(),"xsbasic-memory-"+Guid.NewGuid():ToString("N")+".bas")
        TRY
            VAR session := BasicSession{TextWriter.Null}
            VAR cancel := CancellationToken.None
            VAR quoted := e"\""+filename+e"\""
            Assert.True(session:SubmitLine("10 IF PEEK(&H126D)<>0 THEN ERROR 5",cancel))
            Assert.True(session:SubmitLine("20 END",cancel))
            Assert.True(session:SubmitLine("SAVE "+quoted+",P",cancel))
            Assert.True(session:SubmitLine("LOAD "+quoted,cancel))
            Assert.False(session:SubmitLine("PRINT PEEK(&H126D)",cancel))
            Assert.False(session:SubmitLine("POKE &H126D,1",cancel))
            Assert.False(session:SubmitLine("BLOAD "+quoted,cancel))
            Assert.False(session:SubmitLine("BSAVE "+quoted+",0,1",cancel))
            Assert.False(session:SubmitLine("CALL A%",cancel))
            Assert.False(session:SubmitLine("PRINT USR(1)",cancel))
            Assert.True(session:SubmitLine("RUN",cancel))
        FINALLY
            File.Delete(filename)
        END TRY
    END METHOD
END CLASS
