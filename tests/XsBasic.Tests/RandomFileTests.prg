USING System
USING System.IO
USING System.Threading
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

PUBLIC CLASS RandomFileTests
    PRIVATE STATIC METHOD SetFilename(session AS BasicSession, filename AS STRING) AS VOID
        Assert.True(session:SubmitLine(e"F$=\""+filename+e"\"",CancellationToken.None))
    END METHOD

    [Fact];
    PUBLIC METHOD FieldDescriptorsShareGuestBytesAndSurviveCollection() AS VOID
        VAR filename := Path.Combine(Path.GetTempPath(),Guid.NewGuid():ToString("N")+".DAT")
        TRY
            USING VAR session := BasicSession{TextWriter.Null}
            VAR cancel := CancellationToken.None
            SetFilename(session,filename)
            Assert.True(session:SubmitLine("OPEN F$ AS #1 LEN=8:FIELD #1,4 AS A$,4 AS B$:FIELD 1,8 AS R$",cancel))
            Assert.True(session:SubmitLine(e"LSET A$=\"AB\":RSET B$=\"Z\":MID$(A$,2,1)=\"X\"",cancel))
            Assert.True(session:SubmitLine(e"IF R$<>\"AX     Z\" THEN ERROR 5",cancel))
            // GETPTR gives block+6, FD_DAT is at block+194.
            Assert.True(session:SubmitLine(e"POKE VARPTR(#1)+191,66:IF A$<>\"AX B\" THEN ERROR 5",cancel))
            Assert.True(session:SubmitLine("DIM S$(1):FIELD #1,4 AS S$(0),4 AS S$(1):SWAP S$(0),S$(1)",cancel))
            Assert.True(session:SubmitLine(e"LSET S$(0)=\"Q\":IF B$<>\"Q   \" THEN ERROR 5",cancel))
            Assert.True(session:SubmitLine(e"A$=\"separate\":X=FRE(\"\"):IF R$<>\"AX BQ   \" OR A$<>\"separate\" THEN ERROR 5",cancel))
            Assert.True(session:SubmitLine("PUT 1,2:IF LOC(1)<>2 OR LOF(1)<>16 THEN ERROR 5",cancel))
            Assert.True(session:SubmitLine("GET #1,1:IF R$<>STRING$(8,0) OR EOF(1)<>0 THEN ERROR 5",cancel))
            Assert.True(session:SubmitLine(e"GET #1:IF R$<>\"AX BQ   \" OR LOC(1)<>2 OR EOF(1)<>0 THEN ERROR 5",cancel))
            Assert.True(session:SubmitLine(e"CLOSE 1:IF R$<>\"AX BQ   \" THEN ERROR 5",cancel))
            Assert.True(session:SubmitLine(e"OPEN F$ AS #1 LEN=8:IF R$<>STRING$(8,0) OR A$<>\"separate\" THEN ERROR 5",cancel))
            Assert.True(session:SubmitLine("GET #1,3:IF EOF(1)<>-1 OR LOC(1)<>3 OR R$<>STRING$(8,0) THEN ERROR 5",cancel))
            Assert.False(session:SubmitLine("FIELD #1,9 AS B$",cancel))
            Assert.True(session:SubmitLine("IF ERR<>50 THEN ERROR 5",cancel))
            Assert.True(session:SubmitLine("CLOSE",cancel))
            VAR expected := BYTE[]{16}
            Array.Copy(BasicText.Encode("AX BQ   "),0,expected,8,8)
            Assert.Equal(expected,File.ReadAllBytes(filename))
        FINALLY
            File.Delete(filename)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD FieldResolvesTargetBeforeTypeAndBufferWidthChecks() AS VOID
        // DSKCOM FIELD calls PTRGET followed by FRCSTR and the width check.
        VAR filename := Path.Combine(Path.GetTempPath(),Guid.NewGuid():ToString("N")+".DAT")
        TRY
            USING VAR session := BasicSession{TextWriter.Null}
            VAR cancel := CancellationToken.None
            SetFilename(session,filename)
            Assert.True(session:SubmitLine("OPEN F$ AS #1 LEN=4:DIM A%(0):FIELD #1,4 AS R$",cancel))
            Assert.False(session:SubmitLine("FIELD #1,2 AS Z%",cancel))
            Assert.True(session:SubmitLine("IF ERR<>13 OR VARPTR(Z%)=0 THEN ERROR 5",cancel))
            Assert.False(session:SubmitLine("FIELD #1,2 AS A%(1)",cancel))
            Assert.True(session:SubmitLine("IF ERR<>9 THEN ERROR 5",cancel))
            Assert.False(session:SubmitLine("FIELD #1,5 AS W$",cancel))
            Assert.True(session:SubmitLine("IF ERR<>50 OR VARPTR(W$)=0 OR LEN(W$)<>0 THEN ERROR 5",cancel))
            Assert.False(session:SubmitLine("FIELD #1,2 AS X$,4 AS Y$",cancel))
            Assert.True(session:SubmitLine("IF ERR<>50 OR LEN(X$)<>2 OR LEN(Y$)<>0 OR VARPTR(Y$)=0 THEN ERROR 5",cancel))
            Assert.True(session:SubmitLine(e"LSET R$=\"ABCD\":IF X$<>\"AB\" THEN ERROR 5",cancel))
            Assert.True(session:SubmitLine("CLOSE",cancel))
        FINALLY
            File.Delete(filename)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD ResumeRechecksCompletedFieldWithoutReevaluatingItsWidth() AS VOID
        // DSKCOM LOPFLD returns after binding. NEWSTT records the bad
        // terminator, so RESUME preserves the random sequence and binding.
        VAR filename := Path.Combine(Path.GetTempPath(),Guid.NewGuid():ToString("N")+".DAT")
        TRY
            USING VAR output := StringWriter{}
            USING VAR session := BasicSession{output}
            VAR cancel := CancellationToken.None
            FOREACH source AS STRING IN <STRING>{"10 ON ERROR GOTO 900",;
                e"20 OPEN \"R\",1,\""+filename+e"\",4","30 A=RND(-1):B=RND(1):A=RND(-1)",;
                "40 FIELD #1,1+0*RND(1) AS S$ PRINT","50 WRITE LEN(S$),RND(0)=B,N%:CLOSE:END",;
                "900 N%=N%+1","910 IF N%=1 THEN RESUME","920 RESUME NEXT"}
                Assert.True(session:SubmitLine(source,cancel),source)
            NEXT
            Assert.True(session:SubmitLine("RUN",cancel))
            Assert.Equal("1,-1,2"+Environment.NewLine,output:ToString())
        FINALLY
            File.Delete(filename)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD CompletedRecordTransfersPrecedeFinalSyntaxValidation() AS VOID
        // GIO86 DPUTG requires the comma before the record expression,
        // then transfers before returning to NEWSTT.
        VAR filename := Path.Combine(Path.GetTempPath(),Guid.NewGuid():ToString("N")+".DAT")
        TRY
            USING VAR output := StringWriter{}
            USING VAR session := BasicSession{output}
            VAR cancel := CancellationToken.None
            FOREACH source AS STRING IN <STRING>{"10 ON ERROR GOTO 900",;
                e"20 OPEN \"R\",1,\""+filename+e"\",4:FIELD #1,4 AS R$",e"30 LSET R$=\"ABCD\"",;
                "40 PUT #1,1 PRINT","50 IF LOC(1)<>1 OR LOF(1)<>4 THEN ERROR 5",;
                e"60 LSET R$=\"WXYZ\"","70 GET #1,1 PRINT",e"80 IF R$<>\"ABCD\" OR LOC(1)<>1 THEN ERROR 5",;
                e"90 LSET R$=\"WXYZ\"","100 PUT #1 PRINT","110 IF LOF(1)<>4 OR LOC(1)<>1 THEN ERROR 5",;
                "120 GET #1 PRINT",e"130 IF R$<>\"WXYZ\" OR LOC(1)<>1 THEN ERROR 5",;
                "140 PUT #1,2","150 GET #1,3 PRINT","160 IF R$<>STRING$(4,0) OR LOC(1)<>3 OR EOF(1)<>-1 THEN ERROR 5",;
                "170 GET #1,0 PRINT","180 IF LOC(1)<>3 THEN ERROR 5","190 CLOSE:END",;
                "900 WRITE ERR,ERL:RESUME NEXT"}
                Assert.True(session:SubmitLine(source,cancel),source)
            NEXT
            Assert.True(session:SubmitLine("RUN",cancel))
            VAR nl := Environment.NewLine
            Assert.Equal(String.Concat("2,40",nl,"2,70",nl,"2,100",nl,"2,120",nl,"2,150",nl,"63,170",nl),output:ToString())
            Assert.Equal(BasicText.Encode("ABCDWXYZ"),File.ReadAllBytes(filename))
        FINALLY
            File.Delete(filename)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD OverlappingFieldCopiesFollowForwardAndPaddingOrder() AS VOID
        // DSKCOM COPLOP and BLKFIL copy live bytes forward, with RSET
        // leading blanks written before the copy and LSET blanks after it.
        VAR filename := Path.Combine(Path.GetTempPath(),Guid.NewGuid():ToString("N")+".DAT")
        TRY
            USING VAR session := BasicSession{TextWriter.Null}
            VAR cancel := CancellationToken.None
            SetFilename(session,filename)
            Assert.True(session:SubmitLine("OPEN F$ AS #1 LEN=8:FIELD #1,8 AS R$:FIELD #1,2 AS P$,4 AS A$:FIELD #1,4 AS B$",cancel))
            Assert.True(session:SubmitLine(e"LSET R$=\"ABCDEFGH\":LSET A$=B$:IF R$<>\"ABABABGH\" THEN ERROR 5",cancel))
            Assert.True(session:SubmitLine("PUT #1,1:FIELD #1,6 AS D$:FIELD #1,2 AS S$",cancel))
            Assert.True(session:SubmitLine(e"LSET R$=\"ABCDEFGH\":RSET D$=S$:IF R$<>\"      GH\" THEN ERROR 5",cancel))
            Assert.True(session:SubmitLine("PUT #1,2:DIM V$(1):FIELD #1,2 AS P$,4 AS V$(0):FIELD #1,4 AS V$(1)",cancel))
            Assert.True(session:SubmitLine(e"LSET R$=CHR$(130)+CHR$(255)+\"CDEFGH\":MID$(V$(0),1)=V$(1)",cancel))
            Assert.True(session:SubmitLine("PUT #1,3:CLOSE #1",cancel))
            VAR expected := BYTE[]{24}
            Array.Copy(BasicText.Encode("ABABABGH      GH"),expected,16)
            Array.Copy(<BYTE>{130,255,130,255,130,255,71,72},0,expected,16,8)
            Assert.Equal(expected,File.ReadAllBytes(filename))
        FINALLY
            File.Delete(filename)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD InvalidInputDestinationsLeaveRandomBufferAtTheSameByte() AS VOID
        VAR filename := Path.Combine(Path.GetTempPath(),Guid.NewGuid():ToString("N")+".DAT")
        TRY
            File.WriteAllBytes(filename,BasicText.Encode(e"11,22\r\nZ"))
            USING VAR session := BasicSession{TextWriter.Null}
            VAR cancel := CancellationToken.None
            SetFilename(session,filename)
            Assert.True(session:SubmitLine("OPEN F$ AS #1 LEN=8:GET #1,1:DIM A%(0),S$(0)",cancel))
            Assert.False(session:SubmitLine("INPUT #1,A%(1)",cancel))
            Assert.True(session:SubmitLine("IF ERR<>9 THEN ERROR 5",cancel))
            Assert.True(session:SubmitLine("INPUT #1,B%:IF B%<>11 THEN ERROR 5",cancel))
            Assert.False(session:SubmitLine("LINE INPUT #1,S$(1)",cancel))
            Assert.True(session:SubmitLine("IF ERR<>9 THEN ERROR 5",cancel))
            Assert.True(session:SubmitLine(e"LINE INPUT #1,T$:IF T$<>\"22\" THEN ERROR 5",cancel))
            Assert.True(session:SubmitLine("CLOSE",cancel))
        FINALLY
            File.Delete(filename)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD RandomRecordsSupportSequentialBufferIoAndAccessModes() AS VOID
        VAR filename := Path.Combine(Path.GetTempPath(),Guid.NewGuid():ToString("N")+".DAT")
        TRY
            USING VAR session := BasicSession{TextWriter.Null}
            VAR cancel := CancellationToken.None
            SetFilename(session,filename)
            Assert.True(session:SubmitLine(e"OPEN F$ AS #1 LEN=12:PRINT #1,\"AB\";:WRITE #1,7:PUT #1:CLOSE 1",cancel))
            VAR expected := BYTE[]{12}
            Array.Copy(BasicText.Encode(e"AB7\r\n"),0,expected,0,5)
            Assert.Equal(expected,File.ReadAllBytes(filename))
            Assert.True(session:SubmitLine(e"OPEN F$ ACCESS READ AS #1 LEN=12:GET #1:IF INPUT$(2,#1)<>\"AB\" THEN ERROR 5",cancel))
            Assert.True(session:SubmitLine("INPUT #1,A%:IF A%<>7 THEN ERROR 5",cancel))
            Assert.True(session:SubmitLine("GET #1,1:S$=INPUT$(12,#1):IF LEN(S$)<>12 THEN ERROR 5",cancel))
            Assert.False(session:SubmitLine("PRINT INPUT$(1,#1)",cancel))
            Assert.True(session:SubmitLine("IF ERR<>50 THEN ERROR 5",cancel))
            Assert.False(session:SubmitLine("PUT 1,1",cancel))
            Assert.True(session:SubmitLine("IF ERR<>75 THEN ERROR 5",cancel))
            Assert.True(session:SubmitLine("GET #1,33554432:IF LOC(1)<>33554432 OR EOF(1)<>-1 THEN ERROR 5",cancel))
            Assert.False(session:SubmitLine("GET #1,0",cancel))
            Assert.True(session:SubmitLine("IF ERR<>63 THEN ERROR 5",cancel))
            Assert.True(session:SubmitLine("CLOSE 1:OPEN F$ ACCESS WRITE AS #1 LEN=12",cancel))
            Assert.False(session:SubmitLine("GET 1",cancel))
            Assert.True(session:SubmitLine("IF ERR<>75 THEN ERROR 5",cancel))
            Assert.True(session:SubmitLine("CLOSE",cancel))
            Assert.Equal(expected,File.ReadAllBytes(filename))
            File.WriteAllBytes(filename,<BYTE>{65,66,67})
            Assert.True(session:SubmitLine(e"OPEN F$ AS 1 LEN=12:FIELD 1,12 AS R$:GET 1:IF R$<>\"ABC\"+STRING$(9,0) OR EOF(1)<>-1 THEN ERROR 5",cancel))
            Assert.True(session:SubmitLine("CLOSE",cancel))
        FINALLY
            File.Delete(filename)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD RecordLocksProtectOtherFileNumbersAndReleaseOnClose() AS VOID
        VAR filename := Path.Combine(Path.GetTempPath(),Guid.NewGuid():ToString("N")+".DAT")
        TRY
            File.WriteAllBytes(filename,BYTE[]{24})
            USING VAR session := BasicSession{TextWriter.Null}
            VAR cancel := CancellationToken.None
            SetFilename(session,filename)
            Assert.True(session:SubmitLine("OPEN F$ AS 1 LEN=8:OPEN F$ AS #2 LEN=8",cancel))
            Assert.True(session:SubmitLine("LOCK #1,1 TO 2",cancel))
            Assert.False(session:SubmitLine("GET #2,1",cancel))
            Assert.True(session:SubmitLine("IF ERR<>70 THEN ERROR 5",cancel))
            Assert.True(session:SubmitLine("GET #2,3",cancel))
            Assert.False(session:SubmitLine("LOCK #2,2",cancel))
            Assert.False(session:SubmitLine("UNLOCK #1,1",cancel))
            Assert.True(session:SubmitLine("UNLOCK #1,1 TO 2:GET #2,1",cancel))
            Assert.True(session:SubmitLine("LOCK #1,TO 3:CLOSE #1:LOCK #2,3:UNLOCK #2,3",cancel))
            Assert.True(session:SubmitLine("LOCK #2:UNLOCK #2:CLOSE",cancel))
        FINALLY
            File.Delete(filename)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD NativeRangeLocksEnforceSharedFileAccess() AS VOID
        IF !OperatingSystem.IsWindows()
            RETURN
        ENDIF
        VAR filename := Path.Combine(Path.GetTempPath(),Guid.NewGuid():ToString("N")+".DAT")
        TRY
            File.WriteAllBytes(filename,BYTE[]{16})
            USING VAR session := BasicSession{TextWriter.Null}
            VAR cancel := CancellationToken.None
            SetFilename(session,filename)
            Assert.True(session:SubmitLine("OPEN F$ SHARED AS 1 LEN=8",cancel))
            BEGIN USING VAR other := FileStream{filename,FileMode.Open,FileAccess.ReadWrite,FileShare.ReadWrite}
                other:Lock(0,8)
                Assert.False(session:SubmitLine("GET #1,1",cancel))
                Assert.True(session:SubmitLine("IF ERR<>70 THEN ERROR 5",cancel))
                Assert.True(session:SubmitLine("GET #1,2",cancel))
                other:Unlock(0,8)
                Assert.True(session:SubmitLine("GET #1,1",cancel))
            END USING
            Assert.True(session:SubmitLine("CLOSE",cancel))
        FINALLY
            File.Delete(filename)
        END TRY
    END METHOD
END CLASS
