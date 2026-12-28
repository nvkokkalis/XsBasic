NAMESPACE XsBasic.Core

PUBLIC SEALED CLASS BasicAddress
    PUBLIC PROPERTY LineNumber AS INT AUTO GET
    PUBLIC PROPERTY TokenIndex AS INT AUTO GET
    PUBLIC PROPERTY NextItemsToSkip AS INT AUTO GET
    INTERNAL PROPERTY EntersLine AS LOGIC AUTO GET
    INTERNAL PROPERTY ChecksTerminator AS LOGIC AUTO GET

    PUBLIC CONSTRUCTOR(lineNumber AS INT, tokenIndex AS INT)
        SELF(lineNumber,tokenIndex,0,FALSE)
    END CONSTRUCTOR

    PUBLIC CONSTRUCTOR(lineNumber AS INT, tokenIndex AS INT, nextItemsToSkip AS INT)
        SELF(lineNumber,tokenIndex,nextItemsToSkip,FALSE)
    END CONSTRUCTOR

    INTERNAL CONSTRUCTOR(lineNumber AS INT, tokenIndex AS INT, nextItemsToSkip AS INT, entersLine AS LOGIC, checksTerminator := FALSE AS LOGIC)
        SELF:LineNumber := lineNumber
        SELF:TokenIndex := tokenIndex
        SELF:NextItemsToSkip := nextItemsToSkip
        SELF:EntersLine := entersLine
        SELF:ChecksTerminator := checksTerminator
    END CONSTRUCTOR

    INTERNAL METHOD SamePosition(other AS BasicAddress) AS LOGIC
        RETURN LineNumber == other:LineNumber .AND. TokenIndex == other:TokenIndex .AND. NextItemsToSkip == other:NextItemsToSkip
    END METHOD
END CLASS
