USING System
USING System.Collections.Generic
USING System.Globalization
USING System.IO
USING System.Threading
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

PUBLIC CLASS ReferenceStateFormTests
    PRIVATE STATIC METHOD Submit(session AS BasicSession, source AS STRING) AS VOID
        Assert.True(session:SubmitLine(source,CancellationToken.None),source)
    END METHOD

    [Theory];
    [InlineData("/M:10000",10000)];
    [InlineData("/m:12000,600",9600)];
    [InlineData("/M:,600",9600)];
    [InlineData("/M:&H2710",10000)];
    [InlineData("/M:65535,65535",65534)];
    PUBLIC METHOD StartupMemoryCeilingAppliesToClearAndAllocation(argument AS STRING, ceiling AS INT) AS VOID
        VAR options := BasicHostOptions{<STRING>{argument}}
        Assert.Equal(ceiling,options:SessionOptions:MaximumMemory)
        USING VAR session := BasicSession{BasicTextTerminal{TextReader.Null,TextWriter.Null},BasicPrinters{},FALSE,options:SessionOptions}
        VAR expected := (ceiling-5234):ToString(CultureInfo.InvariantCulture)
        Submit(session,"IF FRE(0)<>"+expected+" THEN ERROR 5")
        Submit(session,"CLEAR 0,8000,256:IF FRE(0)<>3022 THEN ERROR 5")
        Submit(session,"CLEAR 1:IF FRE(0)<>3022 THEN ERROR 5")
        Submit(session,"CLEAR ,"+ceiling:ToString(CultureInfo.InvariantCulture)+",512:IF FRE(0)<>"+expected+" THEN ERROR 5")
        IF ceiling < 65534
            Assert.False(session:SubmitLine("CLEAR ,"+(ceiling+1):ToString(CultureInfo.InvariantCulture),CancellationToken.None))
            Submit(session,"IF ERR<>5 OR FRE(0)<>"+expected+" THEN ERROR 5")
        ENDIF
    END METHOD

    [Fact];
    PUBLIC METHOD StartupMemoryOptionsValidateCombinedWorkspace() AS VOID
        Assert.Equal(10000,BasicHostOptions{<STRING>{"--max-memory","10000"}}:SessionOptions:MaximumMemory)
        FOREACH argument AS STRING IN <STRING>{"/M:","/M:,","/M:0","/M:-1","/M:65536","/M:,0","/M:10000,1","/M:10000,6,7"}
            Assert.Throws<ArgumentException>({ => BasicHostOptions{<STRING>{argument}} })
        NEXT
        Assert.Throws<ArgumentException>({ => BasicHostOptions{<STRING>{"/M:10000","/F:10","/S:512"}} })
        Assert.Throws<ArgumentException>({ => BasicHostOptions{<STRING>{"/M:10000","--max-memory","12000"}} })
    END METHOD

    [Fact];
    PUBLIC METHOD StartupResolvesBasExtensionAndMountedDrive() AS VOID
        VAR targetDirectory := Path.Combine(Path.GetTempPath(),Guid.NewGuid():ToString("N"))
        Directory.CreateDirectory(targetDirectory)
        VAR programFile := Path.Combine(targetDirectory,"START.BAS")
        VAR explicitFile := Path.Combine(targetDirectory,"RAW")
        TRY
            File.WriteAllText(programFile,"10 PRINT 123:END"+Environment.NewLine)
            File.WriteAllText(explicitFile,"10 PRINT 456:END"+Environment.NewLine)
            VAR mounts := Dictionary<CHAR,STRING>{}
            mounts:Add('A',targetDirectory)
            VAR options := BasicSessionOptions{3,128,mounts,'A'}
            USING VAR output := StringWriter{}
            USING VAR session := BasicSession{BasicTextTerminal{TextReader.Null,output},BasicPrinters{},FALSE,options}
            Assert.True(session:RunFile("A:START",CancellationToken.None))
            Assert.True(session:RunFile("START",CancellationToken.None))
            Assert.True(session:RunFile(Path.Combine(targetDirectory,"START"),CancellationToken.None))
            Assert.True(session:RunFile(explicitFile,CancellationToken.None))
            Assert.Equal(String.Concat(" 123 ",Environment.NewLine," 123 ",Environment.NewLine," 123 ",Environment.NewLine," 456 ",Environment.NewLine),output:ToString())
            Assert.Throws<ArgumentException>({ => BasicHostOptions{<STRING>{Path.Combine(targetDirectory,"START"),"--printer",programFile}} })
            Assert.Throws<ArgumentException>({ => BasicHostOptions{<STRING>{"A:START","--mount","A="+targetDirectory,"--printer",programFile}} })
        FINALLY
            File.Delete(programFile)
            File.Delete(explicitFile)
            Directory.Delete(targetDirectory)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD DeferredMachineCodeDeclarationsAndCallsAreRecognized() AS VOID
        USING VAR output := StringWriter{}
        USING VAR session := BasicSession{output}
        Submit(session,"DEF USR=0:DEF USR9=&HFFFF:DEF SEG:A%=0:DIM N%(1)")
        FOREACH source AS STRING IN <STRING>{"CALL A%","CALL A%(N%(0),A%)","CALLS A%","CALLS A%(A%)","PRINT USR(1)","PRINT USR9(2)","PRINT USR0(CHR$(65))"}
            output:GetStringBuilder():Clear()
            Assert.False(session:SubmitLine(source,CancellationToken.None),source)
            Assert.Contains("Advanced Feature",output:ToString())
        NEXT
        FOREACH source AS STRING IN <STRING>{"CALL 0","CALL A%(1)","CALLS A%()","DEF USR10=1","DEF USR9","PRINT USR10(1)","PRINT USR0(1,2)"}
            output:GetStringBuilder():Clear()
            Assert.False(session:SubmitLine(source,CancellationToken.None),source)
            Assert.Contains("Syntax error",output:ToString())
        NEXT
        output:GetStringBuilder():Clear()
        Assert.False(session:SubmitLine("DEF USR=65536",CancellationToken.None))
        Assert.Contains("Overflow",output:ToString())
        output:GetStringBuilder():Clear()
        Assert.False(session:SubmitLine("CALL A$",CancellationToken.None))
        Assert.Contains("Type mismatch",output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD DefaultTypesDimensionsAndStringAssignmentAlternatives() AS VOID
        USING VAR session := BasicSession{TextWriter.Null}
        Submit(session,e"DEFSTR A-C:DEFDBL D,F-G:DEFSNG H:DEFINT I-K:LET A=\"ABC\":D=1:F=2:H=3:I=4")
        Submit(session,"IF ASC(VARPTR$(A))<>3 OR ASC(VARPTR$(D))<>8 OR ASC(VARPTR$(F))<>8 OR ASC(VARPTR$(H))<>4 OR ASC(VARPTR$(I))<>2 THEN ERROR 5")
        Submit(session,"OPTION BASE 1:DIM Z%,M%(2),N#[2,3]:M%(2)=7:N#[2,3]=8:Z%=9:IF Z%<>9 OR M%(2)<>7 OR N#[2,3]<>8 THEN ERROR 5")
        Submit(session,"SWAP Z%,M%(2):IF Z%<>7 OR M%(2)<>9 THEN ERROR 5")
        Submit(session,e"MID$(A,2)=\"xyz\":IF A<>\"Axy\" THEN ERROR 5")
        Submit(session,e"LSET A=\"Q\":IF A<>\"Q  \" THEN ERROR 5")
        Submit(session,e"RSET A=\"Z\":IF A<>\"  Z\" THEN ERROR 5")
        Submit(session,"ERASE M%,N#:DIM M%(2),N#[2,3]:IF M%(2)<>0 OR N#[2,3]<>0 THEN ERROR 5")
    END METHOD

    [Fact];
    PUBLIC METHOD DataEmptyFieldsRestoreAndParameterlessFunctions() AS VOID
        USING VAR output := StringWriter{}
        USING VAR session := BasicSession{output}
        Submit(session,e"10 DATA ,,\"Q\",,5")
        Submit(session,"20 DEF FN V%=7")
        Submit(session,e"30 READ A%,B$,C$,D%,E%:IF A%<>0 OR B$<>\"\" OR C$<>\"Q\" OR D%<>0 OR E%<>5 THEN ERROR 5")
        Submit(session,"40 IF FNV%<>7 THEN ERROR 5")
        Submit(session,"50 END")
        Submit(session,"RUN")
        Submit(session,"RESTORE 10:READ A%:RESTORE:READ B%:IF A%<>0 OR B%<>0 THEN ERROR 5")
        Assert.False(session:SubmitLine("PRINT FNV%()",CancellationToken.None))
        Assert.Contains("Syntax error",output:ToString())
        Submit(session,"NEW")
        Submit(session,"10 DEF FN V%()=7")
        output:GetStringBuilder():Clear()
        Assert.False(session:SubmitLine("RUN",CancellationToken.None))
        Assert.Contains("Syntax error in 10",output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD ConditionalJumpReturnAndResumeAlternatives() AS VOID
        USING VAR session := BasicSession{TextWriter.Null}
        FOREACH source AS STRING IN <STRING>{"10 IF 0 THEN 999 ELSE 20","20 IF 1 GOTO 30","30 IF 1, THEN A%=1 ELSE ERROR 5","40 GO SUB 100 IGNORE","50 GO TO 60 IGNORE","60 IF A%<>2 THEN ERROR 5","70 ON ERROR GOTO 200:ERROR 6","80 IF A%<>3 THEN ERROR 5","90 END","100 A%=A%+1:RETURN 50","200 IF ERR<>6 OR ERL<>70 THEN END","210 A%=A%+1:RESUME 80"}
            Submit(session,source)
        NEXT
        Submit(session,"RUN")
        Submit(session,"IF A%<>3 THEN ERROR 5")
        Submit(session,"NEW")
        FOREACH source AS STRING IN <STRING>{"10 ON ERROR GOTO 100","20 IF A%=0 THEN ERROR 5","30 IF A%<>1 THEN ERROR 6","40 STOP:A%=2:END","100 A%=1:RESUME 0"}
            Submit(session,source)
        NEXT
        Submit(session,"RUN")
        Submit(session,"CONT IGNORED")
        Submit(session,"IF A%<>2 THEN ERROR 5")
        Submit(session,"ELSE IGNORED")
    END METHOD
END CLASS
