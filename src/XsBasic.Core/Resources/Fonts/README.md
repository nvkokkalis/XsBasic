# EGA 8×14 bitmap font

The 256 CP437 glyph masks in `ega8x14.bin` are from PC Face by Susam Pal, derived from VileR's Oldschool PC Font Pack v2.2 (IBM EGA 8×14).

The font data is distributed under [Creative Commons Attribution-ShareAlike 4.0 International](https://creativecommons.org/licenses/by-sa/4.0/). The license text accompanies the resource.

- [PC Face source and attribution](https://github.com/susam/pcface/tree/8629ba46b73f58ac88cacbe8e77c6e9975dd221c#license)
- [Original bitmap array](https://github.com/susam/pcface/blob/8629ba46b73f58ac88cacbe8e77c6e9975dd221c/out/oldschool-ega-8x14/fontlist.js)
- [Original font collection](https://int10h.org/oldschool-pc-fonts/)

The conversion stores each glyph's 14 row masks as consecutive bytes in CP437 code order. The most significant bit is the leftmost pixel. No glyph rows were changed.

| File | SHA-256 |
|---|---|
| Source fontlist.js | `87ade723a9ed52acd0cd6daf1d845e7579577fc3a44fbfacdaf20129388c73da` |
| ega8x14.bin | `657ca6588b6bf729f0ed71a3d3c781a465bd30cdfb11eb5fc7e27594c0717ea1` |

The Oldschool font collection documents corrections to some original hardware glyphs. Exact hardware glyph comparisons remain part of the graphics compatibility work.
