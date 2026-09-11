# hybrid-build.md — Phase D assembly record (analysis only, no flash)

Artifact: `hybrid-12gb-rebar.rom` (999,424 B, md5 `a0bacb56fcbc5c6bddbbb82bf005073e`)
Built: 2026-09-09 with `/tmp/opencode/assemble.py` (re-runnable: `--plan`/`--build`).
Parents: `GA106.rom`/`backup1.rom` (`999de8af…`, untouched) and `234583.rom`
(`b85cc1c2…`, read-only source). Container: copy of `GA106.rom`; only legacy
img0 `[0x9400,0x19200)` modified. EFI img1, NVGI/IFR, head/tail: byte-identical
to GA106 stock (verified with `cmp`).

## Direction (per nvinit-deltas.md transplant set)

234583-img0 base (ReBAR-era init) + OUR board tables. No length changes anywhere.

| Transplant | Mechanism | Check |
|---|---|---|
| DCB 163 B ours → donor `@0x5950` | in place, equal size | entries == GA106 stock |
| DCB subs patched | i2c→`0x59f3`, extdev→`0x5a35`, conn→`0x5aba`, gpio `0x4048`, rest 0 | asserted |
| I2C 66 B / EXTDEV 133 B / CONN 69 B / GPIO 222 B | in place, equal size | sections == GA106 stock |
| MEM TYPE 231 B → `@0x4126` + 128 B `FF` pad | ours smaller (rlen 14 vs 22, n=16 both) | n=16, ours |
| M-blob `0x29` B + UNK0D→`0x50d8` | in place; TRAIN/PATTERN already `0xe33b/0xe3ac` (zeros both) | asserted |
| UNK0D 16 B | identical both → untouched | — |
| V (6 B) / U (5 B) tokens | ours in place | — |
| TMDS 25 B → donor `@0x52a1` | in place, identical headers | section == GA106 stock |
| VOLT range `[0x420D,0x4407)` 506 B → free `@0xF5D4` | P-u32 `6c/68/70` → `f5f4/f678/f68e` | DEVICE+POLICY parse v10 |
| PCI img0 checksum | last-byte flex `@0xFDFF` (stock convention) | sum `0x00` |
| RESTRICT / D-token / T-token / I/S/B/C/i/u/x/p/N/L/R/c/2/A tokens / P-blob rest / BIT / EFI | untouched (donor's) | BIT sum `0x00` |

## Deliberately NOT transplanted (with reason)

- DP INFO: v42 multi-blob (entry pointers chase outside the span). Kept donor's;
  DP link training is adaptive. Phase E check: validate HDMI first, DP second;
  DP transplant is the defined follow-up if a DP port stays dark.
- PMU `p` token: kept donor's (init-consistent Falcon ucode).
- EFI img1: kept GA106's (donor img1 `0x16C00` does not fit the `0x16600` slot;
  re-layout out of scope). Logged risk: donor EFI carries its own `0x15`-adjacent
  bytes; if Phase E shows large-BAR enumeration without driver attach, revisit
  with a donor-img1 rebuild (separate procedure).
- Power `0x6xxx` runtime tables: resolve against the kept GA106 EFI/data at
  runtime exactly as stock (P-blob u32s for them untouched).
- S/i strings: donor's (ReBAR-era identity; cosmetic).

## Validation (all green)

- nvbios on carved hybrid img0: INFO `94.06.19.00.66` (donor's); DCB/GPIO/I2C/
  EXTDEV/CONN/TMDS/VOLTAGE-DEVICE content == GA106 stock; MEM TYPE n=16 ours;
  TRAIN/PATTERN v0 (GA106 parity); power failures == donor parity (only the
  relocated RAIL line moves, same `version 20` mode).
- img0/EFI sums `0x00`; BIT header sum `0x00`; md5 unique; size 999,424.

## STOP — flash is the owner's call (Phase E, iGPU staged, backup verified)

`backup1.rom` md5 `999de8af…` required on two media before any flash.
Suggested first-boot checks: BAR1 8/16 GB in `lspci`, `nvidia-smi` FB 12 GB,
fan response + temps (GPIO transplant), then ReBAR enable + re-test.
If PARTIAL (large BAR, 6 GB FB): M transplant revisit. If no POST: blind-restore.
