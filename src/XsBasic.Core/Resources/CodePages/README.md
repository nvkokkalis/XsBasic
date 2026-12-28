# Supplemental DOS code-page mappings

XsBasic uses the single-byte encodings from .NET whose lower 128 bytes match ASCII. The four supplemental `.ucp` tables record high-byte mappings for code pages unavailable from the .NET provider. ASCII bytes are implicit in these files.

| Table | Reference source | Source SHA-256 |
|---|---|---|
| 851.ucp | [ICU Data ibm-851_P100-1995.ucm](https://github.com/unicode-org/icu-data/blob/main/charset/data/ucm/ibm-851_P100-1995.ucm) | `574110afe2bd3d47a47230a001815d111247408d6edf0c9e96086b28e5e05b00` |
| 853.ucp | [GNU libiconv cp853.h](https://github.com/arthenica/libiconv/blob/master/lib/cp853.h) | `6017bef6895c98e32811e2dbff549d101871d6a35e7b2f213034a8ca8d1abfcd` |
| 856.ucp | [Unicode CP856.TXT](https://www.unicode.org/Public/MAPPINGS/VENDORS/MISC/CP856.TXT) | `e7e019a3d8eb00174aca1a0e4c3c062932c3f3d896fb7f758985ad75b689ff11` |
| 868.ucp | [ICU Data ibm-868_P100-1995.ucm](https://github.com/unicode-org/icu-data/blob/main/charset/data/ucm/ibm-868_P100-1995.ucm) | `c5a8410b31c85e055e730bcf5712216cb616076328c4b7ac3f9b670d04091599` |

The ICU tables use the high-byte round-trip entries marked `|0`. The libiconv table uses the Unicode values in `cp853_2uni`, omitting its undefined positions. The Unicode CP856 table includes the supplied high-byte mappings and preserves the original permission notice. Copyright and license information for the reference data accompanies the tables.

The BASIC codec retains ASCII control codes in the lower half, including DOS EOF and the extended-key prefix. Undefined high-byte positions and duplicate mappings receive reversible private-use characters internally. Their display glyphs remain independent of this representation.
