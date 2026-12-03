# ReBAR on a custom RTX 3060 12 GB (laptop GA106M on a desktop board)

> [!NOTE]
> This is a post-mortem of a reverse engineering attempt of a VBIOS to enable *ReBAR* in a 3060 Frankenstein card, which was **UNSUCCESSFUL**.\
> All files created using GLM 5.3 Flash, with a bit of Muse Spark 1.3 in-between.\
> Some avenues are still open / unexplored, but for now this is what we have.
>
> **Update (2026-12): ReBAR now works on this card without a VBIOS flash:** Use [`physicsdolphin/nv-uefi-unlocker`](https://github.com/physicsdolphin/nv-uefi-unlocker)
> This tool unlocks the card's shipped-half-rate FP16/BF16/TF32 tensor paths as well as enables ReBAR.

A laptop RTX 3060 die (`10DE:2520`) on a custom desktop PCB with 12 GB GDDR6
ships with a driver that works — but without Resizable BAR. This repo
documents the full investigation: proving where ReBAR is gated, building two
verified hybrid vBIOS images, fighting (and losing to) flasher image
validation, programming both via CH341A, and recovering the card to factory,
healthy, twice. Published so the analysis, methods, and negative results are
reusable.

Start here: [REBAR_FINDINGS.md](REBAR_FINDINGS.md) (findings) → [docs/PhaseE-Flash-Checklist.md](docs/PhaseE-Flash-Checklist.md)
(flash campaign log) → [docs/hybrid-verify.md](docs/hybrid-verify.md) (legacy-hybrid verification).

## Result in one paragraph

ReBAR needs a large BAR1 window the stock vBIOS (`94.06.01.27.01`, Oct 2020,
pre-ReBAR mobile image) never advertises: 256 MB max on every OS and driver
tested. Donor premise proven on hardware: stock donor `94.06.19.00.66`
flashed via CH341A enumerates with BAR1 8 GB (`0x3fc0`, exact mirror of stock
`0x1c0`) but 0 MB VRAM (6 GB-tuned training fails on 12 GB chips). Two
hybrids followed. Legacy-transplant (`94.06.19.00.66` init + the board's own
display, power, and 12 GB tables, 17 checks green) could not be written by any
software flasher — all reject *any* modified byte, and the patched nvflashk
bypass reaches only the second, Falcon-side integrity gate — so it was
programmed with a CH341A (byte-exact verify) and the board refused to POST.
EFI-swap (stock legacy + donor EFI, all checksums green) POSTs and boots but
trains 0 MB with dead fans and still 256 MB BAR1 — proving EFI alone carries
neither training nor BAR. Two minimal legacy probes (1 byte, then the full
29 B donor table around the consumed `@0x1a17` byte) both no-POSTed,
exhausting the table avenue: donor init values are incompatible with the
stock surroundings. Factory restored every time; card healthy.

## Layout

| Path | Contents |
|---|---|
| `REBAR_FINDINGS.md` | Full findings: hardware, driver, ReBAR chain, dumps, forensics (Rounds 1–4) |
| `docs/` | Build/verify records, flash log, procedures, guides |
| `scripts/` | Fish evidence runners, blind-restore template (paths use `/home/user`) |
| `roms/` | All firmware images (hash manifest below) |
| `evidence/` | Decoder outputs, diffs, disassembly listings, system captures |
| `donor-evidence/` | Donor-state PCI captures proving 8 GB BAR1 at config level |
| `photos/` | PCB overview, SPI flash close-up, GPU-Z captures (stock, donor, hybrid) |

## ROM hash manifest (MD5 / size)

| File | MD5 | Bytes | Notes |
|---|---|---|---|
| `GA106.rom` = `backup1.rom` | `999de8afd6548704d8fa3e07b18ae10c` | 999424 | Stock card dump (custom 12 GB straps) |
| `234583.rom` | `b85cc1c24d1deefb41ed7cfb6c0e4bb8` | 999424 | Same-board ReBAR-era donor, 6 GB, TechPowerUp 234583 |
| `234583-full-2mb.bin` | `d631c5684f4e083968b7f98243ef4495` | 2097152 | Donor ROM + FF pad; POSTs with 8 GB BAR / 0 MB VRAM |
| `Asus.RTX3060.12288.210507.rom` | `9e946621bc03ae300f0c1c2f97dd824a` | 2048000 | Desktop 12 GB reference (rejected donor), TechPowerUp 235551 |
| `hybrid-12gb-rebar.rom` | `a0bacb56fcbc5c6bddbbb82bf005073e` | 999424 | Legacy-transplant hybrid (17 checks; no POST) |
| `hybrid-efi-swap.rom` | `fafae5762e66eeac2e2922d154f87aae` | 1000960 | EFI-swap hybrid: stock legacy + donor EFI (POSTs, 0 MB, 256 MB) |
| `hybrid-efi-swap-full-2mb.bin` | `03b74d72a1192941f6c68aab5022d60f` | 2097152 | Programmed EFI-swap image (read-back-verified) |
| `probe-R1-minimal.rom` | `4275aa7ae40ba67183000e45f704c799` | 999424 | Version-fields-only probe |
| `probe-R2-noversion.rom` | `8a476a4819c4f68ddb7239744961e35f` | 999424 | Hybrid minus version changes |
| `probe-R3-btoken.rom` | `4875f97377f4a6e1e4716e05c18f0a3c` | 999424 | Fully version-consistent probe |
| `probe-P1-1a17.rom` | `ca5592cbdba7529575ed4b62b6bee068` | 999424 | Single-byte probe `@0x1a17 F0→E8` (no POST) |
| `probe-P1-1a17-full-2mb.bin` | `e12bae1275d158ca0b58fd42ed9097bf` | 2097152 | Programmed Probe A image (read-back-verified) |
| `probe-PB-19FE-table.rom` | `9e943591a1d8d97c16480d32aa3ce743` | 999424 | Full 29 B donor-table probe (no POST) |
| `probe-PB-19FE-table-full-2mb.bin` | `8bcfb606aa3f8165cb4ec3cc8ed7abc2` | 2097152 | Programmed Probe B image (read-back-verified) |
| `GA106.pci.rom` | `75791ca2e1663c4c2e0cab760d40125d` | 156672 | Carved PCI image, stock |
| `234583.pci.rom` | `d0d96c2f87bf2582f4679e9e4439b8d1` | 158208 | Carved PCI image, donor |
| `dumpA.bin` | `5a40561dbd46c11d78ca2fcde5563464` | 2097152 | Full-chip CH341A dump #1 |
| `dumpB.bin` | `792b5827d05e41bba3a54807b4aed461` | 2097152 | Full-chip CH341A dump #2 |
| `original-chip-2mb.bin` | `b3782fa900c271d63f3a8a362853d2cd` | 2097152 | First full-chip dump |
| `pre-donor-chip-dump.bin` | `409b95588b69a9ca3edf1c07c2b6d82b` | 2097152 | Chip state before donor flash (stock + runtime logs) |
| `factory-full-2mb.bin` | `a3d1c2ead27a4fe5924996b812295c5b` | 2097152 | Proven-boot rollback image |
| `hybrid-full-2mb.bin` | `1901ac261581866a32feab400e974bf4` | 2097152 | Programmed legacy-hybrid image (read-back-verified) |
| `verify-ch341a.bin` | `1901ac261581866a32feab400e974bf4` | 2097152 | Post-program read-back (identical) |

## Reproducing / reusing

- Tools are NOT included (all proprietary or third-party): NVIDIA/TechPowerUp
  nvflash family, Veii OMGVflash (TechPowerUp forums), notfromstatefarm
  nvflashk (GitHub), NeoProgrammer/AsProgrammer or flashrom, Ghidra,
  envytools (`github.com/envytools/envytools`). Expected hashes/versions are
  recorded in `docs/PhaseE-Flash-Checklist.md`.
- Reference VBIOS sources: TechPowerUp VGA BIOS collection entries 234583
  (`2520` 6 GB donor), 235551 (ASUS desktop 12 GB), 256247 (same-base stock).
- Procedures: `docs/Hybrid_NVINIT_Procedure.md` (disassembly diff),
  `docs/CH341A-Guide.md` (hardware flashing), `docs/Linux_REBAR_Commands.md`
  (fish playbook), `scripts/` runners. Adapt all paths/addresses; nothing
  here is card-universal.

## Rights & privacy

- VBIOS images: © NVIDIA Corporation (and board vendors); the ASUS image ©
  ASUSTeK. Included as research artifacts also freely available from
  TechPowerUp's collection; remove on request. Analysis text, scripts, and
  procedures in this repo are shared freely for research use.
- Flasher/installer binaries are intentionally NOT included — fetch them from
  their official sources (see above).
- No personal data: hostnames, usernames, UUIDs, and serials were stripped
  from all text; CPU/board identifiers were generalized and APU codenames
  in `evidence/lspci-tree.txt` reduced to generic labels (structure
  preserved); screenshots showing local paths and the system report were
  excluded. Photos show only hardware.

## Status

Closed for good, card healthy on factory firmware. Five images programmed
(stock excluded): donor 8 GB/0 MB, EFI-swap 256 MB/0 MB, legacy-hybrid /
Probe A / Probe B no-POST. Large-BAR + 12 GB never observed together; every
donor-init byte in stock context killed POST. See `REBAR_FINDINGS.md` Round 5
for the closing verdict.

## Possible future avenues (verdicts at close)

1. **Minimal legacy PCIe delta — ATTEMPTED, CLOSED.** The prime `@0x1a17`
   table byte (`F0→E8`) went first as Probe A (no-POST), then the full 29 B
   donor table as Probe B (no-POST, coherence dead). Remaining sub-targets
   (`7E00` RMW mass, `2011/274F/228F/0DBA/15F5/288F` framework, NVINIT/HWSQ
   scripts behind `BIT I @0x293`) sit in the same failed class — donor init
   values in stock context — and were not pursued. See Round 5.
2. **EFI decompress + merge — NOT ATTEMPTED.** Donor EFI trains 6 GB and
   fails 12 GB; stock EFI trains 12 GB but caps BAR. Merging them means
   decompressing both images (compression type 1) and operating on the x64
   GOP with no triangulation map. Documented for others; judged lower yield
   than the probe path that was tried.
3. **Vendor 12 GB ReBAR image — STILL OPEN, EXTERNAL.** No public `2520`
   12 GB ReBAR-era image exists (all customs share the pre-ReBAR base). The
   only zero-risk path is the board vendor shipping one.
