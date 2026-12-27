NAMESPACE XsBasic.Core

PUBLIC ENUM BasicTokenKind
    Keyword
    Identifier
    NumberLiteral
    StringLiteral
    Operator
    Separator
    Comment
    DataText
    Unknown
END ENUM

PUBLIC SEALED CLASS BasicToken
    PUBLIC PROPERTY Kind AS BasicTokenKind AUTO GET
    PUBLIC PROPERTY Text AS STRING AUTO GET
    PUBLIC PROPERTY Position AS INT AUTO GET
    PUBLIC PROPERTY Length AS INT AUTO GET
    PUBLIC PROPERTY LiteralValue AS BasicValue? AUTO GET
    // Offset of a stored 0E line-number token, relative to its line body.
    INTERNAL PROPERTY LineReferenceOffset AS INT AUTO GET
    INTERNAL PROPERTY IsLineReference AS LOGIC AUTO GET SET
    INTERNAL PROPERTY EncodedOffset AS INT AUTO GET SET := -1

    PUBLIC CONSTRUCTOR(kind AS BasicTokenKind, text AS STRING, position AS INT, length AS INT)
        SELF(kind,text,position,length,NULL,-1)
    END CONSTRUCTOR

    INTERNAL CONSTRUCTOR(kind AS BasicTokenKind, text AS STRING, position AS INT, length AS INT, literalValue AS BasicValue?, lineReferenceOffset AS INT)
        SELF:Kind := kind
        SELF:Text := text
        SELF:Position := position
        SELF:Length := length
        SELF:LiteralValue := literalValue
        SELF:LineReferenceOffset := lineReferenceOffset
    END CONSTRUCTOR
END CLASS
