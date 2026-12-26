USING System
USING System.Globalization
NAMESPACE XsBasic.Core

PUBLIC CLASS BasicValue
    PUBLIC PROPERTY Kind AS CHAR AUTO GET
    PUBLIC PROPERTY Number AS REAL8 AUTO GET
    PUBLIC PROPERTY Text AS STRING AUTO GET
    PUBLIC PROPERTY Floating AS BasicMbf? AUTO GET

    PUBLIC CONSTRUCTOR(n AS REAL8, kind AS CHAR)
        SELF:Kind := kind
        SELF:Text := ""
        IF kind == '!' .OR. kind == '#'
            VAR mbf := BasicMbf.FromDouble(n,IIF(kind == '!',24,56))
            SELF:Floating := mbf
            SELF:Number := mbf:AsDouble()
        ELSE
            SELF:Number := n
        ENDIF
    END CONSTRUCTOR

    PUBLIC CONSTRUCTOR(mbf AS BasicMbf)
        SELF:Floating := mbf
        SELF:Kind := IIF(mbf:Precision == 24,'!','#')
        SELF:Number := mbf:AsDouble()
        SELF:Text := ""
    END CONSTRUCTOR

    PUBLIC CONSTRUCTOR(s AS STRING)
        SELF:Kind := '$'
        SELF:Text := s
    END CONSTRUCTOR

    PUBLIC METHOD Numeric() AS REAL8
        IF Kind == '$'
            THROW InvalidOperationException{"Type mismatch"}
        ENDIF
        RETURN Number
    END METHOD

    PUBLIC METHOD AsMbf(precision AS INT) AS BasicMbf
        IF Kind == '$'
            THROW InvalidOperationException{"Type mismatch"}
        ENDIF
        RETURN IIF(Floating != NULL,Floating:ConvertPrecision(precision),BasicMbf.FromDouble(Number,precision))
    END METHOD

    PUBLIC METHOD Format() AS STRING
        IF Kind == '$'
            RETURN Text
        ENDIF
        VAR formatText := IIF(Kind == '!',"G7",IIF(Kind == '#',"G16","G"))
        RETURN IIF(Number >= 0," ","")+Number:ToString(formatText,CultureInfo.InvariantCulture)+" "
    END METHOD
END CLASS
