# hybrid-12gb-rebar.rom — independent verification (2026-09-09)

Artifact: `hybrid-12gb-rebar.rom`, 999,424 B,
MD5 `a0bacb56fcbc5c6bddbbb82bf005073e`,
SHA256 `22dd0c614112d16c9cfe41998400d6f120c1510c0506e31ffb4f294973de8da9`.
Parents untouched: `backup1.rom` == `GA106.rom` (`999de8af…`), `234583.rom`
(`b85cc1c2…`). Method: direct byte comparison + structural parse, no trust in
build notes. Coordinate space below is carved-img0-relative unless noted
(file offset = carved + `0x9400`; img0 = file `[0x9400,0x19200)`).

## PASS items (verified)

- Container: every byte outside img0 identical to GA106 stock (all diffs
  confined to `[0x9400,0x19200)`); size unchanged; NVGI head + EFI + tail
  byte-identical to GA106.
- PCIR img0 `10DE:2520`; BIT header valid, checksum `0x00`, 17 tokens, token
  directory identical to donor (no pointer moves needed there).
- img0 8-bit sum `0x00` (flex byte at rel `0xFDFF`: donor `0x17` →
  hybrid `0xD1`); EFI 8-bit sum `0x00`.
- Identity: donor version `94.06.19.00.66` present, old `94.06.01.27.01`
  absent from img0.
- DCB `@0x5950` (163 B): content == GA106 DCB `@0x58D0` except exactly the 4
  patched u16 fields (I2C@+4, EXTDEV@+18, CONN@+20; GPIO@+10 unchanged
  `0x4048`). Field-position-preserving repoint proven by paired search.
- I2C/EXTDEV/CONN/GPIO/MEM-TYPE/VOLT/TMDS/V/U payloads all found verbatim in
  GA106 stock (provenance): I2C `G@0x5973`, EXTDEV `G@0x59B5`, CONN `G@0x5A3A`,
  GPIO `G@0x4048`, MEM TYPE `G@0x4126` (+128 B `FF` pad after, as designed),
  VOLT blob `G@[0x420D,0x4407)` → `H@[0xF5D4,…)` (506 B),
  TMDS 25 B, V/U token payloads.
- P-u32 repointing exact: `P+0x68→0xF678` (RAIL), `P+0x6C→0xF5F4` (DEVICE),
  `P+0x70→0xF68E` (POLICY) — each preserves GA106's internal relative layout
  (`0x422D→+0x20`, `0x42C7→+0xBA`, `0x42B1→+0xA4` from blob base `0xF5D4`).
- Donor bytes at the VOLT transplant site were zeros (506 B, free padding) —
  no donor code/data clobbered; new pointer values (`0xF5F4/0xF678/0xF68E`)
  have zero prior hits in donor img0 (no stale references).
- M PTRS: TRAIN/PATTERN/TYPE pointers are GA106's (`0x6E33B/0x6E3AC/0x4126`
  family); single-slot merge keeps donor's UNK0D→`0x50D8`, whose 16 B table
  is identical in both parents (verified) — coherent.
- UNK0D, INFO token, EFI, tail: as documented (donor INFO, GA106 EFI/tail).
- Hybrid-vs-donor img0: only 662 B across 187 small regions (shared code +
  surgical transplants, no wholesale damage).

## OPEN items (residual risks, all POST-time class — see verdict)

1. **`0xFD3F` routine vs VOLT transplant (sharpest open item).** Shared
   donor/hybrid code at carved `0xFD3F` does `MOV DI,0xF5D4` + `MOV ES,CS` +
   `CALL` — i.e. passes ES:DI→`0xF5D4` to a subroutine. That address is now
   the transplanted VOLT block (zeros in donor). GA106's counterpart routine
   points elsewhere. Unknown without disassembly: does the callee READ or
   WRITE, and how many bytes? If it writes scratch there, it can clobber the
   RAM-shadow copy of the VOLT tables. ASSIGNED TASK (30 min, Ghidra):
   disassemble carved `0xFD30–0xFD70` in donor/hybrid, identify the `CALL`
   target, determine read-vs-write and length. This cannot brick anything
   (shadow-RAM-only effect; flash untouched) — worst case is failed POST,
   covered by blind-restore.
2. **Tail-table offset drift (broad, low-severity).** Donor P-content pointers
   (THERMAL/SENSE/BUDGET/FAN/LOW-POWER/…, 24 pointers) resolve into GA106's
   tail, where the corresponding tables sit at DIFFERENT offsets than in
   donor's tail (e.g. THERMAL donor-ptr `0x70917` vs GA106-own `0x6DF98`;
   tails agree on only ~40% of aligned bytes). So hybrid's power/thermal/fan
   init reads GA106-valid tables at donor-expected addresses — right family
   and generation (both report v0-era structures, same GA106M silicon, same
   clocks, same 80 W class), but possibly the WRONG table per pointer.
   Expected effect if hit: wrong fan curve / power tuning, not corruption;
   VBIOS init is defensive and every table parsed is a valid structure.
   No static fix available — this is accepted as test-and-observe risk.
3. **Orphaned donor VOLT at `0x42xx`:** three u16 remnants (`0x42AD/0x4331/
   `0x4347`) persist near carved `0x3FA4` outside the P slots. Benign either
   way (they address donor's valid same-class tables, still present in the
   image); the live path uses the repointed `0xF5xx` copies.

## Why this still gets a (conditional) GO

Every residual above manifests, if at all, at POST time in shadow RAM: failed
POST, wrong fan behavior, or degraded tuning — all recoverable via the
blind-restore USB. Nothing in the image threatens the flashing process
itself (size/layout/checksums valid), and the only brick vector remains an
interrupted/bad flash operation, which backups + CH341A cover.

## Preconditions before any flash (ALL mandatory, several still open)

- [x] ROM verified (this file; two residuals accepted as POST-time class)
- [x] `backup1.rom` (`999de8af…`) verified on disk
- [ ] `backup1.rom` on SECOND media (USB) — owner to confirm
- [ ] iGPU enabled + motherboard-HDMI display TESTED — owner to confirm
- [ ] Blind-recovery USB built + restore rehearsed — owner to confirm
- [ ] OMGVflash Linux build acquired (`--version` runs) — NOT on disk yet,
      BLOCKS execution regardless of everything else
- [ ] Ghidra look at carved `0xFD30–0xFD70` (item 1) — 30 min, recommended
- [ ] Express flash confirmation AFTER the above — owner to give
