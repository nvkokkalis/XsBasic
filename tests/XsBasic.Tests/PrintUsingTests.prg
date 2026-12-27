USING System
USING System.IO
USING System.Threading
USING Xunit
USING XsBasic.Core
NAMESPACE XsBasic.Tests

PUBLIC CLASS PrintUsingTests
    [Fact];
    PUBLIC METHOD StringFieldsEscapesAndRepeatedFormat() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        Assert.True(session:SubmitLine(e"PRINT USING \"_# !:\\  \\ &\";\"ABC\",\"xy\",\"all\"",CancellationToken.None))
        Assert.True(session:SubmitLine(e"PRINT USING \"[##.##]\";1.25,2.5;:PRINT",CancellationToken.None))
        Assert.Equal("# A:xy   all"+Environment.NewLine+"[ 1.25][ 2.50]"+Environment.NewLine,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD NumericFieldsUseSignsGroupingCurrencyAndOverflowMarkers() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        Assert.True(session:SubmitLine(e"PRINT USING \"#,###.##\";1234.5:PRINT USING \"**$###.##\";12.5",CancellationToken.None))
        Assert.True(session:SubmitLine(e"PRINT USING \"##.##-\";1.25,-1.25:PRINT USING \"+.##\";.5",CancellationToken.None))
        Assert.True(session:SubmitLine(e"PRINT USING \"#\";12:PRINT USING \".##\";.5:PRINT USING \"$$##\";-12345",CancellationToken.None))
        VAR nl := Environment.NewLine
        Assert.Equal("1,234.50"+nl+"***$12.50"+nl+" 1.25  1.25-"+nl+"+.50"+nl+"%12"+nl+".50"+nl+"%$12345"+nl,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD ScientificAndFixedPrecisionUseMbfMantissaAndDigitBudget() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        Assert.True(session:SubmitLine(e"PRINT USING \"##.###^^^^\";1234.5:PRINT USING \"##.##^^^^\";12.345#",CancellationToken.None))
        Assert.True(session:SubmitLine(e"PRINT USING \"#.##\";1.125:PRINT USING \"#.##########\";1.23456789!",CancellationToken.None))
        Assert.True(session:SubmitLine(e"PRINT USING \"################.##\";1234567890123456#",CancellationToken.None))
        VAR nl := Environment.NewLine
        Assert.Equal(" 1.235E+03"+nl+" 1.23D+01"+nl+"1.13"+nl+"1.2345680000"+nl+"1234567890123456.00"+nl,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD FormatStopsAtUnusedFieldAndPreservesEarlierOutputWhenErrorOccurs() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        Assert.True(session:SubmitLine(e"PRINT USING \"A#X#Y\";1",CancellationToken.None))
        Assert.False(session:SubmitLine(e"PRINT USING \"! = ##\";\"Hello\",\"bad\"",CancellationToken.None))
        Assert.False(session:SubmitLine(e"PRINT USING \"literal\";1",CancellationToken.None))
        Assert.False(session:SubmitLine(e"PRINT USING \"#########################\";1",CancellationToken.None))
        VAR nl := Environment.NewLine
        Assert.Equal("A1X"+nl+"H = "+nl+"Type mismatch"+nl+"literal"+nl+"Illegal function call"+nl+"Illegal function call"+nl,output:ToString())
    END METHOD

    [Fact];
    PUBLIC METHOD UsingRoundsThroughHistoricalMbfScalingStages() AS VOID
        USING VAR output := StringWriter{}
        VAR session := BasicSession{output}
        VAR cancel := CancellationToken.None
        // MATH2 PUF80/PUF100 and MATH1 DIV10 repeatedly multiply by the
        // MBF .1 constant before adding .5. The single .015 lies below
        // the decimal halfway value, but these stages round it to .02.
        Assert.True(session:SubmitLine(e"PRINT USING \"#.##\";.015:PRINT USING \"#.##\";.055:PRINT USING \"#.##\";-.015",cancel))
        Assert.True(session:SubmitLine(e"PRINT USING \"####################.##\";1D20",cancel))
        VAR nl := Environment.NewLine
        Assert.Equal("0.02"+nl+"0.06"+nl+"-.02"+nl+"% 1D+20"+nl,output:ToString())
    END METHOD
END CLASS
