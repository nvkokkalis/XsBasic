USING System
USING System.IO
NAMESPACE XsBasic.Core

// GIO86 BSAVE/BLOAD: FD marker, three unsigned words and raw data, followed
// by the DOS EOF marker. The offset and segment are both stored in the file.
INTERNAL SEALED CLASS BasicMemoryImage
    PUBLIC PROPERTY Segment AS INT AUTO GET
    PUBLIC PROPERTY Offset AS INT AUTO GET
    PUBLIC PROPERTY Payload AS BYTE[] AUTO GET

    PRIVATE CONSTRUCTOR(segmentValue AS INT, offset AS INT, payload AS BYTE[])
        SELF:Segment := segmentValue
        SELF:Offset := offset
        SELF:Payload := payload
    END CONSTRUCTOR

    PUBLIC STATIC METHOD Load(filename AS STRING) AS BasicMemoryImage
        RETURN Load(File.ReadAllBytes(filename))
    END METHOD

    INTERNAL STATIC METHOD Load(bytes AS BYTE[]) AS BasicMemoryImage
        IF bytes:Length < 7 .OR. bytes[0] != 0xFD
            THROW BasicRuntimeException{54}
        ENDIF
        VAR count := BasicValueBytes.ReadWord(bytes,5)
        VAR endOfData := 7+count
        IF endOfData > bytes:Length
            THROW BasicRuntimeException{54}
        ENDIF
        FOR VAR index := endOfData UPTO bytes:Length-1
            IF bytes[index] != 0x1A
                THROW BasicRuntimeException{54}
            ENDIF
        NEXT
        VAR payload := BYTE[]{count}
        Array.Copy(bytes,7,payload,0,count)
        RETURN BasicMemoryImage{BasicValueBytes.ReadWord(bytes,1),BasicValueBytes.ReadWord(bytes,3),payload}
    END METHOD

    PUBLIC STATIC METHOD Save(filename AS STRING, segmentValue AS INT, offset AS INT, payload AS BYTE[]) AS VOID
        BasicDiskFile.WriteBytes(filename,Encode(segmentValue,offset,payload))
    END METHOD

    INTERNAL STATIC METHOD Encode(segmentValue AS INT, offset AS INT, payload AS BYTE[]) AS BYTE[]
        VAR bytes := BYTE[]{8+payload:Length}
        bytes[0] := 0xFD
        BasicValueBytes.WriteWord(bytes,1,segmentValue)
        BasicValueBytes.WriteWord(bytes,3,offset)
        BasicValueBytes.WriteWord(bytes,5,payload:Length)
        Array.Copy(payload,0,bytes,7,payload:Length)
        bytes[bytes:Length-1] := 0x1A
        RETURN bytes
    END METHOD
END CLASS
