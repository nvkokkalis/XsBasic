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
        USING VAR source := File.OpenRead(filename)
        RETURN Load({ => source:ReadByte() })
    END METHOD

    INTERNAL STATIC METHOD Load(bytes AS BYTE[]) AS BasicMemoryImage
        USING VAR source := MemoryStream{bytes,FALSE}
        RETURN Load({ => source:ReadByte() })
    END METHOD

    INTERNAL STATIC METHOD Load(readByte AS Func<INT>) AS BasicMemoryImage
        // GIO86 BLOAD/INPBLK read exactly the three header words and
        // declared block. A complete image needs no following EOF read.
        VAR header := BYTE[]{7}
        header[0] := ReadRequiredByte(readByte)
        IF header[0] != 0xFD
            THROW BasicRuntimeException{54}
        ENDIF
        FOR VAR index := 1 UPTO header:Length-1
            header[index] := ReadRequiredByte(readByte)
        NEXT
        VAR payload := BYTE[]{BasicValueBytes.ReadWord(header,5)}
        FOR VAR index := 0 UPTO payload:Length-1
            payload[index] := ReadRequiredByte(readByte)
        NEXT
        RETURN BasicMemoryImage{BasicValueBytes.ReadWord(header,1),BasicValueBytes.ReadWord(header,3),payload}
    END METHOD

    PRIVATE STATIC METHOD ReadRequiredByte(readByte AS Func<INT>) AS BYTE
        VAR character := readByte:Invoke()
        IF character < 0
            THROW BasicRuntimeException{54}
        ENDIF
        RETURN (BYTE)character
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
