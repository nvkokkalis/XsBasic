USING System
USING System.Globalization
NAMESPACE XsBasic.Core

PUBLIC CLASS BasicValue
    PUBLIC PROPERTY Kind AS CHAR AUTO GET
    PUBLIC PROPERTY Number AS REAL8 AUTO GET
    PUBLIC PROPERTY Text AS STRING AUTO GET
    PUBLIC PROPERTY Floating AS BasicMbf? AUTO GET
    INTERNAL PROPERTY ProgramStringAddress AS INT AUTO GET := -1
    INTERNAL PROPERTY StringDescriptorAddress AS INT AUTO GET := -1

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
        SELF(s,-1)
    END CONSTRUCTOR

    INTERNAL CONSTRUCTOR(s AS STRING, programAddress AS INT, descriptorAddress := -1 AS INT)
        IF s:Length > 255
            THROW BasicRuntimeException{"String too long"}
        ENDIF
        SELF:Kind := '$'
        SELF:Text := s
        SELF:ProgramStringAddress := programAddress
        SELF:StringDescriptorAddress := descriptorAddress
    END CONSTRUCTOR

    PUBLIC METHOD Numeric() AS REAL8
        IF Kind == '$'
            THROW BasicRuntimeException{"Type mismatch"}
        ENDIF
        RETURN Number
    END METHOD

    PUBLIC METHOD AsMbf(precision AS INT) AS BasicMbf
        RETURN AsMbf(precision,NULL)
    END METHOD

    INTERNAL METHOD AsMbf(precision AS INT, context AS BasicNumericContext?) AS BasicMbf
        IF Kind == '$'
            THROW BasicRuntimeException{"Type mismatch"}
        ENDIF
        RETURN IIF(Floating != NULL,Floating:ConvertPrecision(precision,context),BasicMbf.FromDouble(Number,precision))
    END METHOD

    PUBLIC METHOD StringValue() AS STRING
        IF Kind != '$'
            THROW BasicRuntimeException{"Type mismatch"}
        ENDIF
        RETURN Text
    END METHOD

    PUBLIC METHOD NumberText() AS STRING
        Numeric()
        VAR digits := IIF(Floating != NULL,Floating:FormatGeneral(),Number:ToString("G",CultureInfo.InvariantCulture))
        RETURN IIF(Number >= 0," ","")+digits
    END METHOD

    PUBLIC METHOD Format() AS STRING
        RETURN IIF(Kind == '$',Text,NumberText()+" ")
    END METHOD
END CLASS
