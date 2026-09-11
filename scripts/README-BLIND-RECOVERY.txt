BLIND-RECOVERY USB — contents and rehearsal log
=================================================
Drive: I:\
- backup1.rom ......... factory backup, MD5 999de8afd6548704d8fa3e07b18ae10c (VERIFIED after copy)
- hybrid-12gb-rebar.rom  test image, MD5 a0bacb56fcbc5c6bddbbb82bf005073e (VERIFIED after copy)
- RESTORE-BACKUP.bat ... blind restore script (run as ADMIN from this folder)
- omgvflash.exe ........ MISSING — fetch Veii's OMGVflash v5.780 Windows build and drop it here

Rehearsal (do BEFORE any flash, WITH display working):
1. Boot Windows normally, open ADMIN cmd, cd to I:\
2. Run: omgvflash --list        -> must show 10DE:2520 adapter <- write result:
3. Run: omgvflash -b backup-rehearse.rom   -> must hash 999de8af…  <- write result:
4. Type the restore command but DO NOT press Enter on a healthy card:
   (record here every prompt omgvflash prints, and the exact answers)
   Prompt 1: _________________________________ Answer: _______
   Prompt 2: _________________________________ Answer: _______
5. Blind procedure if dGPU dark: iGPU display -> admin cmd -> I: ->
   RESTORE-BACKUP -> answers as above -> WAIT for return to prompt ->
   PSU off/on cold boot -> display back?

Rehearsal completed on (date): ___________  Result: ___________
