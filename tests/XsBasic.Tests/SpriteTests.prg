USING System
USING System.IO
USING System.Threading
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

PUBLIC CLASS SpriteTests
    [Fact];
    PUBLIC METHOD CgaSpriteHeaderAndBytePaddedRows() AS VOID
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null,BasicVideoProfile.Cga}
        VAR session := BasicSession{terminal}
        VAR cancel := CancellationToken.None
        // ADVGRP GPUTG multiplies the width by two for SCREEN 1, then
        // rounds each row to a whole byte. GET retains the array's tail.
        Assert.True(session:SubmitLine("SCREEN 1:KEY OFF:DIM A%(6):A%(4)=12345:PSET(0,0),1:PSET(1,0),2:PSET(2,0),3:PSET(4,0),2:PSET(4,1),3",cancel))
        Assert.True(session:SubmitLine("GET(4,1)-(0,0),A%:IF A%(0)<>10 OR A%(1)<>2 OR A%(2)<>&H806C OR A%(3)<>&HC000 OR A%(4)<>12345 THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("IF POINT(0)<>4 OR POINT(1)<>1 THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("PUT (10,10),A%,PSET:IF POINT(10,10)<>1 OR POINT(14,11)<>3 THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("PUT (10,10),A%:IF POINT(10,10)<>0 OR POINT(14,11)<>0 THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("PUT (10,10),A%,PRESET:IF POINT(10,10)<>2 OR POINT(13,10)<>3 THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("PUT(10,10),A%,AND:IF POINT(10,10)<>0 OR POINT(13,10)<>0 THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("PUT(10,10),A%,OR:IF POINT(10,10)<>1 OR POINT(14,11)<>3 THEN ERROR 5",cancel))
    END METHOD

    [Fact];
    PUBLIC METHOD EgaSpriteUsesSequentialPlaneBytesAndArrayOrder() AS VOID
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null}
        VAR session := BasicSession{terminal}
        VAR cancel := CancellationToken.None
        // Microsoft KB 51412 describes per-row blue, green, red and intensity
        // planes, while the GET guide specifies byte-aligned zero padding.
        Assert.True(session:SubmitLine("SCREEN 7:KEY OFF:OPTION BASE 1:DIM A%(2,5):PSET(0,0),5:PSET(8,0),10:PSET(2,1),15",cancel))
        Assert.True(session:SubmitLine("GET(0,0)-STEP(8,1),A%:IF A%(1,1)<>9 OR A%(2,1)<>2 OR A%(1,2)<>&H80 OR A%(2,2)<>&H8000 THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("IF A%(1,3)<>&H80 OR A%(2,3)<>&H8000 OR A%(1,4)<>&H20 OR A%(2,5)<>&H20 THEN ERROR 5",cancel))
        Assert.True(session:SubmitLine("SCREEN 7,,1,0:PUT(20,30),A%,PSET:IF POINT(20,30)<>5 OR POINT(28,30)<>10 OR POINT(22,31)<>15 THEN ERROR 5",cancel))
        VAR hiddenFrame := (BasicIndexedSnapshot)terminal:CaptureDisplaySnapshot()
        Assert.Equal((BYTE)0,hiddenFrame:Pixels[30*320+20])
        Assert.True(session:SubmitLine("SCREEN 7,,1,1",cancel))
        Assert.Equal((BYTE)5,((BasicIndexedSnapshot)terminal:CaptureDisplaySnapshot()):Pixels[30*320+20])
    END METHOD

    [Fact];
    PUBLIC METHOD SpriteValidationAndViewportCoordinates() AS VOID
        VAR session := BasicSession{TextWriter.Null}
        VAR cancel := CancellationToken.None
        Assert.True(session:SubmitLine("SCREEN 2:KEY OFF:DIM A!(2),B%(0),S$(8):VIEW(10,10)-(20,20):LINE (0,0)-(1,1),1,BF",cancel))
        Assert.True(session:SubmitLine("GET(0,0)-(1,1),A!:PUT(4,4),A!,PSET:IF POINT(5,5)<>1 THEN ERROR 5",cancel))
        Assert.False(session:SubmitLine("GET(0,0)-(1,1),B%",cancel))
        Assert.False(session:SubmitLine("GET(0,0)-(1,1),S$",cancel))
        Assert.False(session:SubmitLine("GET(0,0)-(1,1),M%",cancel))
        Assert.False(session:SubmitLine("GET(-1,0)-(1,1),A!",cancel))
        Assert.False(session:SubmitLine("PUT(10,10),A!",cancel))
        Assert.False(session:SubmitLine("PUT(0,0),B%",cancel))
    END METHOD

    [Fact];
    PUBLIC METHOD SpriteBoundsAreValidatedBeforeScanningLaterArguments() AS VOID
        // ADVGRP GPUTG checks CHKRNG immediately after each coordinate.
        USING VAR session := BasicSession{TextWriter.Null}
        VAR cancel := CancellationToken.None
        Assert.True(session:SubmitLine("SCREEN 1:KEY OFF:DIM A%(5):VIEW(10,10)-(20,20):Z=RND(-1)",cancel))
        Assert.False(session:SubmitLine("GET(-1,0)-(RND(1),0),A%",cancel))
        Assert.True(session:SubmitLine("IF ERR<>5 OR RND(0)<>Z OR POINT(0)<>-1 OR POINT(1)<>0 THEN ERROR 5",cancel))
        Assert.False(session:SubmitLine(e"GET(-1,0)-(1+\"X\",0),A%",cancel))
        Assert.True(session:SubmitLine("IF ERR<>5 THEN ERROR 5",cancel))
        Assert.False(session:SubmitLine("GET(0,0)-(-2,1) A%",cancel))
        Assert.True(session:SubmitLine("IF ERR<>5 OR POINT(0)<>-2 OR POINT(1)<>1 THEN ERROR 5",cancel))
        Assert.False(session:SubmitLine("PUT(-1,2),A%,BAD",cancel))
        Assert.True(session:SubmitLine("IF ERR<>5 OR POINT(0)<>-1 OR POINT(1)<>2 THEN ERROR 5",cancel))
    END METHOD

    [Theory];
    [InlineData(1,2,192)];
    [InlineData(7,1,-32640)];
    PUBLIC METHOD CompletedSpriteTransfersPrecedeFinalSyntaxValidation(screenMode AS INT, widthBits AS INT, firstWord AS INT) AS VOID
        VAR profile := IIF(screenMode == 1,BasicVideoProfile.Cga,BasicVideoProfile.Ega)
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null,profile}
        USING VAR session := BasicSession{terminal}
        VAR cancel := CancellationToken.None
        // Trap errors inside BASIC so printed diagnostics cannot alter the
        // graphics pixels being measured.
        FOREACH source AS STRING IN <STRING>{"10 ON ERROR GOTO 900",;
            "20 SCREEN "+screenMode:ToString()+":KEY OFF:DIM A%(5):A%(4)=12345:PSET(10,10),3",;
            "30 GET(10,10)-(10,10),A% PRINT",;
            "40 IF A%(0)<>"+widthBits:ToString()+" OR A%(1)<>1 OR A%(2)<>"+firstWord:ToString()+" OR A%(4)<>12345 THEN ERROR 5",;
            "50 PUT(20,20),A%,PSET PRINT","60 PUT(21,20),A% PRINT","70 PUT(22,20),A%,BAD",;
            "80 IF POINT(20,20)<>3 OR POINT(21,20)<>0 OR POINT(22,20)<>0 THEN ERROR 5",;
            "90 IF N%<>4 THEN ERROR 5","100 END",;
            "900 IF ERR=2 AND (ERL=30 OR ERL=50 OR ERL=60 OR ERL=70) THEN N%=N%+1:RESUME NEXT",;
            "910 ERROR 5"}
            Assert.True(session:SubmitLine(source,cancel),source)
        NEXT
        Assert.True(session:SubmitLine("RUN",cancel))
        VAR frame := (BasicIndexedSnapshot)terminal:CaptureDisplaySnapshot()
        Assert.Equal((BYTE)3,frame:Pixels[20*320+20])
        Assert.Equal((BYTE)0,frame:Pixels[20*320+21])
    END METHOD

    [Fact];
    PUBLIC METHOD CrossModePutConsumesTheOriginalHeaderBitCount() AS VOID
        VAR session := BasicSession{TextWriter.Null}
        VAR cancel := CancellationToken.None
        // A SCREEN 2 image nine pixels wide stores two bytes per row.
        // In SCREEN 1 those bits are interpreted as four complete pixels,
        // but the second row still starts after the original two bytes.
        Assert.True(session:SubmitLine("SCREEN 2:KEY OFF:DIM A%(3):PSET(8,0),1:LINE (0,1)-(7,1),1:GET(0,0)-(8,1),A%",cancel))
        Assert.True(session:SubmitLine("SCREEN 1:PUT(0,0),A%,PSET:IF POINT(0,0)<>0 OR POINT(0,1)<>3 OR POINT(3,1)<>3 THEN ERROR 5",cancel))
    END METHOD

    [Fact];
    PUBLIC METHOD PaletteUsingFollowsContiguousIntegerElements() AS VOID
        VAR terminal := BasicTextTerminal{TextReader.Null,TextWriter.Null}
        VAR session := BasicSession{terminal}
        VAR cancel := CancellationToken.None
        Assert.True(session:SubmitLine("SCREEN 7:KEY OFF:DIM P%(1,8):PALETTE 0,4:P%(1,0)=-1:P%(0,1)=2:P%(1,1)=15:PALETTE USING P%(1,0)",cancel))
        VAR frame := terminal:CaptureDisplaySnapshot()
        Assert.Equal(BasicVideoPalette.Ega[4],frame:Palette[0])
        Assert.Equal(BasicVideoPalette.Ega[2],frame:Palette[1])
        Assert.Equal(BasicVideoPalette.Ega[15],frame:Palette[2])
        Assert.False(session:SubmitLine("PALETTE USING P%(0,8)",cancel))
        Assert.False(session:SubmitLine("P%(1,0)=8:P%(0,1)=16:PALETTE USING P%(1,0)",cancel))
        Assert.Equal(frame:Palette[0],terminal:CaptureDisplaySnapshot():Palette[0])
        Assert.False(session:SubmitLine("PALETTE USING U%(0)",cancel))
        Assert.False(session:SubmitLine("DIM C!(20):PALETTE USING C!(0)",cancel))
    END METHOD
END CLASS
