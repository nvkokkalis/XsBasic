USING System
USING System.Collections.Generic
NAMESPACE XsBasic.Core

// Standard 3.23 byte tokens, from IBMRES and the later technical reference.
// The FD, FE and FF prefixes select separate token tables.
PUBLIC STATIC CLASS BasicKeywords
    PRIVATE STATIC INITONLY _names := CreateNames() AS Dictionary<INT,STRING>
    PRIVATE STATIC INITONLY _codes := CreateCodes() AS Dictionary<STRING,INT>

    PRIVATE STATIC METHOD CreateNames() AS Dictionary<INT,STRING>
        VAR names := Dictionary<INT,STRING>{}
        AddRange(names,0x81,"END FOR NEXT DATA INPUT DIM READ LET GOTO RUN IF RESTORE GOSUB RETURN REM STOP PRINT CLEAR LIST NEW ON WAIT DEF POKE CONT")
        AddRange(names,0x9C,"OUT LPRINT LLIST")
        AddRange(names,0xA0,"WIDTH ELSE TRON TROFF SWAP ERASE EDIT ERROR RESUME DELETE AUTO RENUM DEFSTR DEFINT DEFSNG DEFDBL LINE WHILE WEND CALL")
        AddRange(names,0xB7,"WRITE OPTION RANDOMIZE OPEN CLOSE LOAD MERGE SAVE COLOR CLS MOTOR BSAVE BLOAD SOUND BEEP PSET PRESET SCREEN KEY LOCATE")
        AddRange(names,0xCC,"TO THEN TAB( STEP USR FN SPC( NOT ERL ERR STRING$ USING INSTR ' VARPTR CSRLIN POINT OFF INKEY$")
        AddRange(names,0xE6,"> = < + - * / ^ AND OR XOR EQV IMP MOD \")
        AddRange(names,0xFD81,"CVI CVS CVD MKI$ MKS$ MKD$")
        AddRange(names,0xFD8B,"EXTERR")
        AddRange(names,0xFE81,"FILES FIELD SYSTEM NAME LSET RSET KILL PUT GET RESET COMMON CHAIN DATE$ TIME$ PAINT COM CIRCLE DRAW PLAY TIMER ERDEV IOCTL CHDIR MKDIR RMDIR SHELL ENVIRON VIEW WINDOW PMAP PALETTE LCOPY CALLS")
        AddRange(names,0xFEA5,"PCOPY")
        AddRange(names,0xFEA7,"LOCK UNLOCK")
        AddRange(names,0xFF81,"LEFT$ RIGHT$ MID$ SGN INT ABS SQR RND SIN LOG EXP COS TAN ATN FRE INP POS LEN STR$ VAL ASC CHR$ PEEK SPACE$ OCT$ HEX$ LPOS CINT CSNG CDBL FIX PEN STICK STRIG EOF LOC LOF")
        RETURN names
    END METHOD

    PRIVATE STATIC METHOD AddRange(names AS Dictionary<INT,STRING>, first AS INT, words AS STRING) AS VOID
        FOREACH keywordText AS STRING IN words:Split(' ')
            names:Add(first,keywordText)
            first++
        NEXT
    END METHOD

    PRIVATE STATIC METHOD CreateCodes() AS Dictionary<STRING,INT>
        VAR codes := Dictionary<STRING,INT>{StringComparer.OrdinalIgnoreCase}
        FOREACH pair AS KeyValuePair<INT,STRING> IN _names
            codes:Add(pair:Value,pair:Key)
        NEXT
        codes:Add("TAB",0xCE)
        codes:Add("SPC",0xD2)
        RETURN codes
    END METHOD

    PUBLIC STATIC METHOD Contains(keywordText AS STRING) AS LOGIC
        RETURN _codes:ContainsKey(keywordText)
    END METHOD

    INTERNAL STATIC METHOD TryGetCode(keywordText AS STRING, code OUT INT) AS LOGIC
        RETURN _codes:TryGetValue(keywordText,OUT code)
    END METHOD

    INTERNAL STATIC METHOD TryGetName(code AS INT, keywordText OUT STRING?) AS LOGIC
        RETURN _names:TryGetValue(code,OUT keywordText)
    END METHOD

    INTERNAL STATIC METHOD HasLineReference(keywordText AS STRING) AS LOGIC
        // GWMAIN LINRES also includes the arguments of AUTO and RENUM.
        RETURN keywordText == "RESTORE" .OR. keywordText == "AUTO" .OR. keywordText == "RENUM" .OR. keywordText == "DELETE" .OR. keywordText == "EDIT" .OR. keywordText == "RESUME" .OR. keywordText == "ERL" .OR. keywordText == "ELSE" .OR. keywordText == "RUN" .OR. keywordText == "LIST" .OR. keywordText == "LLIST" .OR. keywordText == "GOTO" .OR. keywordText == "RETURN" .OR. keywordText == "THEN" .OR. keywordText == "GOSUB"
    END METHOD
END CLASS
