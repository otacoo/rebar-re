#!/usr/bin/env fish
# hybrid-run.fish — master runner, hybrid path start to finish (ANALYSIS ONLY)
# Run:  cd /home/user/Downloads/Specs/rebar
#       fish hybrid-run.fish
# Covers Hybrid_NVINIT_Procedure.md Phases A-C + evidence pack. It NEVER flashes:
# no omgvflash/nvflash write flags exist in this file. Any --flash argument is
# refused outright — flashing happens only on your express confirmation, by hand.
# Needs sudo password for: pacman installs, lspci -vv, dmesg, nvagetbios.

if contains -- --flash $argv
    echo "REFUSED: this script never flashes. Flashing needs your express confirmation, executed by hand per Hybrid_NVINIT_Procedure.md Phase E."
    exit 1
end

cd (dirname (status filename))
echo "== dir: "(pwd)

echo "== 0. inputs present (hashes must match the known-good values)"
ls -l GA106.rom 234583.rom backup1.rom
md5sum GA106.rom 234583.rom backup1.rom
# expect 234583 b85cc1c24d1deefb41ed7cfb6c0e4bb8, GA106/backup1 999de8afd6548704d8fa3e07b18ae10c
if test -d /sys/firmware/efi; echo UEFI-OK; else; echo LEGACY-BOOT-WRONG; end
lspci -D -nn | grep -i nvidia
lspci -k -s 01:00.0

echo "== 1. hardware mask dumps (needs sudo)"
set DEV 0000:01:00.0; set PCIS 01:00.0
sudo lspci -vv -s $PCIS | grep -i -A12 -E "resizable|BAR" | tee lspci-bar.txt
sudo lspci -vv -s $PCIS | tee lspci-0100-full.txt
sudo lspci -vv -s 01:00.1 | tee -a lspci-0100-full.txt
sudo dmesg | grep -i -E "pci 0000:01:00|bar|rebar|above" | tee dmesg-bar.txt
cat /sys/bus/pci/devices/$DEV/resource | tee sysfs-resource.txt
for f in /sys/bus/pci/devices/$DEV/resource*_resize; echo "== $f"; cat "$f"; end | tee resize-bitmaps.txt
python3 -c 'import os; p="/sys/bus/pci/devices/0000:01:00.0/resource1_resize"; v=int(open(p).read().strip(),16); print("bitmap",hex(v)); [print(f" bit{b}: {2**(b+20)/2**20:g}MB") for b in range(20) if v>>b & 1]'
if command -q nvidia-smi; nvidia-smi -q -d MEMORY 2>/dev/null | grep -A4 BAR1; else; echo "(no nvidia-smi here)"; end

echo "== 2. carve PCI option ROMs (quote-free dd)"
dd if=GA106.rom of=GA106.pci.rom bs=512 skip=74 count=306 status=none
dd if=234583.rom of=234583.pci.rom bs=512 skip=74 count=309 status=none
ls -l *.pci.rom
# expect GA106.pci.rom 156672 B, 234583.pci.rom 158208 B

echo "== 3. tooling (install only, no driver changes)"
sudo pacman -Syu --needed --noconfirm git base-devel cmake flex bison libpciaccess libx11 libxext libxml2 libvdpau python cython pciutils binutils ghidra
if not test -d /home/user/envytools
    git clone https://github.com/envytools/envytools.git /home/user/envytools
end
set NVBIOS /home/user/envytools/nvbios/nvbios
if not test -x $NVBIOS
    cd /home/user/envytools
    cmake .
    make -j(nproc)
    cd /home/user/Downloads/Specs/rebar
end

echo "== 4. nvbios full decode + validate + diff"
$NVBIOS GA106.pci.rom > ga106.txt 2> ga106.err; echo "ga106 exit $status"; wc -l ga106.txt
$NVBIOS 234583.pci.rom > 234583.txt 2> 234583.err; echo "234583 exit $status"; wc -l 234583.txt
if head -8 ga106.txt | grep -q "0x10de:0x0000"; echo "PARSE OK: subsystem 10de:0000"; else; echo "PARSE SUSPECT: see ga106.err"; end
diff -u ga106.txt 234583.txt | tee nvbios-diff.txt | head -200; wc -l nvbios-diff.txt

echo "== 5. textual x86 diff + PCI-access hunt (map for Ghidra)"
objdump -b binary -m i8086 --adjust-vma=0xC0000 -D GA106.pci.rom > ga106.asm
objdump -b binary -m i8086 --adjust-vma=0xC0000 -D 234583.pci.rom > x.asm
wc -l ga106.asm x.asm
diff -u ga106.asm x.asm | tee asm-diff.txt | head -100; wc -l asm-diff.txt
grep -n -i -E "0xcf8|0xcfc" ga106.asm | head -20 | tee cf8-hits.txt
grep -n "BA F8 0C\|BA FC 0C" ga106.asm | head -20 | tee -a cf8-hits.txt

echo "== 6. strap-assisted decode attempt (read-only, best effort)"
sudo /home/user/envytools/nva/nvagetbios -s > strap.bin 2>strap.err; echo "strap exit $status"
if test -s strap.bin
    xxd strap.bin | head -5
    $NVBIOS -s strap.bin GA106.pci.rom > ga106-s.txt 2>ga106-s.err; echo "strap-decode exit $status"
else
    echo "(strap unreadable here — Ghidra path in §7 does not need it)"
end

echo "== 7. runtime ext-cap baseline (read-only)"
sudo setpci -s 01:00.0 0xBB0.L 2>/dev/null; echo "cap-header(raw): see above"
sudo xxd -s 0 -l 256 /sys/bus/pci/devices/0000:01:00.0/config 2>/dev/null | head -20

echo "== 8. forensics + pack"
md5sum *.rom; sha256sum *.rom
cmp -l GA106.rom 234583.rom | wc -l
tar czf rebar-evidence-(date +%Y%m%d-%H%M).tgz lspci-bar.txt lspci-0100-full.txt dmesg-bar.txt sysfs-resource.txt resize-bitmaps.txt ga106.txt 234583.txt nvbios-diff.txt ga106.asm x.asm asm-diff.txt cf8-hits.txt small-diff-contexts.txt 2>/dev/null
ls -l
echo "DONE. Manual remainder per Hybrid_NVINIT_Procedure.md:"
echo "  B: Ghidra GUI (x86 16-bit Real Mode, base 0xC0000, entry 0xC0003) + Version Tracking;"
echo "     prime target rel 0x19FE (see small-diff-contexts.txt); record nvinit-deltas.md."
echo "  D/E: hybrid assembly + OMGVflash — HAND-ONLY, on your express confirmation."
echo "This script contains zero flash commands by design."
