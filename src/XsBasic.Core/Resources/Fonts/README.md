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

## International glyphs

The localized glyphs come from VileR's [Oldschool PC Font Pack v2.2](https://int10h.org/oldschool-pc-fonts/download/), distributed under CC BY-SA 4.0. The source archive `oldschool_pc_font_pack_v2.2_FULL.zip` has SHA-256 `21b3c0a3770ef0afc46564760613d7b078f4fcc9ed93db4b829a440b68822e08`. Extract the Unicode BMP `cmap` and `EBLC`/`EBDT` bitmap strikes of `BmPlus_IBM_CGA.otb`, `BmPlus_IBM_EGA_8x14.otb` and `BmPlus_IBM_MDA.otb`. Each generated resource contains 787 records in Unicode order, with a little-endian 16-bit Unicode code point followed by eight- or nine-dot row masks in the same format as the CP437 resources. The glyph bearings are placed at baselines 7 (CGA) and 11 (EGA/MDA); the extracted ASCII masks match the existing original fonts.

The separate fallback resource is the original [GNU Unifont 16.0.04 HEX build](https://unifoundry.com/pub/unifont/unifont-16.0.04/font-builds/), decoded lazily for glyphs absent from the Plus character set. Copyright © 1998-2025 Roman Czyborra, Paul Hardy, Qianqian Fang, Andrew Miller, Johnnie Weaver, David Corbett, Nils Moskopp, Rebecca Bettencourt, Ho-Seok Ee, et al. The corresponding official OpenType font identifies the dual SIL Open Font License 1.1 and GNU GPL version 2 or later with the GNU font embedding exception. This resource is distributed under the SIL OFL 1.1; the license notices accompany it.

| Resource | SHA-256 |
|---|---|
| plus-cga8x8.bin | `26e790b0dd84583948e466c4f9a908da8f8dd070af234c0880e131087b884232` |
| plus-ega8x14.bin | `e817604bc1e8d1804580acb75976791f1348b8966f1844cb579028175e17b0cb` |
| plus-mda9x14.bin | `0effa9fca4abeed6ae23473ead17717aa105d36ef229925e82a81d45bee94d2b` |
| unifont-16.0.04.hex.gz | `f9c8c7802453f47be02677176aeac2342ee96d354fad7a26cedcce48e68e1d9f` |

The selected code page supplies the Unicode glyph for each byte. The original lower-half controls and ASCII masks are preserved, and shared box/block glyphs retain their original masks. Localized upper-half glyphs use the matching Plus source first, with Unifont rows merged into the adapter's cell dimensions when needed. The EGA nine-dot font and the MDA high-byte masks apply the destination byte's ninth-dot duplication range. CP437 uses the complete original fonts.
