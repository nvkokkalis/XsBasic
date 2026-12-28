USING System
USING System.IO
USING System.Threading
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

PUBLIC CLASS GraphicsDrawingTests
    PRIVATE STATIC METHOD Pixel(frame AS BasicIndexedSnapshot, x AS INT, y AS INT) AS INT
        RETURN frame:Pixels[y*frame:Mode:PixelWidth+x]
    END METHOD

    [Fact];
    PUBLIC METHOD PointAndStepPreserveGraphicsAccumulator() AS VOID
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null}
        VAR session := BasicSession{terminal}
        Assert.True(session:SubmitLine("IF POINT(0)<>0 THEN ERROR 5",CancellationToken.None))
        Assert.True(session:SubmitLine("SCREEN 1:KEY OFF:PSET (40.5,50.5),2",CancellationToken.None))
        Assert.True(session:SubmitLine("IF POINT(41,51)<>2 OR POINT(0)<>41 OR POINT(1)<>51 THEN ERROR 5",CancellationToken.None))
        Assert.True(session:SubmitLine("IF POINT(90,90)<>0 OR POINT(-1,0)<>-1 THEN ERROR 5",CancellationToken.None))
        Assert.True(session:SubmitLine("PSET STEP(2,-3),255:PRESET (41,51)",CancellationToken.None))
        VAR frame := (BasicIndexedSnapshot)terminal:CaptureDisplaySnapshot()
        Assert.Equal(0,Pixel(frame,41,51))
        Assert.Equal(3,Pixel(frame,43,48))
        Assert.True(session:SubmitLine("IF POINT(0)<>41 OR POINT(1)<>51 THEN ERROR 5",CancellationToken.None))
        Assert.True(session:SubmitLine("SCREEN 0:IF POINT(0)<>41 THEN ERROR 5",CancellationToken.None))
        Assert.False(session:SubmitLine("PSET (1,1)",CancellationToken.None))
    END METHOD

    [Theory];
    [InlineData(FALSE)];
    [InlineData(TRUE)];
    PUBLIC METHOD CompletedGraphicsArgumentsMutatePixelsBeforeTerminatorValidation(ega AS LOGIC) AS VOID
        // GENGRP ATRENT/PSETC, ADVGRP CIRC1/CIRC2 and MACLNG return
        // after drawing. Unparsed optional arguments still need commas.
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null,IIF(ega,BasicVideoProfile.Ega,BasicVideoProfile.Cga)}
        USING VAR session := BasicSession{terminal}
        VAR cancel := CancellationToken.None
        // Trap the errors within BASIC so diagnostic text cannot overwrite
        // the graphics whose side effects are being checked.
        FOREACH source AS STRING IN <STRING>{"10 ON ERROR GOTO 900",;
            IIF(ega,"20 SCREEN 7:KEY OFF:CLS","20 SCREEN 1:KEY OFF:CLS"),;
            e"30 PSET(20,20),2 \"X\"",e"40 PSET(21,21) \"X\"",;
            e"50 PSET(22,22),256 \"X\"","60 PSET(23,23),2",;
            e"70 PRESET(23,23),0 \"X\"","80 PSET(24,24),,",;
            e"90 CIRCLE(50,50),4,2,,,1 \"X\"",e"100 CIRCLE(80,80),4,2 \"X\"",;
            e"110 DRAW \"BM100,100C2R4\" 123",e"120 DRAW \"Z\" 123",;
            "130 IF E%<>9 THEN ERROR 5","140 END",;
            "900 IF ERR=5 AND (ERL=50 OR ERL=120) THEN E%=E%+1:RESUME NEXT",;
            "910 IF ERR=2 AND (ERL=30 OR ERL=40 OR ERL=70 OR ERL=80 OR ERL=90 OR ERL=100 OR ERL=110) THEN E%=E%+1:RESUME NEXT",;
            "920 ERROR 5"}
            Assert.True(session:SubmitLine(source,cancel),source)
        NEXT
        Assert.True(session:SubmitLine("RUN",cancel))
        VAR frame := Assert.IsType<BasicIndexedSnapshot>(terminal:CaptureDisplaySnapshot())
        Assert.Equal(2,Pixel(frame,20,20))
        Assert.Equal(0,Pixel(frame,21,21))
        Assert.Equal(0,Pixel(frame,22,22))
        Assert.Equal(0,Pixel(frame,23,23))
        Assert.Equal(terminal:Foreground,Pixel(frame,24,24))
        Assert.Equal(2,Pixel(frame,54,50))
        Assert.Equal(0,Pixel(frame,84,80))
        Assert.Equal(2,Pixel(frame,102,100))
    END METHOD

    [Fact];
    PUBLIC METHOD ViewFillBorderClippingAndClsUseTheSameViewport() AS VOID
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null}
        VAR session := BasicSession{terminal}
        Assert.True(session:SubmitLine("SCREEN 7:KEY OFF:VIEW (10,20)-(20,30),1,2",CancellationToken.None))
        Assert.True(session:SubmitLine("IF POINT(0)<>5 OR POINT(1)<>5 THEN ERROR 5",CancellationToken.None))
        Assert.True(session:SubmitLine("PSET (0,0),3:PSET STEP(1,2),4:PSET (-1,0),5",CancellationToken.None))
        VAR frame := (BasicIndexedSnapshot)terminal:CaptureDisplaySnapshot()
        Assert.Equal(3,Pixel(frame,10,20))
        Assert.Equal(4,Pixel(frame,11,22))
        Assert.Equal(1,Pixel(frame,20,30))
        Assert.Equal(2,Pixel(frame,9,20))
        Assert.Equal(2,Pixel(frame,21,31))
        Assert.Equal(0,Pixel(frame,8,20))
        Assert.True(session:SubmitLine("IF POINT(-1,0)<>-1 THEN ERROR 5",CancellationToken.None))
        Assert.True(session:SubmitLine("CLS 1",CancellationToken.None))
        VAR cleared := (BasicIndexedSnapshot)terminal:CaptureDisplaySnapshot()
        Assert.Equal(0,Pixel(cleared,10,20))
        Assert.Equal(0,Pixel(cleared,20,30))
        Assert.Equal(2,Pixel(cleared,9,20))
        Assert.True(session:SubmitLine("VIEW SCREEN (10,20)-(20,30):PSET (15,25),7:VIEW",CancellationToken.None))
        Assert.Equal(7,Pixel((BasicIndexedSnapshot)terminal:CaptureDisplaySnapshot(),15,25))
    END METHOD

    [Fact];
    PUBLIC METHOD WindowMapsCartesianAndScreenCoordinates() AS VOID
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null}
        VAR session := BasicSession{terminal}
        Assert.True(session:SubmitLine("SCREEN 7:KEY OFF:VIEW (10,20)-(110,120):WINDOW (0,0)-(10,10)",CancellationToken.None))
        Assert.True(session:SubmitLine("PSET (0,0),2:PSET (10,10),3",CancellationToken.None))
        VAR frame := (BasicIndexedSnapshot)terminal:CaptureDisplaySnapshot()
        Assert.Equal(2,Pixel(frame,10,120))
        Assert.Equal(3,Pixel(frame,110,20))
        Assert.True(session:SubmitLine("IF PMAP(5,0)<>50 OR PMAP(5,1)<>50 OR PMAP(50,2)<>5 OR PMAP(50,3)<>5 THEN ERROR 5",CancellationToken.None))
        Assert.True(session:SubmitLine("IF POINT(0)<>100 OR POINT(1)<>0 OR POINT(2)<>10 OR POINT(3)<>10 THEN ERROR 5",CancellationToken.None))
        Assert.True(session:SubmitLine("WINDOW SCREEN (0,0)-(10,10):PSET (5,5),4:PSET STEP(.5,1),6",CancellationToken.None))
        VAR screenFrame := (BasicIndexedSnapshot)terminal:CaptureDisplaySnapshot()
        Assert.Equal(4,Pixel(screenFrame,60,70))
        Assert.Equal(6,Pixel(screenFrame,65,80))
        Assert.True(session:SubmitLine("WINDOW:PSET (1,1),9",CancellationToken.None))
        Assert.Equal(9,Pixel((BasicIndexedSnapshot)terminal:CaptureDisplaySnapshot(),11,21))
        Assert.False(session:SubmitLine("WINDOW (1,1)-(1,2)",CancellationToken.None))
    END METHOD

    [Fact];
    PUBLIC METHOD LineUsesOriginalIntegerTieRuleAndStyleBits() AS VOID
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null}
        VAR session := BasicSession{terminal}
        // GENGRP DOGRPH and GWSTS LINLP3 advance the minor axis on >=.
        Assert.True(session:SubmitLine("SCREEN 7:KEY OFF:LINE (10,10)-(14,12),3",CancellationToken.None))
        VAR frame := (BasicIndexedSnapshot)terminal:CaptureDisplaySnapshot()
        Assert.Equal(3,Pixel(frame,10,10))
        Assert.Equal(3,Pixel(frame,11,11))
        Assert.Equal(3,Pixel(frame,12,11))
        Assert.Equal(3,Pixel(frame,13,12))
        Assert.Equal(3,Pixel(frame,14,12))
        Assert.Equal(0,Pixel(frame,11,10))
        Assert.True(session:SubmitLine("LINE (30,40)-(36,40),4,,&HAAAA:LINE -STEP(0,2),5",CancellationToken.None))
        VAR styled := (BasicIndexedSnapshot)terminal:CaptureDisplaySnapshot()
        FOR VAR x := 30 UPTO 35
            Assert.Equal(IIF(x%2 == 0,4,0),Pixel(styled,x,40))
        NEXT
        Assert.Equal(5,Pixel(styled,36,40))
        Assert.Equal(5,Pixel(styled,36,42))
        Assert.True(session:SubmitLine("IF POINT(0)<>36 OR POINT(1)<>42 THEN ERROR 5",CancellationToken.None))
    END METHOD

    [Fact];
    PUBLIC METHOD LineBoxesAndViewportClipWithoutChangingLastPoint() AS VOID
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null}
        VAR session := BasicSession{terminal}
        Assert.True(session:SubmitLine("SCREEN 8:KEY OFF:LINE (50,50)-(54,54),2,B:LINE (60,60)-(62,62),5,BF",CancellationToken.None))
        VAR frame := (BasicIndexedSnapshot)terminal:CaptureDisplaySnapshot()
        Assert.Equal(2,Pixel(frame,50,52))
        Assert.Equal(2,Pixel(frame,52,54))
        Assert.Equal(0,Pixel(frame,52,52))
        FOR VAR y := 60 UPTO 62
            FOR VAR x := 60 UPTO 62
                Assert.Equal(5,Pixel(frame,x,y))
            NEXT
        NEXT
        Assert.True(session:SubmitLine("VIEW SCREEN (80,80)-(90,90):LINE (70,85)-(100,85),6",CancellationToken.None))
        VAR clipped := (BasicIndexedSnapshot)terminal:CaptureDisplaySnapshot()
        Assert.Equal(0,Pixel(clipped,79,85))
        Assert.Equal(6,Pixel(clipped,80,85))
        Assert.Equal(6,Pixel(clipped,90,85))
        Assert.Equal(0,Pixel(clipped,91,85))
        Assert.True(session:SubmitLine("IF POINT(0)<>100 OR POINT(1)<>85 THEN ERROR 5",CancellationToken.None))
    END METHOD

    [Fact];
    PUBLIC METHOD CircleUsesTheOriginalDoubledCoordinateOctants() AS VOID
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null}
        VAR session := BasicSession{terminal}
        // ADVGRP CIRCLP: doubled radius, plot even Y and reflect CPLOT8.
        Assert.True(session:SubmitLine("SCREEN 7:KEY OFF:CIRCLE (100,100),4,3,,,1",CancellationToken.None))
        VAR frame := (BasicIndexedSnapshot)terminal:CaptureDisplaySnapshot()
        VAR rows := <STRING>{"...###...",".##...##.",".#.....#.","#.......#","#.......#","#.......#",".#.....#.",".##...##.","...###..."}
        FOR VAR y := 0 UPTO 8
            FOR VAR x := 0 UPTO 8
                Assert.Equal(IIF(rows[y][x] == '#',3,0),Pixel(frame,96+x,96+y))
            NEXT
        NEXT
        Assert.True(session:SubmitLine("IF POINT(0)<>100 OR POINT(1)<>100 THEN ERROR 5",CancellationToken.None))
    END METHOD

    [Fact];
    PUBLIC METHOD EllipseAspectAndWindowRadiusUseModeGeometry() AS VOID
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null}
        VAR session := BasicSession{terminal}
        Assert.True(session:SubmitLine("SCREEN 1:KEY OFF:CIRCLE (80,80),6,2:CIRCLE (120,80),6,3,,,2",CancellationToken.None))
        VAR frame := (BasicIndexedSnapshot)terminal:CaptureDisplaySnapshot()
        Assert.Equal(2,Pixel(frame,86,80))
        Assert.Equal(2,Pixel(frame,80,75))
        Assert.Equal(0,Pixel(frame,80,74))
        Assert.Equal(3,Pixel(frame,123,80))
        Assert.Equal(3,Pixel(frame,120,74))
        Assert.Equal(0,Pixel(frame,124,80))
        Assert.True(session:SubmitLine("VIEW SCREEN (10,20)-(110,120):WINDOW SCREEN (0,0)-(10,10):CIRCLE (5,5),1,1,,,1",CancellationToken.None))
        VAR mapped := (BasicIndexedSnapshot)terminal:CaptureDisplaySnapshot()
        Assert.Equal(1,Pixel(mapped,70,70))
        Assert.Equal(1,Pixel(mapped,60,60))
    END METHOD

    [Fact];
    PUBLIC METHOD CircleArcsWrapAndNegativeAnglesDrawRadii() AS VOID
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null}
        VAR session := BasicSession{terminal}
        Assert.True(session:SubmitLine("SCREEN 7:KEY OFF:CIRCLE (100,100),4,5,-.0001,-1.570796,1",CancellationToken.None))
        VAR frame := (BasicIndexedSnapshot)terminal:CaptureDisplaySnapshot()
        Assert.Equal(5,Pixel(frame,104,100))
        Assert.Equal(5,Pixel(frame,100,96))
        Assert.Equal(5,Pixel(frame,101,100))
        Assert.Equal(5,Pixel(frame,100,99))
        Assert.Equal(5,Pixel(frame,100,100))
        Assert.Equal(0,Pixel(frame,96,100))
        Assert.Equal(0,Pixel(frame,100,104))
        Assert.True(session:SubmitLine("CIRCLE STEP(20,0),4,6,4.712389,1.570796,1",CancellationToken.None))
        VAR wrapped := (BasicIndexedSnapshot)terminal:CaptureDisplaySnapshot()
        Assert.Equal(6,Pixel(wrapped,120,96))
        Assert.Equal(6,Pixel(wrapped,124,100))
        Assert.Equal(6,Pixel(wrapped,120,104))
        Assert.Equal(0,Pixel(wrapped,116,100))
        Assert.False(session:SubmitLine("CIRCLE (140,100),4,3,7",CancellationToken.None))
    END METHOD

    [Fact];
    PUBLIC METHOD PaintFillsOnlyTheConnectedNonBoundaryPixels() AS VOID
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null}
        VAR session := BasicSession{terminal}
        // ADVGRP PAINT scans spans and queues neighbors above and below.
        Assert.True(session:SubmitLine("SCREEN 7:KEY OFF:LINE (40,40)-(46,46),2,B:PAINT (42,42),3,2",CancellationToken.None))
        VAR frame := (BasicIndexedSnapshot)terminal:CaptureDisplaySnapshot()
        FOR VAR y := 39 UPTO 47
            FOR VAR x := 39 UPTO 47
                VAR expected := 0
                IF x >= 40 .AND. x <= 46 .AND. y >= 40 .AND. y <= 46
                    expected := IIF(x == 40 .OR. x == 46 .OR. y == 40 .OR. y == 46,2,3)
                ENDIF
                Assert.Equal(expected,Pixel(frame,x,y))
            NEXT
        NEXT
        Assert.True(session:SubmitLine("PAINT (40,40),4,2:IF POINT(0)<>40 OR POINT(1)<>40 THEN ERROR 5",CancellationToken.None))
        Assert.Equal(2,Pixel((BasicIndexedSnapshot)terminal:CaptureDisplaySnapshot(),40,40))
        Assert.True(session:SubmitLine("VIEW SCREEN (60,60)-(65,65):PAINT (62,62),5",CancellationToken.None))
        VAR clipped := (BasicIndexedSnapshot)terminal:CaptureDisplaySnapshot()
        Assert.Equal(5,Pixel(clipped,60,60))
        Assert.Equal(5,Pixel(clipped,65,65))
        Assert.Equal(0,Pixel(clipped,59,60))
        Assert.Equal(0,Pixel(clipped,65,66))
    END METHOD

    [Fact];
    PUBLIC METHOD PaintPackedCgaTilesAreAnchoredToTheScreen() AS VOID
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null}
        VAR session := BasicSession{terminal}
        Assert.True(session:SubmitLine("SCREEN 1:KEY OFF:LINE (40,40)-(47,45),3,B:PAINT (45,42),CHR$(&H6C),3",CancellationToken.None))
        VAR frame := (BasicIndexedSnapshot)terminal:CaptureDisplaySnapshot()
        VAR pattern := <INT>{1,2,3,0}
        FOR VAR y := 41 UPTO 44
            FOR VAR x := 41 UPTO 46
                Assert.Equal(pattern[x%4],Pixel(frame,x,y))
            NEXT
        NEXT
        Assert.Equal(3,Pixel(frame,40,42))
        Assert.Equal(0,Pixel(frame,48,42))
        Assert.True(session:SubmitLine("SCREEN 2:KEY OFF:LINE (40,40)-(50,44),1,B:PAINT (42,42),CHR$(&HAA),1",CancellationToken.None))
        VAR monochrome := (BasicIndexedSnapshot)terminal:CaptureDisplaySnapshot()
        FOR VAR x := 41 UPTO 49
            Assert.Equal(IIF(x%2 == 0,1,0),Pixel(monochrome,x,42))
        NEXT
    END METHOD

    [Fact];
    PUBLIC METHOD PaintEgaTilesDecodeSeparatePlanesAndPartialRows() AS VOID
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null}
        VAR session := BasicSession{terminal}
        Assert.True(session:SubmitLine("SCREEN 7:KEY OFF:LINE (39,40)-(48,44),15,B:PAINT (42,42),CHR$(&HAA)+CHR$(&HCC)+CHR$(&HF0),15",CancellationToken.None))
        VAR frame := (BasicIndexedSnapshot)terminal:CaptureDisplaySnapshot()
        VAR paletteIndices := <INT>{7,6,5,4,3,2,1,0}
        FOR VAR x := 40 UPTO 47
            Assert.Equal(paletteIndices[x%8],Pixel(frame,x,42))
        NEXT
        VAR mono := BasicTextTerminal{TextReader.Null,TextWriter.Null,BasicVideoProfile.EgaMono}
        VAR monoSession := BasicSession{mono}
        Assert.True(monoSession:SubmitLine("SCREEN 10:KEY OFF:LINE (39,40)-(48,44),3,B:PAINT (42,42),CHR$(&HAA)+CHR$(&HCC),3",CancellationToken.None))
        VAR monoFrame := (BasicIndexedSnapshot)mono:CaptureDisplaySnapshot()
        VAR monoIndices := <INT>{3,2,1,0}
        FOR VAR x := 40 UPTO 47
            Assert.Equal(monoIndices[x%4],Pixel(monoFrame,x,42))
        NEXT
    END METHOD

    [Fact];
    PUBLIC METHOD PaintBackgroundPatternControlsExistingTileBoundaries() AS VOID
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null}
        VAR session := BasicSession{terminal}
        Assert.True(session:SubmitLine("SCREEN 2:KEY OFF:LINE (39,39)-(48,46),1,B:T$=CHR$(0)+CHR$(&HAA)+CHR$(&H55):PAINT (42,42),T$,1",CancellationToken.None))
        VAR initial := (BasicIndexedSnapshot)terminal:CaptureDisplaySnapshot()
        Assert.Equal(0,Pixel(initial,42,43))
        Assert.True(session:SubmitLine("PAINT (42,42),T$,1,CHR$(0)",CancellationToken.None))
        VAR painted := (BasicIndexedSnapshot)terminal:CaptureDisplaySnapshot()
        Assert.Equal(1,Pixel(painted,42,43))
        Assert.Equal(0,Pixel(painted,43,43))
        Assert.Equal(0,Pixel(painted,42,44))
        Assert.Equal(1,Pixel(painted,43,44))
        Assert.False(session:SubmitLine("PAINT (42,42),CHR$(0),1,CHR$(0)",CancellationToken.None))
        Assert.False(session:SubmitLine("PAINT (42,42),T$,1,0",CancellationToken.None))
    END METHOD

    [Fact];
    PUBLIC METHOD DrawMacroMovementAndPrefixesShareTheGraphicsPosition() AS VOID
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null}
        VAR session := BasicSession{terminal}
        // ADVGRP DRWABS/DSTPOS: B suppresses plotting and N suppresses movement.
        Assert.True(session:SubmitLine(e"SCREEN 7:KEY OFF:DRAW \"BM40,40 C4 R5 D3 L5 U3\"",CancellationToken.None))
        Assert.True(session:SubmitLine("IF POINT(0)<>40 OR POINT(1)<>40 THEN ERROR 5",CancellationToken.None))
        VAR box := (BasicIndexedSnapshot)terminal:CaptureDisplaySnapshot()
        Assert.Equal(4,Pixel(box,42,40))
        Assert.Equal(4,Pixel(box,45,42))
        Assert.Equal(4,Pixel(box,42,43))
        Assert.Equal(0,Pixel(box,42,41))
        Assert.True(session:SubmitLine(e"DRAW \"NR2 BR10 R\"",CancellationToken.None))
        VAR moved := (BasicIndexedSnapshot)terminal:CaptureDisplaySnapshot()
        Assert.Equal(0,Pixel(moved,48,40))
        Assert.Equal(4,Pixel(moved,50,40))
        Assert.Equal(4,Pixel(moved,51,40))
        Assert.True(session:SubmitLine("IF POINT(0)<>51 OR POINT(1)<>40 THEN ERROR 5",CancellationToken.None))
    END METHOD

    [Fact];
    PUBLIC METHOD DrawScaleRotationAndResetsUsePhysicalPixelAspect() AS VOID
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null}
        VAR session := BasicSession{terminal}
        Assert.True(session:SubmitLine(e"SCREEN 7:KEY OFF:DRAW \"BM100,100 S8 A1 R6\"",CancellationToken.None))
        Assert.True(session:SubmitLine("IF POINT(0)<>100 OR POINT(1)<>90 THEN ERROR 5",CancellationToken.None))
        Assert.True(session:SubmitLine(e"DRAW \"TA45 S4 BM120,100 R12\"",CancellationToken.None))
        Assert.True(session:SubmitLine("IF POINT(0)<>128 OR POINT(1)<>93 THEN ERROR 5",CancellationToken.None))
        Assert.True(session:SubmitLine(e"DRAW \"TA; S2 R3\"",CancellationToken.None))
        Assert.True(session:SubmitLine("IF POINT(0)<>129 OR POINT(1)<>93 THEN ERROR 5",CancellationToken.None))
        Assert.True(session:SubmitLine(e"DRAW \"L3\":CLS:DRAW \"R2\"",CancellationToken.None))
        Assert.True(session:SubmitLine("IF POINT(0)<>162 OR POINT(1)<>100 THEN ERROR 5",CancellationToken.None))
        VAR frame := (BasicIndexedSnapshot)terminal:CaptureDisplaySnapshot()
        Assert.Equal(15,Pixel(frame,162,100))
        Assert.Equal(0,Pixel(frame,129,93))
    END METHOD

    [Fact];
    PUBLIC METHOD DrawMacroVariablesAndNestedStringsUseBasicResolution() AS VOID
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null}
        VAR session := BasicSession{terminal}
        // MACLNG SCNVAR/VARGET/MCLXEQ support terminated variable references.
        Assert.True(session:SubmitLine(e"SCREEN 7:KEY OFF:DIM A%(2):A%(1)=4:PX=60:PY=60:D$=\"R=A%(1);D2\":DRAW \"BM=PX;,=PY; C2 XD$; L4 U2\"",CancellationToken.None))
        VAR frame := (BasicIndexedSnapshot)terminal:CaptureDisplaySnapshot()
        Assert.Equal(2,Pixel(frame,62,60))
        Assert.Equal(2,Pixel(frame,64,61))
        Assert.Equal(2,Pixel(frame,62,62))
        Assert.Equal(0,Pixel(frame,62,61))
        Assert.True(session:SubmitLine("IF POINT(0)<>60 OR POINT(1)<>60 THEN ERROR 5",CancellationToken.None))
        Assert.True(session:SubmitLine(e"DIM M$(1):M$(0)=\"R2\":DRAW \"XM$(0);\"",CancellationToken.None))
        Assert.True(session:SubmitLine("IF POINT(0)<>62 THEN ERROR 5",CancellationToken.None))
    END METHOD

    [Fact];
    PUBLIC METHOD DrawMacroReferenceScanningSkipsSpacesAndAccumulatesSigns() AS VOID
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null}
        USING VAR session := BasicSession{terminal}
        VAR cancellation := CancellationToken.None
        // MACLNG FETCHZ uppercases and skips spaces within SCNVAR.
        // VALSC3 recursively consumes signs before the argument.
        Assert.True(session:SubmitLine(e"SCREEN 7:KEY OFF:AB%=4:DIM A%(2):A%(2)=2:DB$=\"L1\":DRAW \"BM100,100 C3 R=a b %; D - - 3 R--=A % ( 1 + 1 ); X d b $;\"",cancellation))
        VAR frame := (BasicIndexedSnapshot)terminal:CaptureDisplaySnapshot()
        Assert.Equal(3,Pixel(frame,104,101))
        Assert.Equal(3,Pixel(frame,106,103))
        Assert.True(session:SubmitLine("IF POINT(0)<>105 OR POINT(1)<>103 THEN ERROR 5",cancellation))
        Assert.True(session:SubmitLine(e"DRAW \"R=\"+VARPTR$(AB%)",cancellation))
        Assert.True(session:SubmitLine("IF POINT(0)<>109 THEN ERROR 5",cancellation))
    END METHOD

    [Theory];
    [InlineData(1)];
    [InlineData(7)];
    PUBLIC METHOD DrawWordLiteralsUseSignedMovementAndLowColorByte(screenMode AS INT) AS VOID
        VAR profile := IIF(screenMode == 1,BasicVideoProfile.Cga,BasicVideoProfile.Ega)
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null,profile}
        USING VAR session := BasicSession{terminal}
        VAR cancellation := CancellationToken.None
        // MACLNG VALSC2 permits an unsigned word magnitude; ADVGRP DCOLR
        // consumes its low byte, and directions consume signed deltas.
        Assert.True(session:SubmitLine("SCREEN "+screenMode:ToString()+":KEY OFF",cancellation))
        Assert.True(session:SubmitLine(e"DRAW \"BM30,30 C32770 R2 BM40,40 C-65535 R2 BM50,50 C65535 R2\"",cancellation))
        VAR frame := (BasicIndexedSnapshot)terminal:CaptureDisplaySnapshot()
        Assert.Equal(2,Pixel(frame,31,30))
        Assert.Equal(1,Pixel(frame,41,40))
        Assert.Equal(IIF(screenMode == 1,3,15),Pixel(frame,51,50))

        VAR directions := <STRING>{"U","D","L","R","E","F","G","H"}
        VAR expectedX := <INT>{100,100,101,99,99,99,101,101}
        VAR expectedY := <INT>{101,99,100,100,101,99,99,101}
        FOR VAR index := 0 UPTO directions:Length-1
            Assert.True(session:SubmitLine(e"DRAW \"BM100,100 B"+directions[index]+e"65535\"",cancellation))
            Assert.True(session:SubmitLine("IF POINT(0)<>"+expectedX[index]:ToString()+" OR POINT(1)<>"+expectedY[index]:ToString()+" THEN ERROR 5",cancellation))
        NEXT
        Assert.True(session:SubmitLine(e"DRAW \"BM70,70 BR-65535\":IF POINT(0)<>71 THEN ERROR 5",cancellation))
        Assert.True(session:SubmitLine(e"DRAW \"BR--65535\":IF POINT(0)<>70 THEN ERROR 5",cancellation))
        Assert.True(session:SubmitLine(e"DRAW \"BM100,100 BR32768\":IF POINT(0)<>-32668 THEN ERROR 5",cancellation))
        Assert.True(session:SubmitLine(e"DRAW \"BM100,100 BL32768\":IF POINT(0)<>-32668 THEN ERROR 5",cancellation))
        Assert.True(session:SubmitLine(e"DRAW \"BM100,100 BU32768\":IF POINT(1)<>-32668 THEN ERROR 5",cancellation))
        Assert.True(session:SubmitLine(e"V%=-32768:DRAW \"BM100,100 BR-=V%;\":IF POINT(0)<>-32668 THEN ERROR 5",cancellation))
    END METHOD

    [Fact];
    PUBLIC METHOD DrawWordOverflowAndOtherMacroArgumentRangesReportErrors() AS VOID
        USING VAR session := BasicSession{TextWriter.Null}
        VAR cancellation := CancellationToken.None
        Assert.True(session:SubmitLine(e"SCREEN 7:KEY OFF:DRAW \"BM80,80 C2\"",cancellation))
        FOREACH command AS STRING IN <STRING>{"C65536 R2","BR65536","BR-65536","R99999","S65537","A65536","TA65536","M65536,1","P65536,1"}
            Assert.False(session:SubmitLine(e"DRAW \""+command+e"\"",cancellation),command)
            Assert.True(session:SubmitLine("IF ERR<>5 THEN ERROR 5",cancellation))
        NEXT
        Assert.True(session:SubmitLine("IF POINT(0)<>80 OR POINT(1)<>80 THEN ERROR 5",cancellation))
        Assert.False(session:SubmitLine(e"PLAY \"T65536\"",cancellation))
        Assert.True(session:SubmitLine("IF ERR<>5 THEN ERROR 5",cancellation))
    END METHOD

    [Fact];
    PUBLIC METHOD DrawMacroReferenceLimitCountsFetchedCharactersIncludingTerminator() AS VOID
        USING VAR session := BasicSession{TextWriter.Null}
        VAR cancellation := CancellationToken.None
        VAR name := "V"+String{'A',37}+"%"
        Assert.True(session:SubmitLine("SCREEN 7:KEY OFF:"+name+"=2",cancellation))
        // 39 fetched characters plus the semicolon fit in SCNVAR's buffer.
        Assert.True(session:SubmitLine(e"DRAW \"BM100,100 R="+name:Insert(12,"    ")+e";\"",cancellation))
        Assert.True(session:SubmitLine("IF POINT(0)<>102 THEN ERROR 5",cancellation))
        Assert.False(session:SubmitLine(e"DRAW \"R="+name:Insert(1,"A")+e";\"",cancellation))
        Assert.True(session:SubmitLine("IF ERR<>5 THEN ERROR 5",cancellation))
    END METHOD

    [Fact];
    PUBLIC METHOD DrawPaintAndMalformedMacrosHaveDefinedBehavior() AS VOID
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null}
        VAR session := BasicSession{terminal}
        Assert.True(session:SubmitLine(e"SCREEN 7:KEY OFF:DRAW \"BM100,100 C3 R5D5L5U5 BM102,102 P4,3\"",CancellationToken.None))
        VAR frame := (BasicIndexedSnapshot)terminal:CaptureDisplaySnapshot()
        Assert.Equal(3,Pixel(frame,100,102))
        Assert.Equal(4,Pixel(frame,102,102))
        Assert.Equal(4,Pixel(frame,104,104))
        Assert.Equal(0,Pixel(frame,106,102))
        Assert.False(session:SubmitLine(e"DRAW \"S0\"",CancellationToken.None))
        Assert.False(session:SubmitLine(e"DRAW \"TA361\"",CancellationToken.None))
        Assert.False(session:SubmitLine(e"DRAW \"U=A\"",CancellationToken.None))
        Assert.False(session:SubmitLine(e"Q$=\"XQ$;\":DRAW Q$",CancellationToken.None))
        Assert.True(session:SubmitLine("SCREEN 0",CancellationToken.None))
        Assert.False(session:SubmitLine(e"DRAW \"R1\"",CancellationToken.None))
    END METHOD

    [Fact];
    PUBLIC METHOD ClearAndRunResetDrawingStateAndRunDisablesTransforms() AS VOID
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null}
        VAR session := BasicSession{terminal}
        Assert.True(session:SubmitLine(e"SCREEN 7:KEY OFF:VIEW (20,30)-(40,50):WINDOW SCREEN (0,0)-(10,10):DRAW \"S8 A1 C2\":CLEAR:DRAW \"R2\"",CancellationToken.None))
        Assert.True(session:SubmitLine("IF POINT(0)<>12 OR POINT(1)<>10 THEN ERROR 5",CancellationToken.None))
        Assert.Equal(15,Pixel((BasicIndexedSnapshot)terminal:CaptureDisplaySnapshot(),32,40))
        Assert.True(session:SubmitLine("10 IF POINT(0)<>160 OR POINT(1)<>100 THEN ERROR 5",CancellationToken.None))
        Assert.True(session:SubmitLine("20 PSET (0,0),3",CancellationToken.None))
        Assert.True(session:SubmitLine("RUN",CancellationToken.None))
        Assert.Equal(3,Pixel((BasicIndexedSnapshot)terminal:CaptureDisplaySnapshot(),0,0))
    END METHOD

    [Fact];
    PUBLIC METHOD CoordinateExpressionsSeeThePrecedingStatementPoint() AS VOID
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null}
        VAR session := BasicSession{terminal}
        // SCANN stores the first LINE coordinate before scanning the second;
        // GENGRP POINT's pixel query then preserves the accumulator.
        Assert.True(session:SubmitLine("SCREEN 7:KEY OFF:PSET (20,20),6:LINE (40,50)-(POINT(0)+4,POINT(1)+2),POINT(20,20)",CancellationToken.None))
        VAR frame := (BasicIndexedSnapshot)terminal:CaptureDisplaySnapshot()
        Assert.Equal(6,Pixel(frame,40,50))
        Assert.Equal(6,Pixel(frame,44,52))
        Assert.True(session:SubmitLine("IF POINT(0)<>44 OR POINT(1)<>52 THEN ERROR 5",CancellationToken.None))
    END METHOD
END CLASS
