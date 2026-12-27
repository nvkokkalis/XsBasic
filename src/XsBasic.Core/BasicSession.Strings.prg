USING System
NAMESPACE XsBasic.Core

PUBLIC PARTIAL CLASS BasicSession
    PRIVATE METHOD AssignJustifiedString(parser AS BasicParser, rightJustified AS LOGIC) AS VOID
        VAR target := parser:ReadReference()
        _variables:MutableString(target,FALSE)
        parser:Require("=")
        VAR source := parser:Expression(1):StringValue()
        RequireEnd(parser)
        VAR length := _variables:MutableString(target,FALSE):Length
        VAR contents := source:Substring(0,Math.Min(source:Length,length))
        contents := IIF(rightJustified,contents:PadLeft(length),contents:PadRight(length))
        _variables:ReplaceString(target,contents)
    END METHOD

    PRIVATE METHOD AssignSubstring(parser AS BasicParser, keywordToken AS INT) AS VOID
        // The later MID$ statement reference requires an adjacent opening
        // parenthesis, even though ordinary expression syntax skips spaces.
        VAR token := parser:Tokens[keywordToken]
        IF parser:Position >= parser:Tokens:Count .OR. parser:Tokens[parser:Position]:Position != token:Position+token:Length
            THROW BasicRuntimeException{2}
        ENDIF
        parser:Require("(")
        VAR target := parser:ReadReference()
        // BISTRS LHSMID detaches a program literal before reading arguments.
        _variables:MutableString(target,TRUE)
        parser:Require(",")
        VAR first := (INT)ReadByteArgument(parser)
        IF first == 0
            THROW BasicRuntimeException{5}
        ENDIF
        VAR requested := 255
        IF parser:Match(",")
            requested := ReadByteArgument(parser)
        ENDIF
        parser:Require(")")
        parser:Require("=")
        VAR source := parser:Expression(1):StringValue()
        RequireEnd(parser)
        IF requested == 0
            RETURN
        ENDIF
        VAR contents := _variables:MutableString(target,FALSE)
        IF first > contents:Length
            THROW BasicRuntimeException{5}
        ENDIF
        VAR offset := first-1
        VAR count := Math.Min(requested,Math.Min(contents:Length-offset,source:Length))
        VAR result := contents:Substring(0,offset)+source:Substring(0,count)+contents:Substring(offset+count)
        _variables:ReplaceString(target,result)
    END METHOD
END CLASS
