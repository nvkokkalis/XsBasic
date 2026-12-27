USING System
USING System.IO
USING System.Threading
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

PUBLIC CLASS GuestStorageTests
    [Fact];
    PUBLIC METHOD ScalarsAndArraysUseHistoricalOffsetsAndRelocation() AS VOID
        VAR session := BasicSession{TextWriter.Null}
        VAR cancel := CancellationToken.None
        // Default GW-BASIC 3.23 TXTTAB and VARTAB, with four reserved FCBs.
        Assert.True(session:SubmitLine("IF FRE(0)<>60300 OR A%<>0 OR FRE(0)<>60300 THEN ERROR 5",cancel))
        Assert.False(session:SubmitLine("PRINT VARPTR(A%)",cancel))
        // BIPTRG uses type + two name bytes + extra-name count, then the value.
        Assert.True(session:SubmitLine("A%=7:IF VARPTR(A%)<>&H1274 OR FRE(0)<>60294 THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("DIM B%(1,2):B%(1,2)=12:IF VARPTR(B%(0,0))<>&H1281 OR VARPTR(B%(1,2))<>&H128B OR FRE(0)<>60271 THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("C!=5:IF VARPTR(B%(0,0))<>&H1289 OR B%(1,2)<>12 OR FRE(0)<>60263 THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("IF VARPTR$(A%)<>CHR$(2)+MKI$(&H1274) THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine(e"ERASE B%:IF FRE(\"\")<>60286 THEN ERROR 5",cancel))
    END METHOD

    [Fact];
    PUBLIC METHOD StringDescriptorsAndCollectionAccountForLiveBytes() AS VOID
        VAR session := BasicSession{TextWriter.Null}
        VAR cancel := CancellationToken.None
        Assert.True(session:SubmitLine(e"A$=\"AB\":IF VARPTR(A$)<>&H1274 OR FRE(0)<>60291 THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine(e"A$=\"C\":IF FRE(0)<>60290 OR FRE(\"\")<>60292 OR A$<>\"C\" THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine(e"DIM S$(1):S$(0)=\"XY\":S$(1)=\"Z\":SWAP S$(0),A$:IF S$(0)<>\"C\" OR A$<>\"XY\" THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("ERASE S$:IF FRE(CHR$(0))<>60291 THEN ERROR 5",cancel))
    END METHOD

    [Fact];
    PUBLIC METHOD ClearLimitedMemoryAndStackAndPreservesConfiguration() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        VAR cancel := CancellationToken.None
        Assert.True(session:SubmitLine("CLEAR ,6000,256:IF FRE(0)<>1022 THEN ERROR 5",cancel))
        Assert.False(session:SubmitLine("DIM A%(600)",cancel))
        Assert.Contains("Out of memory",output:ToString())
        Assert.True(session:SubmitLine("CLEAR:IF FRE(0)<>1022 THEN ERROR 5",cancel))
        Assert.False(session:SubmitLine("CLEAR ,,100",cancel))
        Assert.True(session:SubmitLine("CLEAR ,65534,512:IF FRE(0)<>60300 THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("10 GOSUB 10",cancel))
        Assert.True(session:SubmitLine("CLEAR ,,256",cancel))
        Assert.False(session:SubmitLine("RUN",cancel))
        Assert.Contains("Out of memory in 10",output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD TemporaryStringsUseTheHeapAndAssignmentTransfersTheirStorage() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        VAR cancel := CancellationToken.None
        Assert.True(session:SubmitLine("CLEAR ,5300,512:IF FRE(0)<>66 THEN ERROR 5",cancel))
        Assert.False(session:SubmitLine("PRINT STRING$(100,65)",cancel))
        Assert.Contains("Out of string space",output:ToString())
        Assert.True(session:SubmitLine("A$=STRING$(10,65):IF FRE(0)<>49 OR LEN(A$)<>10 THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("PRINT STRING$(10,66);:IF FRE(0)<>49 THEN ERROR 5",cancel))
    END METHOD

    [Fact];
    PUBLIC METHOD StoredProgramAndLiteralStorageShareTheGuestSegment() AS VOID
        VAR session := BasicSession{TextWriter.Null}
        VAR cancel := CancellationToken.None
        // Stored ASCII characters in string literals remain in the program.
        // The only new storage here is the seven-byte scalar descriptor.
        Assert.True(session:SubmitLine(e"10 A$=\"ABC\":END",cancel))
        // One linked record: header 4, encoded A$= (3 bytes), literal 5,
        // colon and END (2), and terminating zero = 15 bytes.
        Assert.True(session:SubmitLine("IF FRE(0)<>60285 THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("RUN",cancel))
        Assert.True(session:SubmitLine(e"IF FRE(0)<>60278 OR A$<>\"ABC\" OR VARPTR(A$)<>&H1283 THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("RENUM 100",cancel))
        Assert.True(session:SubmitLine(e"IF FRE(0)<>60278 OR A$<>\"ABC\" THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("NEW",cancel))
        Assert.True(session:SubmitLine("IF FRE(0)<>60300 THEN ERROR 5",cancel))
    END METHOD
END CLASS
