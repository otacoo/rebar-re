# ReBAR on custom RTX 3060 12GB (laptop GA106M on desktop board) — findings

Driver package: `591.74` NVCleanstall (`Display.Driver/nv_dispi.inf: DriverVer 12/30/2025, 32.0.15.9174`)
Card: custom desktop board carrying laptop die, 12GB GDDR6
Machine: B550 board + integrated graphics (recovery display), Windows 10 UEFI
Status: campaign CLOSED, card healthy on factory firmware. Flash-campaign
detail lives in `docs/PhaseE-Flash-Checklist.md` + `docs/hybrid-verify.md`.
Paths below are relative to this repo. Original HWiNFO/GPU-Z system logs are
excluded from the public set; key values are quoted inline.

## TL;DR

* ReBAR is **not fixable by INF alone**. No INF/NVI/profile key enables it.
* State throughout: **256MB BAR1**, GPU-Z `Resizable BAR Disabled`,
  `HWiNFO Supported / Disabled (256 MB)`, `nvidia-smi BAR1 Total 256 MiB`.
* Platform fixed mid-campaign (`Above 4G Yes`, `CSM disabled Yes`), yet
  `Resizable BAR enabled in BIOS` stayed `No` with `BAR1 Supported` capped at
  `64/128/256MB` — vBIOS ceiling, not board.
* VBIOS `94.06.01.27.01` (build `10/26/20`, `E4735 SKU 110`) is a pre-ReBAR
  mobile reference image (laptop ReBAR came Feb/Mar 2021). It exposes PCIe
  ext cap `0x15` but offers no large BAR1 sizes.
* A fully-verified 12 GB-aware hybrid was built, but every software flasher
  enforces whole-image integrity on modified bytes (proven by version-only
  and version-consistent probes); a patched nvflashk wrote identical bytes
  cleanly; CH341A programming of the hybrid produced a verified write but
  no POST. Card recovered to factory via CH341A, healthy.

## 1. What this card and driver actually are

### 1.1 Hardware identity

| Field | Value |
|---|---|
| GPU | GA106, rev A1, 8nm, 276mm², 12000M transistors |
| PCI ID | `VEN_10DE&DEV_2520&SUBSYS_000010DE&REV_A1`, Bus `1:00:0` |
| Codename seen by HWiNFO | `GA106M` (mobile) |
| Cores | `3840 Unified` (full mobile die; desktop 3060 12GB is cut `3584`) |
| VRAM | `12288MB GDDR6 Samsung`, `192-bit`, `336 GB/s` |
| vBIOS | `94.06.01.27.01 [UEFI]` |
| Subvendor | `NVIDIA` (generic — typical custom/franken board) |
| Driver | `32.0.15.9174 (591.74) DCH / Win10 64` (later runs: 591.59) |
| Board/CPU/OS | B550 board, AMD APU (iGPU for recovery), Windows 10, `UEFI Boot Present`, `Secure Boot Disabled`, `HVCI Disabled` |
| iGPU | No VGA enumerated (only `1002:1637` HD-audio stub); disabled in Windows (ConfigManager code 32), enabled in BIOS |

Reference: desktop 3060 12GB = `DEV_2503` (non-LHR) / `DEV_2504` (LHR).
Mobile 3060 = `DEV_2520 / 2560`, GA106M. `2520-as-12GB-desktop` = mobile-die-
on-desktop-PCB ("3060M" class; cf. `arutar/FrankenDriver` precedent).

### 1.2 Driver mod in the package (driver binaries not included here)

Only one custom edit in all 43 INFs of the NVCleanstall package:

```ini
Display.Driver/nvami.inf:417
%NVCleanstall_Added% = Section050, PCI\VEN_10DE&DEV_2520   ; bare ID, no SUBSYS = catch-all

Display.Driver/nvami.inf:33338 [Strings]
NVCleanstall_Added = "NVIDIA GeForce RTX 3060 12 GB"
```

`Section050` (`nvami.inf:4449-4515`) is the ASUS-mobile path (`CopyINF
nvpcf.inf + nvppc.inf`, `FeatureControl 0x214`) vs desktop `Section021`
(`nv_dispi.inf:1962-2022`, used by `DEV_2503/2504` at `nv_dispi.inf:306-307`,
`FeatureControl 4`, `NVRemoveDisplayPhantoms=1`). No ReBAR allowlist exists
in any INF/NVI/profile text (`resiz|rbar|above4g|bar0/1` = 0 true hits across
43 INFs; only false positive `nvmdi.inf:3632 RmOverrideSparseBar12`, an MSI
laptop quirk). Enforcement lives in `nvlddmkm.sys` + GSP + opaque `nvinfo.pb`.

`NVCleanstall.ini`: `AddRootCert=true`, `SkipUnsignedDriverWarning=true`,
`DisableMPO/HDCP/Camera=true`, `MSIEnable=true`. No ReBAR toggle exists.

## 2. How ReBAR enablement works (all 4 must agree)

1. **Platform:** `UEFI native, GPT, CSM Disabled`; `Above 4G Decoding` first,
   then `Re-Size BAR Support = Enabled/Auto`; Zen2+/10th-gen+ CPU + vendor BIOS.
2. **GPU vBIOS:** PCIe ext cap `0x15` with `BAR1` sizes covering VRAM
   (`256MB…16GB`). Desktop 3060 ready from `2021-02-25` (`94.06.14.xx`);
   laptop ReBAR enabled late Feb/Mar 2021 (driver `461.64/465.89`).
3. **Windows WDDM renegotiation** after firmware init.
4. **NVIDIA driver policy** (`>=461.72` for 3060): Control Panel System Info
   `Resizable BAR: Yes` is system-level; per-game use is a second whitelist
   (Profile Inspector `0xF00BA/BB/FF`, NVIDIA App program settings).

Sources: `nvidia.custhelp.com/app/answers/detail/a_id/5165`;
`nvidia.com/en-us/geforce/news/geforce-rtx-30-series-resizable-bar-support/`;
`learn.microsoft.com/.../resizable-bar-support`;
`github.com/NVIDIA/open-gpu-kernel-modules` (`NVreg_EnableResizableBar`,
Linux-only); `github.com/Orbmu2k/nvidiaProfileInspector`.

## 3. ReBAR state — dumps

### 3.1 GPU-Z PCIe Resizable BAR tab (before → after platform fix)

| Row | Before | After (`CSM Disabled / Above 4G Enabled / ReBAR Auto` + cold boot) |
|---|---|---|
| Resizable BAR | Disabled | Disabled |
| GPU Hardware Support | Yes | Yes |
| Above 4G Decode in BIOS | No | **Yes** |
| Resizable BAR enabled in BIOS | No | No |
| CSM disabled | No (i.e. on) | **Yes** |
| GPT / 64-bit / UEFI / Driver | Yes | Yes |
| BAR0 / BAR1 / BAR2 | 16MB / 256MB / 32MB | 16MB / 256MB / 32MB |

Photos: `photos/GPU-Z.gif`, `photos/ReBAR-GPUZ.gif`. GPU-Z reads what firmware
handed Windows: platform fixed, firmware still trains the small aperture.

### 3.2 HWiNFO + nvidia-smi + Linux agreement

```text
Resizable BAR0 Supported/Current: 16 MB / 16 MB
Resizable BAR1 Supported:         64 MB, 128 MB, 256 MB
Resizable BAR1 Current:           256 MB
Resizable BAR2 Supported/Current: 32 MB / 32 MB
BAR1 @ D0000000 (Windows, <4G) / @ 0x7fe0000000 (Linux, >4G — Above-4G works, size capped)
nvidia-smi: FB 12288 MiB / BAR1 Total 256 MiB (Used 228/Free 28)
Linux lspci: BAR 1: current 256MB, supported 64/128/256MB; resource1_resize = 0x1c0
NovaCore AND proprietary nvidia agree — hardware ceiling, driver-independent.
```

Evidence: `evidence/lspci-*.txt`, `dmesg-bar.txt`, `sysfs-resource.txt`,
`resize-bitmaps.txt`.

### 3.3 Platform windows — no Above-4G allocation under Windows

Root Complex window only `C0000000–FEC2FFFF` (later `–FCFFFFFF`), no `>4G`
entry; GPP bridge `0:1:1 → Bus 1` reports `Resizable BAR: Not Supported`.
iGPU VGA absent — not a BAR conflict. (The APU link here is Gen3-only with known
warm-reset quirks, but irrelevant here.)

### 3.4 VBIOS dump `roms/GA106.rom` — pre-ReBAR image, small BAR1 by design

```text
999,424 B (976 KB), SHA256 1204290bf1c6143d2cb3fbbad1aab36c9ded3975d56a97c542bed27f7314428e
MD5 999de8afd6548704d8fa3e07b18ae10c — identical to live backup1.rom
Version 94.06.01.27.01, Copyright (C) 1996-2020 NVIDIA Corp.
```

Layout (file offsets): `NVGI` IFR headers at `0x0000`/`0x2000`; PCI option ROM
at `0x9400` (`55 AA`, `K7400`, `IBM VGA Compatible`, date `10/26/20`, board
`VE4735 SKU 110 VGA BIOS`); `PCIR @0x9570` (`VID 10DE DID 2520`, legacy x86
`65024 B`, `codetype 0`); EFI image at `0x19200` (`91648 B`, last flag);
`BIT @0x95B0` (`ID B8FF`, `BIT\0`, `bcd 0100`, `hlen 12`, `tsize 6`,
`entries 17`, checksum valid) with tokens
`2/B/C/D/I/M/N/P/S/T/U/V/x/d/p/u/i`
(`B v2 @0x23E`, `M v2 @0x2B7`, `P v2 @0x2E0 (232 B)`,
`p Falcon v2 @0x3F7`, `u UEFI v1 @0x3FB` = zeros,
`i INFO v2 @0x408` holding `27 01 06 94 / 10/23/20 / 775047350110`);
`~804,864 B` of Falcon/GSP/security tail after `0x2F800`.

Oct 2020 predates laptop ReBAR (Mar 2021). Newer `2520` VBIOSes are
`94.06.13.xx / 19.xx / 1F.xx / 3A.xx`; this is the oldest `01.27.01` branch.
Closest public match (TechPowerUp `256247`, same version/date/IDs/size) parses
as 0 MB — the 12 GB straps are custom (stock mobile is 6 GB).

### 3.5 ASUS desktop 3060 12 GB (`roms/Asus.RTX3060.12288.210507.rom`) — rejected donor

TechPowerUp `235551` (TUF-RTX3060-O12G): `2,048,000 B` dual copy, SHA256
`656b2946…`, `94.06.25.00.9B` (`05/07/21`, ReBAR era), `2504/8816`,
`170 W/187 W`, `1320/1852/1875 MHz`, `2×HDMI 3×DP`, 18 BIT tokens incl. `E`.
Rejected: different Device ID + LHR + board + flash size + power + clocks —
every axis worse than §3.7 for this board.

### 3.6 Post-reboot proof

After correct settings + cold boot + DDU clean reinstall, §3.1 “After” column
+ fresh `nvidia-smi`/`Large Memory` checks: platform correct, `BAR1
Supported` still `256 MB max`. vBIOS confirmed as the ceiling (not the board).

### 3.7 `roms/234583.rom` — same-board ReBAR-era donor (`2520`, 6 GB caveat)

TechPowerUp `234583`: `999,424 B`, MD5 `b85cc1c2…` (verified),
`94.06.19.00.66` (`04/20/21`, post-ReBAR), `10DE 2520 / 10DE 0000`,
`E4735 SKU 110`, `900/1425/1750 MHz`, `80 W/95 W`, same 17-token BIT,
EFI `93184 B` (+1536 B newer GOP). Ideal donor except: 6 GB stock straps,
laptop DCB/GPIO/EXTDEV (no desktop display outputs, wrong fan/thermal pins —
proven by `evidence/nvbios-diff.txt`: custom DCB = full `CONN 0–5` desktop
vs donor stubs; GPIO panel/fan/HPD vs power signals; `INA3221` monitors
absent). Headless probe only; 12 GB training unproven on it.

## 4. Why INF-only tweaks cannot enable ReBAR here

See §1.2 + `docs/` analysis notes: zero ReBAR keys in INFs/NVI/profile DB;
`nvinfo.pb` opaque; `nvlddmkm.sys` strings triage clean (only `ForBar/ERRBAR`
false positives; `BAR1 PDE/PTE` = UVM paging). No documented Windows
`RmEnableResBar`-style key exists (Linux-only `NVreg_EnableResizableBar`
does not apply); Profile Inspector/App toggles only tune whitelisted games
after BAR1 is already large.

## 5. What was done (condensed; full detail in `docs/`)

1. Platform fixed per §2 (CSM→Above4G→ReBAR order, cold boots, DDU) — §3.6.
2. VBIOS forensics: full ROM layout/BIT decode (§3.4), ASUS rejection (§3.5),
   donor selection (§3.7), `envytools nvbios` valid decode + DCB/GPIO verdicts
   (`evidence/nvbios-diff.txt`), Ghidra triage (`evidence/small-diff-
   contexts.txt`, `asm-diff.txt`, `cf8-hits.txt`, `docs/nvinit-deltas.md`).
3. Verified hybrid built (`roms/hybrid-12gb-rebar.rom`, `docs/hybrid-build.md`,
   `docs/hybrid-verify.md`, 17 checks): donor ReBAR init + board DCB/GPIO/
   EXTDEV/12 GB training + relocated VOLT, checksums repaired.
4. Software flash campaign (`docs/PhaseE-Flash-Checklist.md`): OMGVflash +
   nvflashk enforce whole-image integrity on ANY modified byte (version-only
   R1, version-reverted R2, fully-consistent R3, and hybrid all abort
   identically; byte-identical backup writes fine on both tools). Patched
   nvflashk (7× je→jmp, verified) wrote identical bytes cleanly (read-back
   classified benign). `gpumode` N/A on this card.
5. CH341A hardware path (IS25WP016, SOIC-8, 1.8 V): full 2 MB dumps,
   `hybrid-full-2mb.bin` programmed + read-back-verified BYTE-EXACT, but no
   POST (board hangs in early enumeration even via iGPU fallback).
   Factory restored the same way; card healthy. Post-mortem suspects donor
   init + custom TRAIN tables, or EFI/legacy handoff.

## 6. Deep reverse-engineering notes (`nvlddmkm.sys` + GSP + `nvinfo.pb`)

`strings` triage over all INFs, `nvdrsdb.bin`, installer NVI/DLL/CFG,
`nvinfo.pb` (153,562 B, opaque blob, copy flag `0x4000`), `nvlddmkm.sys`
(~100 MB, `32.0.15.9174`): zero true ReBAR strings. Policy lives compiled
into RM + GSP (`gsp_ga10x.bin`/`gsp_tu10x.bin`) and/or `nvinfo.pb`. Any
`.sys`/`.inf` edit breaks the `nv_disp.cat` chain (already worked around via
NVCleanstall cert handling). Cleanest driver-independent signal remains the
Linux live-USB `lspci`/`iomem`/`dmesg` set in `evidence/`.

## 7. Diagnostics cheat-sheet

```powershell
nvidia-smi -q -d MEMORY            # BAR1 Total 12288/16384 = on; 256 = off
msinfo32                           # BIOS Mode should be UEFI
# Device Manager > GPU > Resources: want Large Memory Range
# NV CPL > Help > System Information: Resizable BAR Yes/No
# GPU-Z Advanced → PCIe Resizable BAR (authoritative per-boot view)
```

```bash
sudo lspci -vv -s 01:00.0 | grep -i -A12 -E "resizable|BAR"
cat /sys/bus/pci/devices/0000:01:00.0/resource1_resize   # 0x1c0 = 64/128/256MB only
cat /proc/iomem | grep -i "PCI Bus 0000:01"
```

`docs/Linux_REBAR_Commands.md` (fish/CachyOS playbook),
`docs/Hybrid_NVINIT_Procedure.md` (Ghidra method), `scripts/` runners.

## 8. Files in this repo

- `roms/`: stock dump (`GA106.rom` = `backup1.rom`), donor (`234583.rom`),
  desktop reference (`Asus…rom`), hybrid + full-chip variants
  (`hybrid-12gb-rebar.rom`, `hybrid-full-2mb.bin`, `factory-full-2mb.bin`),
  probes (`probe-R1/R2/R3`), carved PCI images, CH341A dumps
  (`dumpA/B`, `original-chip-2mb.bin`, `verify-ch341a.bin`). See hash
  manifest in `README.md`.
- `evidence/`: nvbios decodes + diff, objdump listings + diff, CF8 hits,
  small-diff triage table, lspci/dmesg/sysfs/iomem captures, tool logs.
- `docs/`: build/verify records, flash campaign log, procedures, guides.
- `scripts/`: fish evidence runners, blind-restore template.
- `photos/`: PCB overview, SPI chip close-up, GPU-Z captures.

## 9. Outcome

ReBAR not achieved. Root cause (vBIOS small-BAR mask) proven; a correct,
verified hybrid was built and deterministically programmed, but the board
does not POST with donor-derived init on this custom 12 GB configuration.
All artifacts, methods, and negative results are preserved here so nobody
repeats the blind alleys (INF edits, per-game toggles, `nvflashk`/OMGVflash
flag combos, `ReBarUEFI` without a large cap, desktop-BIOS cross-flash).
Plausible next work (not attempted): minimal hybrid keeping GA106's TRAIN
path and porting only the PCIe-side delta; donor-EFI rebuild; direct
outreach for a vendor 12 GB ReBAR image.

## Round 2 — triangulation + IDA venue (post-closure notes)

Three-way static comparison (GA106 vs 234583 vs desktop ASUS 2504,
ReBAR-certain) exhausted pattern-hunting: the `0x01C0` word occurs exactly
once in ALL three (shared table, not the mask); no large-BAR bitmask words
(bits 9–14 shapes) exist in ANY legacy image including desktop; the
19DC-loop/CF8-helper framework is byte-shared across all three (ASUS shifted
`−0x8A`). The BAR mask is not a plaintext constant — it lives in init
bytecode/straps/GOP behavior, i.e. real disassembly territory (Ghidra done,
IDA open). Conversely this maps exactly what an IDA session can SKIP
(shared framework above) vs attack (the 46 known diff regions +
`evidence/small-diff-contexts.txt`, prime `rel 0x19FE`, EFI images).
IDA Pro 9.0 + ida-pro-mcp are now installed on this machine and wired into
opencode (`mcp.idalib`, stdio, roms dir as cwd) — takes effect after an
opencode restart. Headless IDA batch was additionally proven here directly
(`idat.exe -B` + IDAPython, IDA 9 API): both carved images decode correctly
as 16-bit real mode (segment was 64-bit by default and had to be flipped),
full triage disassembly diffed (`mcp-out/ida16-diff.txt`, 535 lines).
Result: shared init framework (19DC writer loop, CF8/CFC helpers
byte-identical; all small diffs are call-displacement noise + relocated data
refs), differing data tables (19FE region confirmed DATA, no xrefs — walked
via registers), and no differing extended-config-space programming visible in
legacy x86 init. The ReBAR delta is therefore NOT in legacy BIOS code — it
lives in NVINIT/HWSQ script blobs, straps, or GOP behavior. First IDA
session: open `roms/GA106.pci.rom` + `roms/234583.pci.rom` (x86-16 real mode) via `idb_open`, diff the 46 regions
in `evidence/small-diff-contexts.txt` from `rel 0x19FE`, answer what programs
PCIe extended-config space differently.
Closer laptop donors if a fresher base is wanted instead of 234583
(Apr 2021): Gigabyte `94.06.1F.00.20` (Apr 2021, SUBSYS `10DE 0000`
generic) or MSI `94.06.2B.00.4E` (Dec 2021, newest 2520 found, 80 W,
Samsung). Caveat unchanged: 6 GB straps + laptop DCB/GPIO on all of them;
no public 12 GB ReBAR-era 2520 image exists (all customs share the pre-ReBAR
base — TechPowerUp 282275 is literally tagged `noresizebar`).

## Round 3 — donor premise PROVEN on hardware (2026-09-11, owner-flashed)

- Stock `234583-full-2mb.bin` (MD5 `d631c568…`) programmed via CH341A:
  PC POSTs, card enumerates on donor init. Donor-init viability on this
  board: YES (the hybrid's no-POST is therefore in the TRANSPLANTED tables,
  not donor init per se).
- GPU-Z (`photos/GPUZ-234583.gif`): `10DE 2520 / 10DE 0000`, 3840 shaders,
  `48/120` ROPs/TMUs, Rev FF, BIOS Unknown, PCIe `x16 4.0 @ x16 3.0 (?)`,
  driver `591.59` bound via the `DEV_2520` catch-all — but VRAM `0 MB /
  Unknown / 0 MHz`, clocks 0. Memory training FAILED (6 GB-tuned v89 TRAIN
  on 12 GB chips), exactly as predicted. Windows: `nvidia-smi` no-comm,
  `ProblemCode 43` — driver binds, device can't start (no VRAM), so no
  driver fight is meaningful in this state.
- ReBAR tab (`photos/GPUZ-ReBAR-234583.gif`): EVERY requirement Yes,
  `Resizable BAR Enabled`, **BAR1 = 8192 MB**. Donor advertises large BAR
  on this board. Premise proven; hunt resumes with a proven target.
- Pre-flash `saved_dump.bin` forensics (`roms/pre-donor-chip-dump.bin`):
  img0+img1 were stock-identical (zero diffs below `0xC7A00`); 9747 B of
  tail drift above (sparse `06→04` single-bytes + 9 KB `BBX`-tagged binary
  telemetry journal) = firmware runtime-mutable data, benign.
  `factory-full-2mb.bin` remains the valid restore.
- Prime hypothesis refined: legacy-x86 triage showed NO differing
  ext-config programming, yet donor advertises 8 GB BAR1 — by elimination
  the advertisement path likely lives in donor EFI/GOP (93184 B vs ours
  91648 B). Next target: OUR legacy init (proven 12 GB POST) + DONOR EFI
  (large BAR) = img1 swap with re-layout (donor `0x16C00` vs our `0x16600`
  slot; the deferred donor-img1 rebuild). Open sub-question: does the BAR
  list scale with trained VRAM (8 GB for 6 GB → 16 GB for 12 GB), or is 8 GB
  the donor's cap? Answerable only once 12 GB trains under donor-derived
  init. Modded-234583-zero-TRAIN stays cancelled (Round 2).
## Round 2 verdict: donor-TRANSPLANT dead, self-modification primary
- The no-POST killed wholesale donor init transplants, not firmware
  modification itself: CH341A writes byte-exact (proven), read-backs verify,
  recovery is routine, and the card runs modified legacy tables today.
  Remaining venue = MINIMAL probes on the POST-proven base (few bytes +
  checksum, one variable per CH341A cycle), motivated by triangulated
  findings — never again by bulk donor content.
- V-field correction: an early read misattributed bytes (now fixed). Truth:
  second virtual-field pointer aims at an identical populated table in GA106
  AND desktop ASUS (`10 0D 1C 34 B0 8F 11…`), while donor aims at zeros.
  Three-way filter verdict: populated-vs-zero does NOT track ReBAR — a
  donor-zeros transplant was CANCELLED before any flash. Donor diffs are now
  used as a FILTER (shared-with-desktop = not ReBAR-related), not a source.
- Still open as hypotheses (unproven): HWSQ/NVINIT script blobs, strap
  defaults, GOP behavior. Safest next probe if pursued: GOP size-check
  (same-size signed GOP swap is the one vendor-designed modification path);
  Bar-mask constants do not exist as plaintext anywhere (all three images).
  UPDATE: GOP probe dead — all three EFI images are opaque (no plaintext
  GOP/UEFI strings) and all three differ in size (91648/93184/92672), so no
  same-size swap exists between any pair.
- Desktop donors assessed and REJECTED as transplant base (owner proposed,
  overruled with reasons): 2503/2504 = different die config (3584c, LHR),
  different Device ID (hardware-strapped — firmware can't change it),
  different board reference (not E4735), 170 W vs 80 W VRM (overcurrent
  risk), +47% clocks, 2 MB dual flash vs 1 MB single, different DCB/GPIO.
  Form factor (desktop PCB) does not determine firmware compatibility —
  die + board reference + power design do, and all three point at the
  E4735-mobile lineage the card already runs. Desktop keeps ONE role:
  ReBAR-certain FUNCTIONAL reference in triangulation (ASUS already parsed).
- Open question that decides the donor premise: 234583's own large-BAR
  advertisement was never measured (date-assumed). Proposed discriminator:
  headless CH341A flash of unmodified 234583 (`roms/234583-full-2mb.bin`,
  prebuilt 2 MB: stock `234583.rom` + FF pad, MD5 `d631c568…`, same layout
  convention as `factory-full-2mb.bin`), iGPU boot, `lspci` BAR1 readout only (no display
  expected — laptop DCB; 60 s thermal discipline — laptop fan map; 6 GB or
  failed training acceptable — enumeration is the readout), then immediate
  factory-full restore. Large BAR → donor confirmed, hunt resumes with a
  proven target. 256 MB → donor has nothing to give; donor work stops.
- Modded-234583 (donor + our 12 GB memory tables) CANCELLED before any
  build — mapping killed it, owner-agreed efficiency motive notwithstanding:
  our TRAIN `@0xE33B` + PATTERN `@0xE3AC` are 113 B of ZEROS each (our card
  trains 12 GB without M-TRAIN, strap/legacy path), while donor's are
  populated v89/v2e init CODE (`2E 8A…E8…`, uniq 53/40). Zeroing donor
  TRAIN = deleting its memory-training routines — the same donor-init +
  zero-training combination the hybrid already no-POSTed on. MEM TYPE alone
  would swap cleanly (same `@0x4126`, 231 B + FF pad) but is insufficient
  without the training path. Verdict stands: stock-234583-headless FIRST
  (gates everything); a 12 GB donor-init image would mean retargeting
  donor TRAIN density params, never zeroing — new project, only if stock
  proves large-BAR.

## Round 4 — EFI-swap hybrid (stock legacy + donor EFI): POSTs, 0 MB, 256 MB

Deferred donor-img1 rebuild from Round 3, built after donor-evidence
confirmed the premise at PCI-config level (`donor-evidence/`:
`resource1_resize = 0x3fc0`, BAR1 `0x7c00000000-0x7dffffffff` = 8 GB,
`lspci` BAR1 current 8 GB / supported 64 MB…8 GB — exact mirror of stock
`0x1c0`; `nvidia-smi` empty as expected with untrained VRAM).

Build (`roms/hybrid-efi-swap.rom`, 1,000,960 B, MD5
`fafae5762e66eeac2e2922d154f87aae`; full-chip
`roms/hybrid-efi-swap-full-2mb.bin`, 2,097,152 B, MD5
`03b74d72a1192941f6c68aab5022d60f`): stock head `[0,0x9400)` + stock
legacy img0 `0xFE00` + donor EFI img1 `0x16C00` at `0x19200` + stock tail
`0xC4800` shifted `0x2F800→0x2FE00` (`+0x600`, FF-pad to 2 MB). No BIT/P
pointer edits: large pointers resolve as
`file = 0x9400 + ptr + UEFI_len`, so identical logical pointers land
`+0x600` further onto the shifted tail with byte-identical content
(verified PERF/THERMAL/VOLT-MAP 64/64). `u` token zeros in both (no UEFI
version gate), NVGI headers identical (size-agnostic for this delta), PCI
chain valid (img0 `0x7F/00`, img1 `0xB6/80`, both sums `00`, BIT `00`),
head/img0 byte-identical to stock, img1 byte-identical to donor, tail
byte-identical to stock (shifted). EFI images are 99.5% different
compressed bytes — a wholesale GOP replacement, not a surgical patch.

Flash result (software path refused as usual for modified bytes; CH341A
program + read-back-verify byte-exact): card POSTs and boots — unlike the
legacy-transplant hybrid's no-POST. But:
- GPU-Z (`photos/GPUZ-hybrid.gif`): Basic Display, Rev FF, BIOS Unknown,
  3840 shaders, `48/120`, 0 MB / Unknown / 0 MHz, clocks 0, BAR Disabled.
- ReBAR tab (`photos/GPUZ-ReBAR-hybrid.gif`): all platform rows Yes,
  driver No, BAR0 16 MB / BAR1 256 MB / BAR2 32 MB.
- `ProblemCode 0` on the adapter entry, `nvidia-smi` NVML Not Found (no
  NVIDIA driver bound — same 0 MB root as donor-full's Code 43, different
  driver state; no driver work is meaningful until VRAM trains).
- Fans dead (laptop-mapped GOP init + untrained board) — thermal risk;
  short runtime only.

Interpretation (all three states now observed: stock 12 GB+256 MB,
donor-full 0 MB+8 GB, EFI-swap 0 MB+256 MB):
- EFI alone does NOT carry BAR. Same donor EFI advertises 8 GB on donor
  legacy/head/tail but 256 MB on stock legacy/head/tail — the BAR
  advertisement needs legacy/head/tail data too.
- Training needs EFI too: stock legacy tables that train 12 GB under stock
  EFI train 0 MB under donor EFI (UEFI boot never executes legacy x86, so
  VRAM init runs through the donor GOP path, 6 GB-tuned, and fails).
- BAR does NOT scale with trained VRAM: donor-full and EFI-swap are both
  0 MB yet advertise 8 GB vs 256 MB. The open Round 3 sub-question is
  answered halfway — the list is firmware-content-driven, not
  training-result-driven.
- EFI-swap is POST-safe (board enumerates, iGPU fallback usable) where
  legacy-transplant was not — but it is a dead end for ReBAR as built.

Restore + close: software restore (`nvflashk -6 backup1.rom`,
identical-content path proven) since the card enumerates — no disassembly
needed. Cold boot verified healthy: `591.59 P8`, 0% util, 31 °C, 9.21 W,
12 GB back. Campaign CLOSED with card intact. The large-BAR + 12 GB
combination was never observed in any tested image.

## Round 5 — minimal legacy probes: one byte and full table both no-POST (closed for good)

Motivation: EFI-swap proved EFI alone carries neither training nor BAR, so
the delta must involve legacy data. Target: the `19FE` port-pattern table,
whose consumed byte `@0x1a17` (`F0` stock / `E8` donor) feeds the shared
walker `0x2060` (`LEA SI,[0x1a17]` + `DI=0x20cc` callback + `CALL 0x2060`;
`BSF` bit-iteration over set bits; `F0→E8` = bit 4 → bit 3). Mechanism
decoded via IDA (x86-16 real mode) with capstone cross-check: `19DC`
indexed-port writer, `2060` walker, `20CC` `CS:` jump-table dispatch, and
DCB-following `0x2138` (`cs:[0x58D2]` stock vs `cs:[0x5952]` donor — the
framework reads the image-local DCB, so transplants kept ours).

Probe A (`roms/probe-P1-1a17.rom`, 999,424 B, MD5 `ca5592cb…`;
`probe-P1-1a17-full-2mb.bin`, MD5 `e12bae12…`): stock + 2 bytes (`0xAE17`
`F0→E8`, flex `0x191FF 0x80→0x88`), both sums `00`. Software first: stock
nvflashk refuses (`Invalid firmware image` on an identical version/ID
match); patched nvflashk passes host validation, then dies at Falcon HALT —
the patch's FIRST modified-write test: two independent layers (host gate +
Falcon-side integrity gate), software path for modified bytes closed on both
tools. EEPROM verified untouched afterward (read-back `10865ee4…` vs stock
`999de8af…` = 2,359 B of runtime-log drift only: RMA `@0x4120`, counter
`@0xC1088`, tail telemetry above `0xC7A00`; zero diffs in both PCI spans).
CH341A program + byte-exact verify → **no POST**.

Probe B (`roms/probe-PB-19FE-table.rom`, MD5 `9e943591…`;
`probe-PB-19FE-table-full-2mb.bin`, MD5 `8bcfb606…`): full 29 B donor table
`[0x19FE,0x1A1B)` = 11 content bytes + flex (`0x80→0xD8`), GA `LEA`/code
untouched, both sums `00`. Hypothesis: A died from 1-of-13 incoherence; the
self-consistent donor set might POST. CH341A byte-exact → **no POST**.
Coherence dead with it: donor values are incompatible with the stock
surroundings, not with each other.

Interpretation: a BAR-size selector would not hang POST, but pin/display
init would. The `19FE` table is POST-critical init data — the wrong target
for BAR, and the avenue is exhausted, not just the byte.

Scoreboard, all programmed images: stock POSTs (256 MB / 12 GB); donor
POSTs (8 GB / 0 MB); EFI-swap POSTs (256 MB / 0 MB, fans dead);
legacy-hybrid, Probe A, Probe B: no POST. Large-BAR + 12 GB was never
observed. Every donor-init byte placed in stock context killed POST (3×).

Verdict: firmware-probe campaign CLOSED FOR GOOD. Card returned to factory
firmware via the routine CH341A path. The only remaining path is external
and zero-risk: a vendor 12 GB ReBAR image, if one ever surfaces.
