# Hybrid path procedure — NVINIT/Ghidra disassembly diff → OMGVflash hybrid (GA106 / 2520)

Goal: build a 12GB-aware, ReBAR-capable image = `234583` ReBAR-era init/GOP
framework + your board's DCB/GPIO/EXTDEV/12GB memory training, then flash via
OMGVflash with checksums repaired. CH341A stays benched unless a flash fails.

**One-file runner:** `hybrid-run.fish` (same folder) automates every
machine step below through Phase C + evidence pack — analysis only, zero
flash commands, and it refuses `--flash` outright:
```fish
cd /home/user/Downloads/Specs/rebar
chmod +x hybrid-run.fish
fish hybrid-run.fish
```
Ghidra GUI work (Phase B) and any Phase E flashing stay manual by design.

**Run order / who does what:**
| Step | `hybrid-run.fish` does it? | You do it by hand? |
|---|---|---|
| Env check, hashes, `§1` hardware dumps | ✅ yes | — |
| Carve `.pci.rom`s | ✅ yes | — |
| Installs (pacman, envytools build, ghidra, objdump) | ✅ yes | — |
| nvbios decode + validate + `nvbios-diff` | ✅ yes | — |
| Phase A objdump diff + `CF8` hunt | ✅ yes | read the outputs |
| Strap attempt + ext-cap baseline (Phase C machine parts) | ✅ yes (tolerant) | — |
| Forensics + evidence tarball | ✅ yes | bring the tarball back |
| Phase B Ghidra compare | — | ✅ GUI, per Phase B below |
| `nvinit-deltas.md` write-up | — | ✅ then report back |
| Phase D hybrid assembly | — | ✅ only after deltas approved |
| Phase E flash/verify/rollback | — | ✅ only on express confirmation |

So: run the fish file first (it regenerates everything fresh), then work
Phase B in Ghidra using its outputs (`asm-diff.txt`, `cf8-hits.txt`,
`small-diff-contexts.txt`). One command, then GUI:

Status of the hunt (2026-09-09, all in `Specs/rebar/`):
- `0x01C0` (current BAR1 mask) occurs exactly ONCE per legacy image, in
  byte-identical context (`GA106.pci.rom` rel `0x666B` vs `234583.pci.rom`
  rel `0x66EB`) — shared table, NOT the differentiator. Same for the PPCI
  `0x00088000` sites and the `CF8/CFC` routines (`rel 0x3887`, identical).
- Legacy images differ in 14,765/65,024 B (22.7%) across 46 regions. Most
  1–2 B diffs are call/jump displacement noise from insertions elsewhere.
- PRIME TARGET `rel 0x19FE` (34 B, file `0x0ADFE`): port-I/O probing loop
  (`mov dx,imm16` / `in,out` patterns over `BA/BE/BD`-class ports) with
  different probe values per image — candidate PCI/extended-capability
  enumeration where ReBAR cap `0x15` handling may diverge. Disassemble first.
- Supporting targets: `0x15F5` (57 B data-table swap, possibly straps/timings),
  `0x288F` (71 B `A0`-register init writes), `0x3F78` (78 B clock/power floats),
  `0x0DBA` (91 B: data swap + call redirections), `0x2011`/`0x274F`/`0x228F`.
- `234583` DCB/GPIO/EXTDEV are laptop parts — any hybrid keeps YOUR
  DCB (`CONN 0-5` desktop), GPIO, EXTDEV (`INA3221`), and 12GB `M` training.

All blocks below are fish syntax, run from `/home/user/Downloads/Specs/rebar`.
`GA106.pci.rom` (156,672 B) and `234583.pci.rom` (158,208 B) already exist there
(carved `full[0x9400:0x2F800]` / `[0x9400:0x2FE00]`). If missing, re-run the
`dd` carve lines from `Linux_REBAR_Commands.md §3`.

## Phase A — quick textual disassembly diff (minutes, orients Phase B)

```fish
sudo pacman -Syu --needed --noconfirm binutils capstone python-capstone
objdump -b binary -m i8086 --adjust-vma=0xC0000 -D GA106.pci.rom > ga106.asm
objdump -b binary -m i8086 --adjust-vma=0xC0000 -D 234583.pci.rom > x.asm
wc -l ga106.asm x.asm
diff -u ga106.asm x.asm | tee asm-diff.txt | head -100; wc -l asm-diff.txt
# Linear sweep misreads data as code — treat as a MAP, not truth. Real work is Phase B.
grep -n -i -E "out.*0xcf8|in.*0xcfc|0xcf8|0xcfc" ga106.asm | head -20
```

## Phase B — Ghidra diff, click by click (for your exact state)

Your screenshots show the ideal setup already: project `rebar-hybrid`,
`GA106.pci.rom` imported as Raw Binary + `x86:LE:16:Real Mode`, base address
left at `0000:0000`. **Keep that base** — it means Ghidra addresses equal
carved-file offsets directly (`rel 0x19FE` = `0000:19FE`, entry = `0000:0003`).
No reimport needed. (The `0xC0000` in older notes was the physical load
address — irrelevant as long as both programs use the same base.)

0. Import the second file: in the `Ghidra: rebar-hybrid` project window,
   File → Import File → pick `234583.pci.rom` → same Format/Language choices
   as your screenshot 2 → OK. When it asks "Analyze now?" click Yes
   (defaults are fine). Do the same Analyze-Yes for `GA106.pci.rom` if asked.
   Open each program by double-clicking it (each opens a CodeBrowser tab).
1. Disassemble the entry: click inside the Listing pane, press `G`
   (Navigation → Go To), type `3`, Enter — cursor lands on `0000:0003`
   (currently raw bytes, like your screenshot 3). Press `D` (right-click →
   Disassemble). Instructions appear instead of bytes. Press `F`
   (right-click → Create Function) so the Decompiler pane (right side,
   currently "No Function") fills in.
2. Go to the prime target: press `G`, type `19fe`, Enter. Still bytes?
   Press `D`, then `F`. Read the Listing: you should see `MOV DX,…` /
   `IN,OUT` port instructions and conditional jumps. Flip to the `234583`
   tab (`Ctrl+Tab` or click its tab) and do the same `G → 19fe → D → F`.
   Put the two windows side by side (drag a tab out, or tile them with your
   window manager) and compare branch by branch.
3. Orientation check (2 min, proves your setup reads this code correctly):
   `G → 3887 → D → F` in both. Both sides must look IDENTICAL here
   (`MOV DX,0xCF8` / `OUT`, `MOV DX,0xCFC` / `IN` helpers — matches the
   `cf8-hits.txt` lines at `c3887/c388c`). If identical, your process works;
   differences elsewhere are real.
4. Walk the rest of the priority list the same way (`G`, address, `D`, `F`,
   compare): `288F` (register-init writes), `0DBA` (data + call redirections),
   `15F5` (data table), `2011`, `274F`, `228F`. For pure-data regions
   (`3F78` floats, `666B` size-list word): right-click → Data → Word/Dword/
   Float instead of `D`, and just note the values per side.
5. Decompiler use: click any instruction inside a created function and the
   Decompiler pane shows C-like code — best for answering "what port is
   probed, what value is compared, where does it jump". 16-bit decomp is
   ugly; trust the Listing first, Decompiler second.
6. What you are hunting at `19FE`: which I/O ports get probed (`DX` values),
   any read of PCI extended config space (offsets `0x100` and up, programmed
   via the `CF8` helper), any compare against cap ID `0x15`, any walk that
   follows a "next pointer" (bits 20–31 style shifts/masks), and any branch
   that differs between the two images. Screenshot anything suspicious
   (Listing + Decompiler) and note the addresses.
7. Optional (skip on first pass): Project window → Tools → Version Tracking →
   new session with both programs → run function matching. It auto-aligns
   the call-displacement noise; unmatched blocks = real changes. Useful, not
   required — manual comparison at the listed addresses already covers it.
8. Write `Specs/rebar/nvinit-deltas.md`: one entry per address (both sides'
   behavior + plain-language difference). STOP there and report back — no
   edits until the transplant set is named from this evidence.

### Session 2 — reading your screenshots (you are on track)

- `??` rows are just "bytes Ghidra hasn't decoded yet" — normal for a raw
  ROM. MOVs appear only after you press `D` (your `234583` shot at `19FE`
  proves it: `MOV SI,…` / `MOV BX,…` / `OUT` all showed up).
- `0000:0000–001B` is the ROM header ASCII (`U…7400…VIDEO…IBM`) — data,
  never disassemble it. Real code starts via the `JMP` at `0000:0003`.
- The `Error [Bad Instruction] … at 0000:19fe` in the GA106 tab is EXPECTED
  and informative, not a mistake: GA106's bytes there don't form the same
  instruction start as 234583's. Treat `0x19FE` as a DATA table for now.
  (234583's "clean" decode there is suspect too — it drifts at `1a06` into
  `AAA` padding and a stray segment prefix, the classic signature of
  decoding data as code. If you made `FUN_0000_19fe` there: right-click its
  header → Delete Function, then select `19FE–1A1F` → right-click → Data →
  Word, so both sides view it as a table.)
- Ignore the Decompiler `spacebase` warning (normal for 16-bit) and the
  entry `thunk` (it's just a jump).
- Decisive 10-minute move: decompile the SHARED loop just above the table —
  `G → 19dc → D → F` in either tab (both images are byte-identical there, so
  one decompile serves both). The Decompiler will show the loop that consumes
  the `19FE` table: which registers/ports it programs from it. Screenshot
  that decompile.
- Confirm the consumer: right-click `0000:19FE` → References → Show
  references to `0000:19FE`. If the `19DC` loop references it, the case is
  closed: shared code + differing table = the delta IS the table contents
  (already fully captured in `small-diff-contexts.txt`, no further
  disassembly needed to scope it).
- Report: the decompiled `19DC`-loop logic (ports/registers touched) + the
  reference results. That single answer tells us what the table means.

## Phase C — strap-assisted nvbios + runtime ext-cap baseline (parallel, no flash)

```fish
# nvbios decodes more (MMIOINIT/HWEA/RAM type) with the hardware strap:
sudo /home/user/envytools/nva/nvagetbios -s > strap.bin 2>strap.err; echo "exit $status"; xxd strap.bin | head -5
# (needs root; needs Nova/nouveau unbound — RESULT 2026-09-09: fails while Nova
# owns the GPU: "Can't probe 0000:01:00.0", "PCI init failure", 0-byte strap.bin.
# Same unbind dance as the driver force-test would fix it, but Phase B does not
# need the strap — treat as OPTIONAL, skip unless curious.)
/home/user/envytools/nvbios/nvbios -s strap.bin GA106.pci.rom > ga106-s.txt 2>ga106-s.err; echo "exit $status"
# Runtime ext-cap read (current card — expect cap 0x15 at 0xBB0, sizes 64/128/256MB):
sudo setpci -s 01:00.0 0xBB0.L 2>/dev/null; echo "cap-header $status"
sudo xxd -s 0 -l 256 /sys/bus/pci/devices/0000:01:00.0/config | head -20
```

## Phase D — hybrid assembly (ONLY after Phase B names the transplant set)

Rules:
1. Direction: `234583.pci.rom` base (ReBAR-era init/GOP) + YOUR DCB, GPIO,
   EXTDEV, `M` 12GB training, power/fan tables. Never the reverse (your base
   lacks the ReBAR init you are trying to gain).
2. Splice whole tables at documented boundaries (BIT token offsets), never
   mid-instruction byte patches.
3. Repair checksums: each PCI image's 8-bit sum over its length must be `0x00`
   (adjust the image checksum byte); NVGI IFR header 32-bit fields/sizes must
   stay consistent (edit content bytes only, never lengths/partition layout).
4. Re-embed the hybrid PCI image pair at the SAME file offsets
   (`0x9400`, same lengths) into a copy of `GA106.rom` — flash size stays
   999,424 B. Name it `hybrid-12gb-rebar.rom`. Keep `GA106.rom` pristine.
5. Validate offline: re-run carve + nvbios (INFO/DCB/GPIO must read as YOURS,
   version/GOP as 234583's), re-verify BIT checksum (`sum 00`), confirm
   `md5sum` differs from both parents (it must).

## Phase E — flash, verify, roll back (iGPU display staged FIRST)

Preconditions (all mandatory, CH341A on the bench but unused):
- `backup1.rom` verified (`md5 999de8af…`) on two media. Integrated graphics enabled
  + motherboard HDMI tested as recovery display. Cold-boot access to BIOS.
  Short-test discipline: fan/temps watched (GPIO transplant risk), PSU
  reachable, 5-minute no-POST = power off, re-flash backup blind or via iGPU.

```fish
# OMGVflash ONLY (nvflashk cannot flash modified images — Falcon rejects them):
# 1. Blind-recovery USB first: FAT32 stick with OMGVflash + backup1.rom +
#    a script/one-liner that flashes backup1.rom with zero prompts needed.
# 2. Flash hybrid (expect BoardID/subsys bypass prompts — answer deliberately):
#    sudo ./omgvflash -6 hybrid-12gb-rebar.rom
# 3. Cold boot (PSU off). Display via iGPU if dGPU stays dark.
# 4. WIN = lspci BAR1 lists 8/16GB + nvidia-smi BAR1 Total 16384 MiB +
#    GPU-Z Above4G Yes / ReBAR BIOS Yes / BAR1 16384MB + 12GB FB intact.
#    PARTIAL = large BAR but 6GB FB (M transplant failed — back to Phase D).
#    FAIL = no POST / Code 43 / artifacts → blind-restore backup1.rom at once.
```

Post here after Phase B (`nvinit-deltas.md` + answers to: which routine walks
ext config? where does `0x15` get tested? what sets the size list?) and after
any Phase E outcome (win or fail) — the transplant set gets refined from
evidence, never guessed twice the same way.
