# nvinit-deltas.md — Phase B Ghidra evidence (GA106.pci.rom vs 234583.pci.rom)

Method: Ghidra headless re-import of both carved images
(`x86:LE:16:Real Mode`, base `0000:0000`, full auto-analysis) + `Probe19xx` /
`ProbeB` scripts (disassembly windows, xrefs, decompiler). Scripts kept at
`/tmp/opencode/scripts/Probe19xx.java`, `/tmp/opencode/scripts/ProbeB.java`;
raw outputs `/tmp/opencode/probe*.txt`. Supplements (not replaces) the
`*.asm` / `small-diff-contexts.txt` / `cf8-hits.txt` textual evidence.
All `rel` offsets are carved-image-relative = Ghidra address (base 0).

Note on 2026-09-09 GUI session: the interactive Ghidra process holding
`rebar-hybrid` died with its in-memory analysis unsaved (project dir on disk
was empty). Project was rebuilt headless; both programs import + analyze
cleanly and all findings below were re-verified from the rebuilt project.

## Session-2 answers (the decisive items)

- `0x19FE` IS a data table (34 B, `file 0x0ADFE`). Auto-analysis leaves it
  undecoded (`??`) in **both** images. The `Error [Bad Instruction]` at
  `0000:19FE` in the old GA106 tab was correct behavior, not a mistake.
- Consumer: `FUN_0000_22fe` (byte-identical both sides):
  `LEA SI,[0x1a17]; MOV DI,0x20cc; CALL 0x2060; RET`.
  It feeds table byte `@0x1a17` into the shared `0x2060` table-walker.
  Byte `@0x1a17` = `F0` (GA106) vs `E8` (234583). Shared code + differing
  table = the delta IS the table contents. References to `19FE-1A1F`:
  GA106 6x (1 DATA `22fe->1a17` + 5 calls into `1a1b`);
  234583 9x (same DATA ref + 8 calls into `1a1b`, incl. from `7e06/7e67/1c14`).
- `19DC` loop decompiled (identical both sides, `FUN_0000_19c9`):
  indexed I/O-port writer — port base from `word [0x463]`, writes index
  `0x0E←BH` then `0x0F←BL` (`OUT DX,AX` ×2). No ReBAR content; orientation
  proof that the setup reads this code correctly.
- Ext-config walk: the `CF8/CFC` helper pair at `rel 0x3887`
  (`MOV DX,0xCF8/OUT … MOV DX,0xCFC/IN`, cf8-hits `c3887/c388c`) is
  byte-identical in both images (objdump-verified; Ghidra auto-analysis
  leaves it undecoded in both — decode manually with `D` if wanted).
- Cap-ID `0x15` test: NONE in legacy NVINIT (img0). Raw `3C 15` hits
  (`GA106@0x23b08`, `234583@0x1ba60/0x214b9`) all sit past `0xFE00`, i.e.
  inside the EFI (img1) compressed/packed region — linear-sweep decodes
  them as garbage (`lcall $0x153c,…`), so they are compressed-data noise,
  not compare instructions. No `CMP AX,0x15` (`83 F8 15`) anywhere.
- Size list: the `0x01C0` BAR1-mask table is shared, byte-identical,
  at `rel 0x666B` (GA106) vs `rel 0x66EB` (234583, +0x80 shift).
  Verified: `234583@[0x66DB,0x66DB+48) == GA106@[0x665B,0x665B+48)`.

## Per-address deltas

- `19FE` len 34 (PRIME): port-pattern table (`BA/BB/BE/BD`-class words).
  13/34 B differ, incl. consumed byte `@1a17` (`F0`→`E8`). TAKE DONOR'S.
- `19C9/19DC`: shared port writer (see above). NO CHANGE.
- `3887`: shared CF8/CFC pair. NO CHANGE.
- `666B/66EB`: shared size list. NO CHANGE (keep donor's copy in place).
- `1C11` (`FUN_0000_1c11`, `PUSH EDX/PUSH SI/CALL 1a1b/MOV EDX,CS:[SI]/
  AND EDX,0xF000/SHR EDX,0xC/MOV AH,DL`): nibble-extract via shared `1a1b`
  helper. Bytes shared (2 B call-disp noise at `1c31/1c37`). Decoded in
  234583, dormant in GA106 — analysis artifact, NOT a content delta.
- `7E00` region (~`7E00-7EA0`, ~147/160 B differ): reworked code mass.
  GA106 head has a 16 B fragment (`C0 C3 B8 4F 01 C3 CB` + zeros) the donor
  lacks (everything after shifts). Donor-live routines: `7E06` nibble-RMW
  (`CALL 1a1b; AND/OR CS:[SI] nibble`) and `7E44` 32-bit dword-RMW with
  `AL<8 ? 0x1420 : 0x1424` selector + mask tables (`AND/OR CS:[SI]`,
  `CS:[SI+4]`). GA106 holds the same routine family shifted (`+0x11`,
  prologue `66 53 66 56 3C 08…` at `7E55`). TAKE DONOR'S REGION.
- `2011` len 65 (in `FUN_0000_1FE6` table-walk loop, bound `CS:[58D2→5952]`):
  opcode changes (`D2→52/59`) + call redirections. TAKE DONOR'S.
- `274F` len 34 (in `FUN_0000_26FB` init sequence): call-target redirections
  (`A6→9E`, `43→3B`, `85→7D` are E8 displacement bytes), same structure.
  TAKE DONOR'S.
- `228F` len 39: 2 B opcode changes (`66→5E`, `5A→52`); undecoded in both.
  TAKE DONOR'S.
- `0DBA` len 91: data-pattern swap (`F7→EF`) + E8 call redirections to
  shifted targets (`0DFD/0E00`: `d365/d1d9` → `d35d/d1d1`). TAKE DONOR'S.
- `15F5` len 57: NOT straps. Diffs decompose into relocation noise
  (`A1`/`B8` addresses/immediates shifted `-8`) + data constants
  (`9F87→9787`…). Same code, relocated. TAKE DONOR'S. (Strap risk: none —
  no strap-default semantics in this region.)
- `288F` len 71: `A0`-register init writes with changed values/addresses +
  displacements. Init framework → TAKE DONOR'S.
- `3F78` len 78: float tables (clocks/power). Init framework →
  TAKE DONOR'S (board power tuning is re-applied via OUR power/fan tables
  in Phase D, which dominate at runtime).
- `0036`/`00C7`: version/date strings
  (`94.06.01.27.01 10/26/20` → `94.06.19.00.66 04/20/21`).
  TAKE DONOR'S (cosmetic; identifies ReBAR-era build).
- Remaining 1–2 B diffs: E8/74/Jcc displacement noise from insertions.
  IGNORE (they resolve themselves once donor regions are taken whole).

## Transplant set for Phase D (approved direction: 234583 img0 base)

KEEP DONOR'S (ReBAR-era init): everything above marked TAKE DONOR'S, plus
donor BIT header/tokens except where a kept table moves a pointer.

TRANSPLANT OURS (GA106 board identity, all inside img0 `0xFE00`):
DCB `@0x58D0`, I2C `@0x5973`, GPIO `@0x4048`, EXTDEV `@0x59B5`,
CONN `@0x5A3A`, MEM TYPE `@0x4126` (16 entries), MEM TRAIN `@0xE33B` +
PATTERN `@0xE3AC`, TMDS `@0x5221`, DP INFO `@0x7965`,
VOLTAGE DEVICE `@0x422D` + POLICY `@0x42C7`, power/fan/thermal tables per
BIT `P` offsets. Our DCB (10 entries, desktop CONN 0-5) is LARGER than
donor's (4 real entries, laptop) → relocate oversize tables into donor
free space, update BIT token pointers only, lengths never change.

CONTAINER: `GA106.rom` copy (999,424 B). Hybrid img0 stays `0xFE00`;
GA106 EFI (img1 `0x16600`) is kept as-is (donor img1 `0x16C00` does not fit
the slot; re-layout is out of scope). OPEN RISK LOGGED: donor EFI carries
its own `0x15`-adjacent bytes; if ReBAR needs donor GOP, Phase E failure
mode will show large-BAR enumeration without driver attach — then revisit
(option: donor-img1 rebuild, separate procedure).

Checksums: repair both PCI-image 8-bit sums to `0x00` in the hybrid file;
NVGI/IFR untouched (content-bytes-only edits, same offsets/lengths).
Validate offline: carve + nvbios (INFO/DCB/GPIO read as OURS,
version/GOP as donor's), BIT checksum `00`, md5 differs from both parents.
