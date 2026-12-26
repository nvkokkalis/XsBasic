# IBM PC bitmap fonts

The 256 CP437 glyph masks in each bundled font are from PC Face by Susam Pal, derived from VileR's Oldschool PC Font Pack v2.2 (IBM EGA 8×14, IBM CGA 8×8 and IBM MDA 9×14).

The font data is distributed under [Creative Commons Attribution-ShareAlike 4.0 International](https://creativecommons.org/licenses/by-sa/4.0/). The license text accompanies the resource.

- [PC Face source and attribution](https://github.com/susam/pcface/tree/8629ba46b73f58ac88cacbe8e77c6e9975dd221c#license)
- [Original EGA array](https://github.com/susam/pcface/blob/8629ba46b73f58ac88cacbe8e77c6e9975dd221c/out/oldschool-ega-8x14/fontlist.js)
- [Original CGA array](https://github.com/susam/pcface/blob/8629ba46b73f58ac88cacbe8e77c6e9975dd221c/out/oldschool-cga-8x8/fontlist.js)
- [Original MDA array](https://github.com/susam/pcface/blob/8629ba46b73f58ac88cacbe8e77c6e9975dd221c/out/oldschool-mda-9x14/fontlist.js)
- [Original font collection](https://int10h.org/oldschool-pc-fonts/)

The conversion stores consecutive row masks in CP437 code order, with the most significant glyph bit at the left. EGA and CGA use one byte per row. MDA uses an unsigned little-endian 16-bit mask for each nine-dot row. The embedded masks are unchanged. The EGA monochrome text renderer expands the eight-dot EGA glyphs to nine dots, repeating the rightmost dot for codes C0–DF.

| File | SHA-256 |
|---|---|
| Source fontlist.js | `87ade723a9ed52acd0cd6daf1d845e7579577fc3a44fbfacdaf20129388c73da` |
| ega8x14.bin | `657ca6588b6bf729f0ed71a3d3c781a465bd30cdfb11eb5fc7e27594c0717ea1` |
| CGA source fontlist.js | `d5ef147067445b2596a50c97e976365a2b85a5333c7827c8f9fa58f35d6f14f9` |
| cga8x8.bin | `e1935cd2bfdf0188775e0bcfd9fdc263dcfb17c81fd465ce1c671269f3d6a2a3` |
| MDA source fontlist.js | `470a01993b45285fac84f5c92df719bd7361cf1c99c3370000513fd91f027756` |
| mda9x14.bin | `9fe382a373c83601dd37ea3088acf6ca3c8d95072ed123689be842886ac33e60` |

The Oldschool font collection documents corrections to some original hardware glyphs. Exact hardware glyph comparisons remain part of the graphics compatibility work.
