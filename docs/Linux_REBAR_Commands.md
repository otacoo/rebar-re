# Linux commands — ReBAR VBIOS reverse-engineering (GA106 / 2520)

Target: Linux live USB, `CSM Disabled / Above 4G Enabled / ReBAR Auto`,
GPU at `01:00.0` (`0000:01:00.0`). Launch every block from inside
`/home/user/Downloads/Specs/rebar` (it already holds `GA106.rom`,
`234583.rom`, `backup1.rom` + your dumps). envytools lives in
`/home/user/envytools`.
`sudo` is mandatory for `lspci -vv` BAR info — without it nothing prints.

Shell: these blocks are **fish** syntax. Differences from bash that matter
here: `set VAR val` instead of `VAR=val`, `$status` instead of `$?`,
`(cmd)` instead of `$(cmd)`, `for ...; end` instead of `for ...; done`,
stderr is `2>` (same as bash on this fish).

Proven so far on your Manjaro run: `BAR1 256MB, supported 64/128/256MB`,
`resource1_resize = 0x1c0`, BARs mapped above 4G (`0x7fe0000000`), driver
bound to `NovaCore` (proprietary `nvidia` refused). So the mask is hardware.

**Prefer one file over pasting?** Run `Specs/rebar/collect-evidence.fish` —
it executes §0+§1+carve+§3+§4+§5 below unattended (read-only; no driver
unloads, no flashing):
```fish
cd /home/user/Downloads/Specs/rebar
chmod +x collect-evidence.fish
fish collect-evidence.fish
# out of time / no network?  fish collect-evidence.fish --no-build
```

## 0. CachyOS boot + confirm (in rebar/)

```fish
ls -l GA106.rom 234583.rom
md5sum GA106.rom 234583.rom backup1.rom
# expect 234583 b85cc1c24d1deefb41ed7cfb6c0e4bb8, GA106/backup1 999de8afd6548704d8fa3e07b18ae10c
if test -d /sys/firmware/efi; echo UEFI-OK; else; echo LEGACY-BOOT-WRONG; end
lspci -D -nn | grep -i nvidia
# expect 0000:01:00.0 VGA [10de:2520] + 0000:01:00.1 Audio [10de:228e]
cat /proc/cmdline; uname -r
lspci -k -s 01:00.0   # which driver owns it: nova_core / nouveau / nvidia?
```

## 1. Hardware mask proof (no driver needed — the key test)

```fish
set DEV 0000:01:00.0; set PCIS 01:00.0
sudo lspci -vv -s $PCIS | grep -i -A12 -E "resizable|BAR" | tee lspci-bar.txt
sudo lspci -vv -s $PCIS | tee lspci-0100-full.txt
sudo lspci -vv -s 01:00.1 | tee -a lspci-0100-full.txt
sudo lspci -t -v | tee lspci-tree.txt
sudo dmesg | grep -i -E "pci 0000:01:00|bar|rebar|above" | tee dmesg-bar.txt
cat /sys/bus/pci/devices/$DEV/resource | tee sysfs-resource.txt
cat /sys/bus/pci/devices/$DEV/vendor /sys/bus/pci/devices/$DEV/device /sys/bus/pci/devices/$DEV/subsystem_vendor /sys/bus/pci/devices/$DEV/subsystem_device
for f in /sys/bus/pci/devices/$DEV/resource*_resize; echo "== $f"; cat "$f"; end | tee resize-bitmaps.txt
# YOUR mask: resource1_resize = 00000000000001c0 = bits 6,7,8 = 64/128/256MB.
python3 -c 'import os; p="/sys/bus/pci/devices/0000:01:00.0/resource1_resize"; v=int(open(p).read().strip(),16); print("bitmap",hex(v)); [print(f" bit{b}: {2**(b+20)/2**20:g}MB") for b in range(20) if v>>b & 1]'
```

`/proc/iomem` is zeroed on hardened kernels — use `lspci` + `sysfs resource`
above instead (yours already shows BAR1 at `0x7fe0000000`, i.e. Above-4G works,
size stays 256MB).

## 2. Proprietary-driver force test (CachyOS/Arch specifics)

Your Manjaro run failed here for a known reason: GPU was already bound to
`NovaCore`, so `nvidia` refused (`already bound to NovaCore`, repeated in
dmesg). Nouveau/Nova must be out first. On CachyOS:

```fish
lspci -k -s 01:00.0
lsmod | grep -i -E "^nvidia|^nouveau|^nova"
# One-shot (lost on reboot, good for live USB): blacklist + unload, then load nvidia with flag
echo "blacklist nouveau" | sudo tee /etc/modprobe.d/blacklist-nouveau.conf
echo "blacklist nova_core" | sudo tee /etc/modprobe.d/blacklist-nova.conf
sudo modprobe -r nvidia_drm nvidia_modeset nvidia_uvm nvidia 2>/dev/null
sudo modprobe -r nova_core nouveau 2>/dev/null
sudo modprobe nvidia NVreg_EnableResizableBar=1
sudo dmesg | grep -i -E "rebar|resiz|bar1|NVRM|nvidia" | tail -20
sudo lspci -vv -s 01:00.0 | grep -i -A12 -E "resizable|BAR"
nvidia-smi -q -d MEMORY 2>/dev/null | grep -A4 BAR1
# (no output above = driver not bound — expected if Nova still holds the GPU)
```

Persistent (installed CachyOS only, not live):

```fish
echo "options nvidia NVreg_EnableResizableBar=1" | sudo tee /etc/modprobe.d/nvidia-rebar.conf
# CachyOS/Arch initramfs rebuild:
if command -q mkinitcpio; sudo mkinitcpio -P; else; sudo dracut -f; end
# Full cold boot (power off + drain), then re-run §1.
# To keep Nova off persistently add kernel param: modprobe.blacklist=nova_core,nouveau
# (CachyOS boot manager → kernel options), then reboot.
```

Expectation: mask stays `0x1c0` / `256MB max` even with the flag — that closes
the loop (hardware ceiling, not driver policy). If it ever grows, stop and report.

## 3. envytools nvbios on CachyOS/Arch (needs newer userspace — this is why old live failed)

```fish
sudo pacman -Syu --needed --noconfirm git base-devel cmake flex bison libpciaccess libx11 libxext libxml2 libvdpau python cython pciutils
git clone https://github.com/envytools/envytools.git /home/user/envytools
cd /home/user/envytools
cmake .
make -j(nproc)
cd /home/user/Downloads/Specs/rebar
ls -l  # Linux is case-sensitive: input is GA106.rom (uppercase), NOT ga106.rom.
# Your empty ga106.txt + "fopen: No such file" came from a lowercase input name.
# CARVE FIRST: both .rom files are full flash dumps with a 0x9400-byte NVGI
# wrapper. nvbios expects a PCI option ROM (55AA start) — fed the raw dump it
# misparses everything (symptom: "0 valid parts", "Couldn't read part 0",
# garbage Subsystem id like 0x04ad:0xc443). Carve the PCI images out.
# dd version (no quotes at all — fish-proof; offsets: base 0x9400 = skip 74,
# GA106 len 156672 = count 306, 234583 len 158208 = count 309, bs 512):
dd if=GA106.rom of=GA106.pci.rom bs=512 skip=74 count=306 status=none
dd if=234583.rom of=234583.pci.rom bs=512 skip=74 count=309 status=none
ls -l *.pci.rom  # expect GA106.pci.rom 156672 B, 234583.pci.rom 158208 B
# python alternative (single quotes = fully literal in fish):
# python3 -c 'd=open("GA106.rom","rb").read(); open("GA106.pci.rom","wb").write(d[0x9400:0x2F800])'
# python3 -c 'd=open("234583.rom","rb").read(); open("234583.pci.rom","wb").write(d[0x9400:0x2FE00])'
# then parse the CARVED images (note .pci.rom names):
/home/user/envytools/nvbios/nvbios GA106.pci.rom > ga106.txt 2> ga106.err; echo "exit $status"; wc -l ga106.txt
/home/user/envytools/nvbios/nvbios 234583.pci.rom > 234583.txt 2> 234583.err; echo "exit $status"; wc -l 234583.txt
# VALIDATE before trusting output - head must show:
#   "1 valid part" (or similar, NOT "0 valid parts") and "Subsystem id: 0x10de:0x0000"
head -8 ga106.txt; head -8 234583.txt
diff -u ga106.txt 234583.txt | tee nvbios-diff.txt | head -200; wc -l nvbios-diff.txt
/home/user/envytools/nvbios/nvbios -p BIT GA106.pci.rom > ga106-BIT.txt
/home/user/envytools/nvbios/nvbios -p BIT 234583.pci.rom > x-BIT.txt; diff -u ga106-BIT.txt x-BIT.txt
for m in INFO BIT_M BIT_P RAMCFG POWER GPIO DCB INIT
  /home/user/envytools/nvbios/nvbios -p $m GA106.pci.rom > ga106-$m.txt 2>/dev/null
  /home/user/envytools/nvbios/nvbios -p $m 234583.pci.rom > x-$m.txt 2>/dev/null
  if diff -q ga106-$m.txt x-$m.txt >/dev/null 2>/dev/null; echo "== $m: SAME"; else; echo "== $m: DIFFERS"; end
end
# Single init script by address (address from the diff):
# /home/user/envytools/nvbios/nvbios -i 0xXXXX GA106.pci.rom
```

No-build forensics (works everywhere, in rebar/):

```fish
md5sum *.rom; sha256sum *.rom
strings -n 8 GA106.rom | grep -i -E "version|board|E4735|SKU" | head
strings -n 8 234583.rom | grep -i -E "version|board|E4735|SKU" | head
cmp -l GA106.rom 234583.rom | head -40
cmp -l GA106.rom 234583.rom | wc -l
python3 -c 'd=open("GA106.rom","rb").read();print(len(d),d[0x9400:0x9402].hex(),d[0x95B0:0x95B4])'
```

## 4. nvflash on Linux (backup only)

```fish
chmod +x nvflash_linux 2>/dev/null
sudo ./nvflash_linux --list
# empty? stop display manager first: sudo systemctl stop gdm (or sddm/lightdm), switch TTY, retry
sudo ./nvflash_linux -b backup_linux-(date +%Y%m%d).rom
md5sum backup_linux_*.rom GA106.rom backup1.rom
```

## 5. What to send back (from rebar/)

```fish
tar czf rebar-evidence-(date +%Y%m%d-%H%M).tgz lspci-bar.txt lspci-0100-full.txt lspci-tree.txt dmesg-bar.txt sysfs-resource.txt resize-bitmaps.txt ga106.txt 234583.txt nvbios-diff.txt ga106-*.txt x-*.txt 2>/dev/null
ls -l
# Post: lspci BAR block + resource1_resize + nvbios-diff head (BIT/I/V/P/M).
```

Ubuntu note: same steps, except blocks use bash syntax, deps use
`sudo apt install -y git build-essential cmake flex bison libpciaccess-dev libx11-dev libxext-dev libxml2-dev libvdpau-dev python3-dev cython3`
and initramfs rebuild is `sudo update-initramfs -u`. You already have the §1 proof — CachyOS is only needed for §3 envytools.
