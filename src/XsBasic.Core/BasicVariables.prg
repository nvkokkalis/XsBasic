USING System
USING System.Collections.Generic
USING System.Globalization
USING System.Text.RegularExpressions
NAMESPACE XsBasic.Core

PUBLIC CLASS BasicVariables
    PRIVATE INITONLY values := Dictionary<STRING,BasicValue>{StringComparer.OrdinalIgnoreCase} AS Dictionary<STRING,BasicValue>
    INTERNAL METHOD Key(name AS STRING) AS STRING
        IF name:Length == 0
            THROW InvalidOperationException{"Syntax error"}
        ENDIF
        VAR suffix := IIF("$%!#":Contains(name[name:Length-1]),name[name:Length-1],'!')
        VAR bare := name:TrimEnd('$','%','!','#')
        RETURN bare:Substring(0,Math.Min(40,bare:Length))+suffix:ToString()
    END METHOD
    PUBLIC METHOD GetValue(name AS STRING) AS BasicValue
        VAR k := Key(name)
        IF values:TryGetValue(k, OUT VAR v)
            RETURN v
        ENDIF
        IF k:EndsWith("$")
            RETURN BasicValue{""}
        ENDIF
        RETURN BasicValue{0, k[k:Length-1]}
    END METHOD
    PUBLIC METHOD SetValue(name AS STRING, v AS BasicValue) AS VOID
        VAR k := Key(name)
        VAR kind := k[k:Length-1]
        IF kind == '$'
            IF v:Kind != '$'
                THROW InvalidOperationException{"Type mismatch"}
            ENDIF
            values[k] := v
            RETURN
        ENDIF
        values[k] := BasicArithmetic.NumberValue(v:Numeric(),kind)
    END METHOD
    PUBLIC METHOD Clear() AS VOID
        values:Clear()
    END METHOD
END CLASS
