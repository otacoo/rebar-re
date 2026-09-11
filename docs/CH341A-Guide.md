# CH341A flash guide — hybrid-12gb-rebar.rom onto the custom RTX 3060 12 GB

Scope: write the verified hybrid via a hardware SPI programmer, bypassing
every software gate that blocked OMGVflash/nvflashk (whole-image integrity
checks). The programmer talks to the flash chip directly — no driver, no
Falcon, no validation. Deterministic, verifiable at each step.

Rule zero: NOTHING is written until the full-chip backup verifies twice.
The only way to brick here is physical (wrong voltage, shorts, forced
clip). Follow the order; stop at any surprise and report back.

## Inventory check (do this before touching the card)

Must have on hand:
- [ ] CH341A programmer (USB-A, black/green PCB with ZIF socket + pin headers)
- [ ] **1.8 V adapter / level shifter** (small add-on board) — Ampere SPI flash
      is 1.8 V. The bare CH341A outputs 3.3 V and can KILL a 1.8 V chip.
      If you only have the bare programmer, STOP and order the adapter.
- [ ] **SOIC-8 test clip + jumper wires** (Pomona 5250 style or equivalent).
      Without a clip the chip must be desoldered (hot-air station) — say so,
      procedure changes completely.
- [ ] Thermal paste + replacement thermal pads (see Phase 1 — measure first,
      buy before disassembly if you lack them).
- [ ] Software: **NeoProgrammer** (or AsProgrammer) on Windows; `flashrom` on
      Linux. Install before starting.
- [ ] Phone camera (macro mode), good light, tweezers, small Phillips set,
      ESD precautions (touch the grounded case often; avoid carpet).

Reply with: clip present? paste present? pads present (thicknesses)?

## Phase 1 — open the card, photograph, identify the chip (no wiring yet)

1. Shutdown → PSU switch OFF → power cable OUT → press case power button once
   (drains residual). Move monitor to motherboard HDMI (iGPU) for later.
2. Remove the card. Photograph the BACK first (stickers, serials — keep one
   photo unedited for your records).
3. Remove cooler screws (photo the screw layout; bag + label them). Gently
   separate the cooler — twist, never pry. Note EXACTLY where each thermal pad
   sits and its thickness (measure with calipers or compare to known stock;
   VRAM/VRM pads are usually 1.0–2.0 mm — wrong thickness on reassembly =
   overheating).
4. Clean old paste off the die with isopropyl + lint-free wipe. DO NOT
   repaste yet (you'll open it again if multiple flash cycles are needed —
   actually DO repaste for every test boot; keep paste handy).
5. Find the SPI flash: 8-pin chip (often SOIC-8, ~5×6 mm body), usually within
   a few cm of the GPU die, sometimes on the back. Read its top marking
   (e.g. `Winbond 25Q16JVSIG`, `MXIC MX25U1635F`, `GigaDevice GD25Q16E`…)
   and photograph it LARGE + legible, plus:
   - wide shot of the whole PCB front (chip location in context),
   - close-up of the chip + surrounding 3 cm (orientation dot/notch visible),
   - back-side overview.
6. Send the photos. I confirm from them: exact part number → voltage
   (expect 1.8 V `U`/`L` families — decides the adapter is mandatory),
   package (SOIC-8 clipable vs WSON-8 flat no-leads — **WSON kills the clip
   plan**; then we talk pogo-probe or hot-air desolder), pin-1 orientation,
   and anything sharing its SPI bus.

GATE: no wiring until chip identity + package are confirmed here.

## Phase 2 — full-chip backup (2 MB, the one that matters)

Why again when `backup1.rom` exists: that dump is 999,424 B (firmware
region). The chip is ~2 MB (`0x1F6C00` space per `--compare`). The upper
megabyte is unmapped territory — dump it before touching anything.

1. PC remains OFF + UNPLUGGED for all programmer work. Programmer gets USB
   from a SECOND machine if possible (a laptop is ideal — isolates power
   domains); otherwise this PC while fully off is acceptable.
2. Chain: CH341A → 1.8 V adapter → jumper wires → SOIC-8 clip → chip, pin 1
   to pin 1 (red wire convention). Seat the clip FIRMLY and square — most
   failures are mechanical contact, fixed by reseating, never by force.
3. Open NeoProgrammer → select CH341A → Detect/ID: the JEDEC ID MUST match
   the printed part number. If ID reads `FFFFFF`/`000000` → bad contact,
   reseat, retry. Do not proceed on a mismatched ID.
4. Read full chip → save as `factory-full-2mb-A.rom`. Read AGAIN →
   `factory-full-2mb-B.rom`. Hash both (`certutil -hashfile … SHA256`):
   must be IDENTICAL. If not, reseat + repeat until two consecutive reads
   agree. Copy both + hashes to two places (disk + the `I:\` stick).
5. Send me: chip part number as detected, both hashes, and the full dump
   (drop it in `Specs/rebar/` like before).
6. I verify: lower `0xF4000` region vs `backup1.rom` (expect: firmware match +
   known log drift), upper region catalogued (empty `FF` vs factory data).
   Then I construct `hybrid-full-2mb.rom` = hybrid bytes at chip offset 0 +
   YOUR original upper megabyte untouched, and hand it back with hashes.

GATE: no write until I confirm the constructed image against your dump.

## Phase 3 — write hybrid-full + verify (the actual event)

1. Same wiring, same contact discipline. In NeoProgrammer: open
   `hybrid-full-2mb.rom` (the file I hand back — NOT the 999 KB hybrid),
   Erase → Blank-check → Program → **Verify**. Every step must report
   success; any failure → stop, reseat, re-verify, report.
2. Final proof without powering the card: read the chip back to
   `verify-ch341a.rom` and compare hash to `hybrid-full-2mb.rom` — must be
   IDENTICAL. If not, rewrite + re-verify until it is. A verified write is a
   correct write; there is no silent partial state.
3. Only then: remove clip, inspect pins (no bent legs, no solder bridges —
   loupe/phone macro), repaste die, pads back in measured positions, cooler
   on, card back in, monitor to the dGPU output first (our DCB!), PSU on.

## Phase 4 — boot verdict (in order, stop-and-report at each)

1. Power on, watch: POST visible? (If dark >60 s: power off — recovery below.)
2. Display + Windows: GPU-Z device/version, VRAM 12 GB?, fan spinning up
   sensibly, idle temps sane (30–45 °C desktop).
3. `nvidia-smi -q -d MEMORY` → BAR1 Total: 256 MiB (unchanged) vs
   16384 MiB (WIN). GPU-Z Advanced → PCIe Resizable BAR tab → full checklist.
4. Report WIN (16 GB BAR1) / PARTIAL (large BAR, wrong VRAM size) /
   no-POST / artifacts — each has a defined next step; PARTIAL/no-POST starts
   with the rollback below, then analysis of what the boot behavior tells us.

## Phase 5 — rollback (any bad outcome, same tools, no panic)

The backup for rollback is the verified `factory-full-2mb` image (exact
pre-op chip state), NOT the 999 KB file: same wiring → Erase → Program
`factory-full-2mb-VERIFIED.rom` → Verify → read-back hash compare →
reassemble → boot. Because the programmer doesn't need the GPU alive, this
works even for a fully non-POSTing card. This is why CH341A is deterministic
where software flashing was not.

## Standing rules (all phases)

- 1.8 V adapter inline for EVERY operation. No exceptions, no "quick tests".
- PC off + unplugged whenever the clip is on the chip.
- Verify after every read and every write. Hashes decide, eyes don't.
- One variable per cycle; log every hash + screenshot in `Specs/rebar/`.
- Keep `backup1.rom` + `factory-full` dumps forever, two media minimum.
