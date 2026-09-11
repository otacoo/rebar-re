@echo off
REM BLIND-RESTORE — run ONLY if the hybrid flash left the dGPU dark.
REM Rehearse WITH display first so you know the exact prompts of YOUR build.
REM Requires: omgvflash.exe in this same folder (NOT included — you must fetch it).
REM Usage (blind): boot with iGPU display, open admin cmd HERE, type RESTORE-BACKUP, Enter.
REM If a prompt appears, answer exactly as rehearsed, then WAIT for completion, then cold boot.
cd /d "%~dp0"
if not exist omgvflash.exe (
  echo MISSING omgvflash.exe — copy it next to this script first. Aborting.
  pause
  exit /b 1
)
omgvflash --list
echo.
echo === Restoring factory backup: backup1.rom (999de8af) ===
echo === If prompted, answer EXACTLY as rehearsed. Do NOT reboot mid-flash. ===
omgvflash -6 backup1.rom
echo.
echo === Done (or failed above — photograph this screen). Cold boot via PSU off/on. ===
pause
