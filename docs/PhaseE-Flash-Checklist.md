# Phase E flash checklist — run by hand AFTER reboot (opencode cannot do this part)

No-sudo, no-reboot-surviving agent can flash for you: OMGVflash needs root +
deliberate answers to its bypass prompts. Follow in order, stop at any surprise.

## 0. Get OMGVflash (Linux) — agent could not (bot-walled forum, no legit mirror)

- In your browser open Veii's thread:
  `https://www.techpowerup.com/forums/threads/omg-vflash-fully-patched-nvflash-from-x-to-ada-lovelace-v5-780.312601/`
  (pass the human check, download the **Linux** build, v5.780).
- Why this one: stock nvflash **rejects modified images on Ampere (Falcon)**.
  OMGVflash's usermod path flashes them if 8-bit + 32-bit checksums are right
  (ours: 8-bit repaired, NVGI/IFR untouched). TechPowerUp hand-inspected it.
- Place it next to the ROMs and verifySnippet (no root needed):
```fish
cd /home/user/Downloads/Specs/rebar
chmod +x omgvflash
./omgvflash --version
md5sum backup1.rom hybrid-12gb-rebar.rom
# expect backup1 999de8afd6548704d8fa3e07b18ae10c, hybrid a0bacb56fcbc5c6bddbbb82bf005073e
```

## 1. Preconditions (all mandatory before the flash command)

- [ ] iGPU enabled + motherboard HDMI tested as working display.
- [ ] `backup1.rom` (`999de8af…`) on **two** media (disk + USB).
- [ ] Blind-recovery USB: FAT32 stick with OMGVflash + `backup1.rom` + a
      zero-prompt restore one-liner rehearsed.
- [ ] Cold-boot access to BIOS. PSU reachable. Fan/temps watch planned.
- [ ] 5-minute no-POST rule agreed: power off, blind-restore backup.

## 2. Boot for flashing (display via iGPU/motherboard HDMI)

```fish
cd /home/user/Downloads/Specs/rebar
sudo ./omgvflash --list
# lists 10de:2520? go to §3. empty? stop the display manager first, then retry:
# sudo systemctl stop sddm   # (gdm/lightdm if yours differs); switch to TTY
# sudo ./omgvflash --list
# Safety re-backup under the flasher itself + compare:
sudo ./omgvflash -b backup-omgv-(date +%Y%m%d).rom
md5sum backup-omgv-*.rom backup1.rom
# backup-omgv MUST equal 999de8af… — if not, STOP (wrong adapter selected).
```

## 3. Flash (answer BoardID/subsys bypass prompts deliberately)

```fish
sudo ./omgvflash -6 hybrid-12gb-rebar.rom
# do NOT walk away; read every prompt. Any error: screenshot/log it, do NOT reboot yet.
```

## 4. Cold boot + verdict (PSU fully off, then on; display via iGPU if dGPU dark)

```fish
lspci -D -nn | grep -i nvidia
sudo lspci -vv -s 01:00.0 | grep -i -A12 -E "resizable|BAR"
cat /sys/bus/pci/devices/0000:01:00.0/resource1_resize
nvidia-smi -q -d MEMORY | grep -A4 BAR1
nvidia-smi -q -d MEMORY | grep -i -E "total|fb"
```
- **WIN** = BAR1 lists 8/16 GB + `nvidia-smi` BAR1 Total 16384 MiB + 12 GB FB
  intact (+ GPU-Z Above4G/ReBAR Yes if you check from Windows).
- **PARTIAL** = large BAR but 6 GB FB → M transplant failed → report back.
- **FAIL** = no POST / Code 43 / artifacts → blind-restore `backup1.rom` at once,
  then report back.

## 5. Report back to opencode (resume this session after reboot)

Post: flash log output, the §4 blocks, and WIN/PARTIAL/FAIL. The transplant set
gets refined from evidence — and if OMGVflash refuses the image, its exact
refusal text is the most valuable datum.

## 6. Windows campaign log (Sep 2026) — SUPERSEDES §0-§3 for this machine

Workspace moved to `E:\rebar-re` (old `D:\…Setup` path dead). Hashes
re-verified after move: hybrid `a0bacb56…`, backup `999de8af…`, OMGVflash
(`OMGVflash.exe`, 18,119,720 B) SHA256 `befbf60c…` — both copies identical.
Mode: MANUAL — owner runs admin-terminal commands one by one, agent verifies.
Display runs on the dGPU (1920×1080, driver 591.59/591.74); AMD iGPU reports
ConfigManagerErrorCode 32 (disabled in Windows) — motherboard-HDMI recovery
NOT currently functional, blind USB (`I:\`, staged with both ROMs +
`RESTORE-BACKUP.bat`, hashes verified) is the recovery path.

Attempt log, OMGVflash 5.780.0, `-6 hybrid-12gb-rebar.rom`, all identical:
YES accepted → Current/Replace shown correctly → `y` → `Nothing changed!` +
`PROGRAMMING ERROR: Reading EEPROM status register failed / Code:2 /
Falcon In HALT or STOP state`. EEPROM untouched every time (driver alive,
`--list` clean after). States tried: driver+dGPU display, Safe Mode, DDU +
cold boot with no driver, protectoff-first, P8-awake + protectoff-first.
`--protectoff` reports complete. Reads (`--list`, `-b` → hash-verified
backup) work in all states — only the Falcon-mediated WRITE fails.
Piped-input pair proved stdin fine (wrong key → clean abort + match table,
no Falcon error; `y` → Falcon error). `--help` captured: new read-only flags
`--check`, `--compare`, `--verify`/`--verify --ifronly`, `--display`,
`--buildinfo`. Ruling: OMGVflash=CLOSED binary (no source to mod); nvflashk
(notfromstatefarm, OPEN source, ID-bypass only, no cert bypass) is the
moddable one. nvflashk README: success flow shows `Reading EEPROM` after `y`
(we never get there); documented refusal is `ERROR: Invalid firmware image
detected`; "Not yet tested: unsigned/modified BIOSes" — our exact territory.
- `--compare backup1.rom`: Legacy BIOS Pass + UEFI Pass; mismatches ONLY in
  InfoROM-Dynamic (RMA log) + Unallocated Space — both benign/live-data.
  BACKUP IS GOOD. Bonus: file effective `0xEAC00` vs adapter ROM space
  `0x1F6C00` (~2 MB chip; dump covers firmware, rest empty). `--verify
  hybrid` error = content mismatch, NOT a signature verdict (uninformative).
  `--buildinfo`: base codebase Sep 2015.
- PIVOTAL: this card RUNS a modified 12 GB VBIOS today with a loaded production
  driver (no Code 43) — so boot-time signature enforcement is a non-issue for
  legacy-area mods. The entire battle is the WRITE path. If any tool writes
  the hybrid, it will almost certainly boot.
- CORRECTION (verified via GitHub API): nvflashk repo contains README ONLY —
  no source. "Moddable one" claim RETRACTED; both flashers are closed
  binaries. Source-mod path is dead; remaining software path is binary-patch
  (hard) or making an image pass validation as-is.
- PROBE SERIES (all OMGVflash `-6`, all abort identically — Falcon HALT):
  R1 = backup + ~20 version-field bytes → ABORT. R2 = hybrid minus version
  changes ( ASCII/INFO reverted; also revealed `Replace with` follows the
  B-token) → ABORT. R3 = R2 + GA106 B-token (every mappable version dimension
  reads 94.06.01.27.01-era; transplants intact) → ABORT.
  VERDICT: any-change-trips. Version-identity, version-consistency, and
  table-content theories all dead. Only whole-image integrity (or
  exact-match-allowlist) fits: backup writes; R1/R2/R3/hybrid abort. DO NOT
  build new hybrid variants — no content arrangement can pass; each probe
  costs a session for zero information.
- OPEN: nvflashk `-6 backup1.rom` write probe (standard-path viability; staged
  at `I:\nvflashk.exe`, hashes match). If it WRITES identical content → a
  software write path exists outside OMGVflash → reassess (binary-patch or
  GSP-disable retry). If it refuses/fails → all software paths exhausted →
  CH341A endgame (deterministic: full 2 MB chip read → write → verify; boot
  already proven safe-class).
- Patched-tool backup-write LANDED CLEAN (verified post-hoc): restore
  read-back vs backup1 differs ONLY in log/journal areas — RMA record grew
  212→276 B at `0x4120` (second flash event appended), same 21 B counter
  record at `0xC1088`, known tail-drift blocks. Zero diffs in any code/table/
  PCI-image span. I.e. the patch never corrupted the write path, and the R3
  region behaves like flash-event journaling (grows per flash, stable between).
- Patched-tool backup-write LANDED CLEAN (verified post-hoc): restore
  read-back vs backup1 differs ONLY in log/journal areas — RMA record grew
  212→276 B at `0x4120` (second flash event appended), same 21 B counter
  record at `0xC1088`, known tail-drift blocks. Zero diffs in any code/table/
  PCI-image span. I.e. the patch never corrupted the write path, and the R3
  region behaves like flash-event journaling (grows per flash, stable between).
- CAMPAIGN CLOSED by owner decision (no failure — deliberate stop). Final
  chip state = backup bytes + routine log growth = known-POST-safe. Reboot
  approved any time. Shelved, not dead: CH341A full-chip job, Veii thread
  post, GSP-disable retry — all scoped in this log if ever resumed.
- REOPENED as CH341A hardware path. Chip confirmed IS25WP016 (SOIC-8,
  photo-verified, 1.8 V adapter owned and inline). dumpA/dumpB agree except
  4 single-bit bytes (marginal-read noise class); [0,~0x2800) zeros in all
  reads classified as power-settling artifact (IS25WP016 has no read-lock;
  GPU boots, so true content = NVGI lineage). Built `hybrid-full-2mb.bin`
  (`efeebcc0…` = hybrid lower + `FF` upper) and `factory-full-2mb.bin`
  (`9653c5c9…` = proven-boot bytes everywhere; correct rollback image).
- NeoProgrammer session: read OK → erase OK (3 s) → erasure-control
  (blank check) OK → user-hit Verify on the BLANK chip vs image → expected
  mismatch at 0x00000000 (Device `0xFF` vs Buffer `0x4E`), NOT a failure.
- Program hybrid-full: Success (13 s) → tool Verify: Success → independent
  read-back `verify-ch341a.bin`: MD5 `1901ac26…`, SHA256 `efeebcc0…` —
  BYTE-EXACT vs staged image. Chip holds the hybrid, proven. Proceed to
  reassemble + boot verdict.
- BOOT VERDICT: NO POST on hybrid-full. Card dark, board not completing POST
  with dGPU primary (details: owner reflowing to factory now). Prime suspect
  for post-mortem: donor init + GA106 TRAIN/PATTERN tables (`@0xE33B/0xE3AC`,
  v0-opaque, ours) — memory training runs before display; a shape mismatch
  there hangs POST silently. Alternative: EFI/legacy handoff (GA106 EFI +
  donor legacy) or VOLT path. Rollback in progress via CH341A +
  `factory-full-2mb.bin` (verify-exact discipline).
- ESCALATION: whole machine won't POST with the hybrid card seated even via
  iGPU fallback + motherboard monitor — dGPU hangs early POST (enumeration /
  option-ROM/GOP stage), taking the board down with it. Recovery = physical
  removal (board untouched, nothing else flashed). If board still won't POST
  card-less, CMOS clear. Post-mortem deferred until machine is alive again.
- RECOVERED: factory-full reprogrammed via CH341A (verify-exact discipline),
  card reinstalled, machine POSTs, dGPU driving display, all healthy.
  Final state = factory bytes + routine logs. Campaign ends with card intact,
  all artifacts + backups preserved (disk + USB + full-chip dumps).
- CH341A Q&A (owner): YES it will flash correctly — hardware SPI bypasses
  every software gate (no Falcon, no validation, no driver); bytes land
  deterministically and read-back verification proves it. AND YES, backup can
  always be reflashed the same way (verify-after-write each time). Caveats:
  (1) identify the SOIC-8 chip, use the 1.8 V adapter, NEVER 3.3 V on a
  1.8 V part; (2) full-chip (2 MB) read FIRST — our 999 KB dump is firmware-
  complete but not chip-complete; (3) write hybrid bytes at chip offset 0
  while preserving the upper ~1 MB (build hybrid-full-2 MB = hybrid lower +
  original upper; agent to construct after full-chip dump); (4) PC off +
  PSU unplugged, careful clip seating (contact quality is the #1 failure
  mode — reseat until verify passes); (5) POST behavior of the hybrid itself
  remains the experiment (DCB/display, 12 GB training, fan/power all ours by
  design; BAR1 readout decides WIN/PARTIAL). Only bricking vector left is
  PHYSICAL (wrong voltage/shorts) — fully avoidable by procedure.
- BINARY PATCH BUILT (agent, 2026-09-09): `I:\nvflashk-patched.exe`
  (MD5 `d249e61d…`, 19,829,760 B, staged + hash-verified). Method: all 7
  `test/je`-skip sites guarding `Invalid firmware image` error reports
  flipped to unconditional `jmp` to the SAME normal-flow targets
  (5× short `74→EB`, 2× near `0F84→E9+90`, 14 B total in 19.8 MB, nothing
  else touched; PE parses; each site re-disassembled post-patch). Skipped
  2 message-selector sites (patching those would only garble text).
  PROTOCOL (strict order): (1) patched `--version`/`--list` must work;
  (2) patched `-6 backup1.rom` must WRITE identical content, then read back
  via OMGVflash `-b` and compare `999de8af…` — proves patch didn't break the
  write path; (3) ONLY then patched `-6 hybrid` → POST/display/12 GB/BAR1
  checks on success. Patched tool NEVER for reads/compares (originals only).
  Residual risk if it writes garbage despite protocol: blind-restore USB.
- FULL `--help` captured: new avenues — (1) `gpumode` offers
  `physical_display_enabled_256MB_bar1` AND `physical_display_enabled_8GB_bar1`
  → possible 8 GB BAR1 with NO VBIOS flash (display preserved by name);
  try `--listgpumodes` then `--gpumode physical_display_enabled_8GB_bar1`
  (reversible, needs reboot to verify); (2) `--ignorememintegrity` combo retry
  with `-6 hybrid` (long shot); (3) USER_FW_MOD license flow exists
  (`--licreq`/`--wrhlk`/`--license`) but needs NVIDIA's signature — dead end
  in practice; (4) `romout` (dry-run redirect), `--verify --ifronly`,
  `--display`/`--offset` reads available as diagnostics.
- `--listgpumodes` result: `GPU Mode: N/A` — CLOSED. No modes exposed on this
  GeForce; no 8 GB switch available. Remaining: nvflashk backup-write probe,
  `--ignorememintegrity` combo, Veii thread, 531.79-INF-mod, CH341A endgame.
- nvflashk `-6 backup1.rom`: WROTE 100% + reboot message. Standard path is
  FULLY functional on this board (identical content, no state change, no
  reboot needed). Combined with OMGVflash's identical-content success, ALL
  software write paths work — every failure is image-validation of modified
  content, in two flavors: OMGVflash (Falcon-HALT misreport) and nvflashk
  (`Invalid firmware image`, reached AFTER `Reading EEPROM`, no Falcon error).
- OMGVflash `--ignorememintegrity -6 hybrid`: SAME Falcon abort. Not a
  memintegrity rule either.
- NEXT: nvflashk `-6 probe-R3-btoken.rom` (fully version-consistent hybrid;
  staged at `I:\`, `4875f973…` verified). If it WRITES → version-consistency
  was nvflashk's gate → reboot → POST/display/12 GB/BAR1 checks (possible
  DONE). If `Invalid firmware image` again → content-integrity in both tools
  → binary-patch nvflashk's check (JoeDirt-style; needs Ghidra/capstone work
  here) or CH341A.
