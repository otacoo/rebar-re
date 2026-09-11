#!/usr/bin/env fish
# collect-evidence.fish — full read-only ReBAR evidence collection (GA106 / 2520)
# Run from anywhere:  fish /home/user/Downloads/Specs/rebar/collect-evidence.fish
# Or:  cd /home/user/Downloads/Specs/rebar; and fish collect-evidence.fish
# Optional flag:  --no-build   (skip envytools build, parse only if binary exists)
# Read-only: collects dumps, carves PCI ROMs, parses with nvbios, diffs, packs tarball.
# It does NOT unload drivers, touch modprobe, or flash anything.

cd (dirname (status filename))
echo "== working dir: "(pwd)

echo "== 0. files present"
ls -l GA106.rom 234583.rom
md5sum GA106.rom 234583.rom backup1.rom
# expect 234583 b85cc1c24d1deefb41ed7cfb6c0e4bb8, GA106/backup1 999de8afd6548704d8fa3e07b18ae10c
if test -d /sys/firmware/efi; echo UEFI-OK; else; echo LEGACY-BOOT-WRONG; end
lspci -D -nn | grep -i nvidia
cat /proc/cmdline; uname -r
lspci -k -s 01:00.0

echo "== 1. hardware mask (needs sudo)"
set DEV 0000:01:00.0; set PCIS 01:00.0
sudo lspci -vv -s $PCIS | grep -i -A12 -E "resizable|BAR" | tee lspci-bar.txt
sudo lspci -vv -s $PCIS | tee lspci-0100-full.txt
sudo lspci -vv -s 01:00.1 | tee -a lspci-0100-full.txt
sudo lspci -t -v | tee lspci-tree.txt
sudo dmesg | grep -i -E "pci 0000:01:00|bar|rebar|above" | tee dmesg-bar.txt
cat /sys/bus/pci/devices/$DEV/resource | tee sysfs-resource.txt
cat /sys/bus/pci/devices/$DEV/vendor /sys/bus/pci/devices/$DEV/device /sys/bus/pci/devices/$DEV/subsystem_vendor /sys/bus/pci/devices/$DEV/subsystem_device
for f in /sys/bus/pci/devices/$DEV/resource*_resize; echo "== $f"; cat "$f"; end | tee resize-bitmaps.txt
python3 -c 'import os; p="/sys/bus/pci/devices/0000:01:00.0/resource1_resize"; v=int(open(p).read().strip(),16); print("bitmap",hex(v)); [print(f" bit{b}: {2**(b+20)/2**20:g}MB") for b in range(20) if v>>b & 1]'
if command -q nvidia-smi; nvidia-smi -q -d MEMORY 2>/dev/null | grep -A4 BAR1; else; echo "(no nvidia-smi here)"; end

echo "== 2. carve PCI option ROMs out of the flash dumps"
dd if=GA106.rom of=GA106.pci.rom bs=512 skip=74 count=306 status=none
dd if=234583.rom of=234583.pci.rom bs=512 skip=74 count=309 status=none
ls -l *.pci.rom
# expect GA106.pci.rom 156672 B, 234583.pci.rom 158208 B

echo "== 3. envytools nvbios"
set NVBIOS /home/user/envytools/nvbios/nvbios
if not test -x $NVBIOS
    if contains -- --no-build $argv
        echo "(--no-build: skipping envytools build; parse step skipped)"
    else
        sudo pacman -Syu --needed --noconfirm git base-devel cmake flex bison libpciaccess libx11 libxext libxml2 libvdpau python cython pciutils
        if not test -d /home/user/envytools
            git clone https://github.com/envytools/envytools.git /home/user/envytools
        end
        cd /home/user/envytools
        cmake .
        make -j(nproc)
        cd /home/user/Downloads/Specs/rebar
    end
end
if test -x $NVBIOS
    $NVBIOS GA106.pci.rom > ga106.txt 2> ga106.err; echo "ga106 exit $status"; wc -l ga106.txt
    $NVBIOS 234583.pci.rom > 234583.txt 2> 234583.err; echo "234583 exit $status"; wc -l 234583.txt
    if head -8 ga106.txt | grep -q "0x10de:0x0000"; echo "PARSE OK: subsystem 10de:0000"; else; echo "PARSE SUSPECT: see ga106.err"; end
    diff -u ga106.txt 234583.txt | tee nvbios-diff.txt | head -200; wc -l nvbios-diff.txt
    # NOTE: no per-mask (-p) loop — this nvbios build ignores -p (every mask
    # file came out byte-identical to the full decode) and knows no mask named
    # VBIT. The full-decode diff is the artifact that matters.
else
    echo "(nvbios binary still missing — rerun without --no-build, or build it manually)"
end

echo "== 4. no-build forensics"
md5sum *.rom; sha256sum *.rom
strings -n 8 GA106.rom | grep -i -E "version|board|E4735|SKU" | head
strings -n 8 234583.rom | grep -i -E "version|board|E4735|SKU" | head
cmp -l GA106.rom 234583.rom | head -40
cmp -l GA106.rom 234583.rom | wc -l
python3 -c 'd=open("GA106.rom","rb").read();print(len(d),d[0x9400:0x9402].hex(),d[0x95B0:0x95B4])'

echo "== 5. pack tarball"
tar czf rebar-evidence-(date +%Y%m%d-%H%M).tgz lspci-bar.txt lspci-0100-full.txt lspci-tree.txt dmesg-bar.txt sysfs-resource.txt resize-bitmaps.txt ga106.txt 234583.txt nvbios-diff.txt ga106-*.txt x-*.txt 2>/dev/null
ls -l
echo "DONE. Send back: lspci BAR block + resource1_resize + nvbios-diff head (BIT/I/V/P/M)."
