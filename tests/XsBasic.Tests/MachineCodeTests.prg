USING System
USING System.Globalization
USING System.IO
USING System.Threading
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

PUBLIC CLASS MachineCodeTests
    [Fact];
    PUBLIC METHOD CallPassesLiveNearPointersInSourceOrder() AS VOID
        USING VAR session := BasicSession{TextWriter.Null}
        // PUSH BP; MOV BP,SP; MOV SI,[BP+8]; MOV AX,[SI];
        // MOV SI,[BP+6]; ADD [SI],AX; POP BP; RETF 4.
        Install(session,0x5000,0x100,"5589E58B76088B048B760601045DCA0400")
        Submit(session,"A%=7:DIM N%(1):N%(1)=9:T%=&H100")
        Submit(session,"CALL T%(A%,N%(1)):IF N%(1)<>16 OR A%<>7 THEN ERROR 5")
        Submit(session,"CALL T%(A%,N%(1)):IF N%(1)<>23 THEN ERROR 5")
    END METHOD

    [Fact];
    PUBLIC METHOD CallsPassesFarPointersAndRejectsRelocatedArrayAddresses() AS VOID
        USING VAR output := StringWriter{}
        USING VAR session := BasicSession{output}
        // Save ES, use the far argument at SS:[BP+6], and restore ES.
        Install(session,0x5000,0x100,"5589E506C4760626C7043412075DCA0400")
        Submit(session,"DIM N%(2):T%=&H100:CALLS T%(N%(2)):IF N%(2)<>&H1234 THEN ERROR 5")
        Assert.False(session:SubmitLine("CALLS T%(N%(2),UNDEFINED%)",CancellationToken.None))
        Assert.Contains("Illegal function call",output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD CallCanChangeStringBytesThroughTheDescriptor() AS VOID
        USING VAR session := BasicSession{TextWriter.Null}
        Install(session,0x5000,0x100,"5589E58B76068B7401C604805DCA0200")
        Submit(session,e"AT%=&H100:S$=CHR$(65)+\"BC\":CALL AT%(S$)")
        Submit(session,e"IF ASC(S$)<>128 OR MID$(S$,2)<>\"BC\" THEN ERROR 5")
    END METHOD

    [Fact];
    PUBLIC METHOD UsrUsesTheCurrentSegmentAndExactMbfAccumulatorLayout() AS VOID
        USING VAR session := BasicSession{TextWriter.Null}
        Install(session,0x5000,0x100,"830705CB")
        Install(session,0x5000,0x110,"80770280CB")
        Install(session,0x5000,0x120,"FE47FCCB")
        Submit(session,"DEF USR=&H100:DEF USR1=&H110:DEF USR2=&H120")
        Submit(session,"IF USR(7)<>12 OR USR1(1.5!)<>-1.5! OR USR1(1.25#)<>-1.25# THEN ERROR 5")
        Submit(session,"IF ASC(MKD$(USR2(1#)))<>1 THEN ERROR 5")
        Install(session,0x5100,0x100,"830709CB")
        Submit(session,"IF USR0(7)<>16 THEN ERROR 5")
        Submit(session,"CLEAR")
        Submit(session,"IF USR0(7)<>16 THEN ERROR 5")
        Submit(session,"NEW")
        Submit(session,"DEF SEG=&H5000:IF USR0(7)<>12 THEN ERROR 5")
    END METHOD

    [Fact];
    PUBLIC METHOD UsrStringDescriptorSupportsVariablesAndTemporaryResults() AS VOID
        USING VAR session := BasicSession{TextWriter.Null}
        // MOV SI,DX; MOV SI,[SI+1]; INC BYTE PTR [SI]; RETF.
        Install(session,0x5000,0x100,"89D68B7401FE04CB")
        Submit(session,e"DEF USR9=&H100:S$=CHR$(65):R$=USR9(S$):IF S$<>\"B\" OR R$<>\"B\" THEN ERROR 5")
        Submit(session,e"IF USR9(CHR$(65)+\"XYZ\")<>\"BXYZ\" THEN ERROR 5")
        Submit(session,e"IF USR9(\"A\")<>\"B\" THEN ERROR 5")
    END METHOD

    [Fact];
    PUBLIC METHOD MachineStringOperationsAndWordPortsUpdateSharedVideo() AS VOID
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null}
        USING VAR session := BasicSession{terminal}
        // Save ES; set ES=B800h; fill three words with character X and
        // attribute 1Eh; restore ES. This is the actual text aperture.
        Install(session,0x5000,0x100,"06B800B88EC0BF0000B90300B8581EFCF3AB07CB")
        Submit(session,"SCREEN 0:KEY OFF:T%=&H100:CALL T%")
        Submit(session,"IF SCREEN(1,1)<>88 OR SCREEN(1,3)<>88 OR SCREEN(1,2,1)<>30 THEN ERROR 5")
        // OUT DX,AX drives consecutive EGA index and data ports.
        Install(session,0x5000,0x120,"BAC403B80201EFCB")
        Submit(session,"SCREEN 7:T%=&H120:CALL T%:DEF SEG=&HA000:POKE 0,128:IF POINT(0,0)<>1 THEN ERROR 5")
    END METHOD

    [Fact];
    PUBLIC METHOD FaultsAndLimitsReleaseTheBorrowedStack() AS VOID
        USING VAR output := StringWriter{}
        VAR terminal := BasicTextTerminal{TextReader.Null,output}
        VAR options := BasicSessionOptions{machineInstructionLimit := 100}
        USING VAR session := BasicSession{terminal,BasicPrinters{},FALSE,options}
        Install(session,0x5000,0x100,"EBFE")
        Install(session,0x5000,0x110,"CB")
        Install(session,0x5000,0x120,"F4")
        Install(session,0x5000,0x130,"8DC0")
        Install(session,0x5000,0x140,"31C0F6F0CB")
        Submit(session,"T%=&H100")
        Assert.False(session:SubmitLine("CALL T%",CancellationToken.None))
        Assert.Contains("instruction limit",session:LastMachineDiagnostic)
        Assert.Contains("Advanced Feature",output:ToString())
        Submit(session,"T%=&H110:CALL T%")
        Assert.False(session:SubmitLine("CALL T%(T%)",CancellationToken.None))
        Assert.Contains("call frame",session:LastMachineDiagnostic)
        Assert.False(session:SubmitLine("T%=&H120:CALL T%",CancellationToken.None))
        Assert.Contains("HLT",session:LastMachineDiagnostic)
        Assert.False(session:SubmitLine("T%=&H130:CALL T%",CancellationToken.None))
        Assert.Contains("LEA requires a memory operand",session:LastMachineDiagnostic)
        Assert.False(session:SubmitLine("T%=&H140:CALL T%",CancellationToken.None))
        Assert.Contains("Division by zero",output:ToString())
        Submit(session,"T%=&H110:CALL T%")
    END METHOD

    [Fact];
    PUBLIC METHOD UnlimitedGuestCodeStillObservesCancellation() AS VOID
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null}
        VAR options := BasicSessionOptions{machineInstructionLimit := 0}
        USING VAR session := BasicSession{terminal,BasicPrinters{},FALSE,options}
        Install(session,0x5000,0x100,"EBFE")
        Install(session,0x5000,0x110,"CB")
        Submit(session,"T%=&H100")
        USING VAR cancellation := CancellationTokenSource{}
        cancellation:CancelAfter(50)
        Assert.False(session:SubmitLine("CALL T%",cancellation:Token))
        Submit(session,"T%=&H110:CALL T%")
    END METHOD

    [Fact];
    PUBLIC METHOD MemoryImagesCanInstallExecutableUsrRoutines() AS VOID
        VAR filename := Path.Combine(Path.GetTempPath(),"xsbasic-code-"+Guid.NewGuid():ToString("N")+".bin")
        TRY
            // FD image at 5000:0100, ADD WORD PTR [BX],5; RETF.
            File.WriteAllBytes(filename,<BYTE>{0xFD,0,0x50,0,1,4,0,0x83,0x07,0x05,0xCB})
            USING VAR session := BasicSession{TextWriter.Null}
            VAR quoted := e"\""+filename+e"\""
            Submit(session,"DEF SEG=&H5000:BLOAD "+quoted)
            Submit(session,"DEF USR=&H100:IF USR(7)<>12 THEN ERROR 5")
            Submit(session,"DEF SEG=&H5100:BLOAD "+quoted+",256")
            Submit(session,"IF USR(7)<>12 THEN ERROR 5")
        FINALLY
            File.Delete(filename)
        END TRY
    END METHOD

    [Fact];
    PUBLIC METHOD ArrayAndClearReservedBytesCanContainMachineCode() AS VOID
        USING VAR session := BasicSession{TextWriter.Null}
        Submit(session,"DIM M%(1):M%(0)=&H0783:M%(1)=&HCB05:DEF SEG:DEF USR=VARPTR(M%(0))")
        Submit(session,"IF USR(7)<>12 THEN ERROR 5")
        Submit(session,"CLEAR ,32768:DEF SEG:POKE 33000,131:POKE 33001,7:POKE 33002,5:POKE 33003,203")
        Submit(session,"DEF USR=33000:IF USR(9)<>14 THEN ERROR 5")
    END METHOD

    [Fact];
    PUBLIC METHOD MachineFaultsEnterTheOrdinaryBasicErrorHandler() AS VOID
        USING VAR session := BasicSession{TextWriter.Null}
        Install(session,0x5000,0x100,"F4")
        Install(session,0x5000,0x110,"CB")
        Submit(session,"10 ON ERROR GOTO 100")
        Submit(session,"20 DEF SEG=&H5000:T%=&H100:CALL T%")
        Submit(session,"30 T%=&H110:CALL T%:END")
        Submit(session,"100 E%=ERR:L%=ERL:RESUME NEXT")
        Submit(session,"RUN")
        Submit(session,"ON ERROR GOTO 0:IF E%<>73 OR L%<>20 THEN ERROR 5")
    END METHOD

    [Fact];
    PUBLIC METHOD MachineStackExhaustionUsesBasicMemoryErrorAndRecovers() AS VOID
        USING VAR output := StringWriter{}
        USING VAR session := BasicSession{output}
        Install(session,0x5000,0x100,"50EBFD")
        Install(session,0x5000,0x110,"CB")
        Submit(session,"T%=&H100")
        Assert.False(session:SubmitLine("CALL T%",CancellationToken.None))
        Assert.Contains("Out of memory",output:ToString())
        Assert.Contains("stack exhausted",session:LastMachineDiagnostic)
        Submit(session,"T%=&H110:CALL T%")
    END METHOD

    [Fact];
    PUBLIC METHOD BothHostsShareTheValidatedMachineInstructionLimitOption() AS VOID
        Assert.Equal(10000000L,BasicHostOptions{Array.Empty<STRING>()}:SessionOptions:MachineInstructionLimit)
        Assert.Equal(0L,BasicHostOptions{<STRING>{"--machine-instruction-limit","0"}}:SessionOptions:MachineInstructionLimit)
        Assert.Throws<ArgumentException>({ => BasicHostOptions{<STRING>{"--machine-instruction-limit","-1"}} })
        Assert.Throws<ArgumentException>({ => BasicHostOptions{<STRING>{"--machine-instruction-limit","0","--machine-instruction-limit","1"}} })
    END METHOD

    INTERNAL STATIC METHOD Install(session AS BasicSession, segmentValue AS INT, address AS INT, hex AS STRING) AS VOID
        Submit(session,"DEF SEG=&H"+segmentValue:ToString("X4",CultureInfo.InvariantCulture))
        VAR bytes := Convert.FromHexString(hex)
        FOR VAR index := 0 UPTO bytes:Length-1
            Submit(session,i"POKE {address+index},{(INT)bytes[index]}")
        NEXT
    END METHOD

    INTERNAL STATIC METHOD Submit(session AS BasicSession, source AS STRING) AS VOID
        Assert.True(session:SubmitLine(source,CancellationToken.None),source)
    END METHOD
END CLASS
