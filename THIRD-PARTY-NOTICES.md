# Third-party notices

XsBasic's original code and documentation are available under the MIT license. The bundled materials below retain their respective upstream licenses and copyright notices.

| Component | License and attribution |
|---|---|
| PC Face bitmap glyphs by Susam Pal, derived from VileR's Oldschool PC Font Pack, and the localized Oldschool Plus glyphs | Creative Commons Attribution-ShareAlike 4.0 International. The [font documentation](src/XsBasic.Core/Resources/Fonts/README.md) records the source files, versions, attribution and conversion. |
| GNU Unifont 16.0.04 fallback glyphs | Distributed under the SIL Open Font License 1.1. See the [font documentation and notices](src/XsBasic.Core/Resources/Fonts/). |
| Supplemental DOS code-page mappings | The [mapping documentation](src/XsBasic.Core/Resources/CodePages/README.md) describes the ICU/Unicode IBM 851 and 868 tables, the GNU libiconv-derived CP853 table and the Unicode CP856 table. The original permission notices and applicable license texts accompany the mapping files. |
| Scintilla.NET, Scintilla and Lexilla | Scintilla.NET uses the MIT license. The native Scintilla and Lexilla libraries retain their upstream license. See the [editor component documentation](src/XsBasic.Desktop/Resources/Editor/README.md). |
| SingleStepTests 8086 and 8088 hardware test fixtures | MIT. See the [fixture documentation and license notices](tests/XsBasic.Tests/Fixtures/Cpu/README.md) for the pinned upstream datasets included with the source tests. |

In the Windows binary distribution, the `Desktop/Fonts`, `CLI/Fonts`, `Desktop/CodePages`, `CLI/CodePages` and `Desktop/Editor` directories contain the corresponding notices. The `CodePages` directories also contain the supplemental `.ucp` mapping files with their original attribution. Both packages contain .NET application-host license and third-party notices under `DotNet`. The self-contained package also includes the notices from its exact restored .NET runtime packs.

Microsoft's original GW-BASIC source and historical manuals are development references. Their locations and provenance are documented in [the reference index](docs/references.md). The local `legacy/` reference collection is excluded from Git and the portable distributions.
