USING System
USING System.Collections.Generic
USING System.Globalization
USING System.Text.RegularExpressions
NAMESPACE XsBasic.Core

PUBLIC CLASS BasicValue
    PUBLIC PROPERTY Kind AS CHAR AUTO GET
    PUBLIC PROPERTY Number AS REAL8 AUTO GET
    PUBLIC PROPERTY Text AS STRING AUTO GET
    PUBLIC CONSTRUCTOR(n AS REAL8, kind AS CHAR)
        SELF:Kind := kind
        SELF:Number := n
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
    PUBLIC METHOD Format() AS STRING
        IF Kind == '$'
            RETURN Text
        ENDIF
        RETURN IIF(Number >= 0, " ", "") + Number:ToString("G", CultureInfo.InvariantCulture) + " "
    END METHOD
END CLASS
