#!/bin/bash
# Drives a KVM virtual machine to test the install medium and the installed
# system. Runs inside the long-lived "milvagoos-vm" container (see vm.ps1):
# the machine stays up between two calls. Steps, run in order:
#   newdisk          blank 40 GB disk (NVMe)
#   boot:iso         start from out/milvagoos.iso, disk attached     (BIOS)
#   boot:advanced    start the medium's advanced install console, with the serial shell
#   boot:installer   start the medium's installer screens, with the serial shell
#   boot:uefi-iso    start from the ISO with UEFI firmware
#   boot:disk        start from the disk                              (BIOS)
#   boot:uefi        start from the disk with UEFI firmware, Secure Boot off
#   boot:secure      same, Secure Boot on with Microsoft's keys; the firmware's
#                    memory is kept from one start to the next (newdisk clears it)
#   wait:SECONDS     key:QEMU_KEY (ret, tab, spc, down, meta_l-l...)   type:TEXT (a-z A-Z 0-9)
#   click:XxY        shot:NAME (-> out/shot-NAME.png)       (click:720x450, screen pixels)
#   inspect          machine off: partitions, slots and boot variables of the disk
#   card:DEVICE      the next boot: this QEMU display card in place of the plain one (virtio-vga has a 3D driver that fails)
#   cpu:MODEL        the next boot: this QEMU processor model in place of the host's (Westmere has no AVX)
#   mem:MIB smp:N    the next boot: this much memory and this many processors (4096 and 4 otherwise)
#   tpm              the next boot: with a software TPM 2.0 (swtpm), its memory kept between starts
#   usb  unusb       plug in / pull out a 64 MiB FAT USB stick (kept in the test volume)
#   debug            machine off: make the installed disk open a root shell on the
#                    serial port at its next starts (a test aid, never in the image)
#   sh               run $VM_CMD in that shell, print what comes back within $VM_WAIT s
#   sshkey           make a throwaway test key pair (kept in the test volume), print the public key
#   ssh              run $VM_CMD in the machine over SSH, as root, with that key
#   off              power the machine off
set -euo pipefail
[[ -z ${VM_CMD_FILE:-} ]] || VM_CMD=$(tr -d '\r' < "$VM_CMD_FILE")
W=1440 H=900
disk=/vm/disk.raw

mon() { echo "$1" | socat - UNIX-CONNECT:/tmp/mon > /dev/null; }
qmp() { printf '%s\n' '{"execute":"qmp_capabilities"}' "$1" | socat -t1 - UNIX-CONNECT:/tmp/qmp > /dev/null; }
btn() { qmp "{\"execute\":\"input-send-event\",\"arguments\":{\"events\":[{\"type\":\"btn\",\"data\":{\"down\":$1,\"button\":\"left\"}}]}}"; }
click() {
    qmp "{\"execute\":\"input-send-event\",\"arguments\":{\"events\":[{\"type\":\"abs\",\"data\":{\"axis\":\"x\",\"value\":$(($1 * 32767 / W))}},{\"type\":\"abs\",\"data\":{\"axis\":\"y\",\"value\":$(($2 * 32767 / H))}}]}}"
    btn true
    btn false
}
off() {
    [ -S /tmp/mon ] && mon quit 2> /dev/null || true
    sleep 1
    pkill qemu-system 2> /dev/null || true
    pkill swtpm 2> /dev/null || true
    rm -f /tmp/mon /tmp/qmp /tmp/serial /tmp/swtpm.sock
}
boot() {
    off
    args=(-enable-kvm -cpu "${CPU:-host}" -smp "${SMP:-4}" -m "${MEM:-4096}"
        -device "${CARD:-VGA,edid=on,xres=$W,yres=$H}" -vga none -display none
        -usb -device usb-tablet
        -audiodev none,id=a0 -device intel-hda -device hda-duplex,audiodev=a0
        -netdev user,id=n0,hostfwd=tcp:127.0.0.1:2222-:22 -device virtio-net-pci,netdev=n0
        -drive "file=$disk,format=raw,if=none,id=d0,cache=unsafe"
        -monitor unix:/tmp/mon,server,nowait -qmp unix:/tmp/qmp,server,nowait
        -serial unix:/tmp/serial,server,nowait -daemonize)
    # The disk is NVMe, as in a recent laptop, except for the BIOS start: this
    # emulator's BIOS only starts from SATA. Changing the bus between install
    # and start also checks that nothing depends on the disk's name.
    nvme=(-device nvme,drive=d0,serial=milvagoos,bootindex=1)
    cdrom=(-drive file=/vm/milvagoos.iso,media=cdrom,if=none,id=cd,readonly=on -device ide-cd,drive=cd,bootindex=0)
    # The volume is much faster than the Windows folder.
    [[ $1 != iso && $1 != uefi-iso && $1 != advanced && $1 != installer ]] || cp -u /out/milvagoos.iso /vm/milvagoos.iso
    case $1 in
        iso)
            args+=("${nvme[@]}" "${cdrom[@]}")
            ;;
        advanced|installer)
            # The medium's kernel started directly, with the options of its
            # "advanced install" menu entry (or of its default one, the
            # installer screens) plus a root shell on the serial port, so that
            # the test can type in that console.
            mkdir -p /mnt/iso
            mount -o loop,ro /vm/milvagoos.iso /mnt/iso
            cp /mnt/iso/live/vmlinuz /mnt/iso/live/initrd.img /vm/
            umount /mnt/iso
            if [[ $1 == advanced ]]; then entry=milvagoos.advanced; else entry=milvagoos.install; fi
            args+=("${nvme[@]}" "${cdrom[@]/,bootindex=0/}" -kernel /vm/vmlinuz -initrd /vm/initrd.img
                -append "boot=live quiet loglevel=3 $entry systemd.debug_shell=ttyS0")
            ;;
        disk)
            args+=(-device ahci,id=ahci -device ide-hd,drive=d0,bus=ahci.0,bootindex=1)
            ;;
        uefi|uefi-iso)
            cp /usr/share/OVMF/OVMF_VARS_4M.fd /vm/vars.fd
            args+=("${nvme[@]}" -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd
                -drive if=pflash,format=raw,file=/vm/vars.fd)
            [[ $1 != uefi-iso ]] || args+=("${cdrom[@]}")
            ;;
        secure)
            [[ -e /vm/vars-secure.fd ]] || cp /usr/share/OVMF/OVMF_VARS_4M.ms.fd /vm/vars-secure.fd
            args+=("${nvme[@]}" -machine q35,smm=on -global driver=cfi.pflash01,property=secure,value=on
                -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.secboot.fd
                -drive if=pflash,format=raw,file=/vm/vars-secure.fd)
            ;;
        *) echo "unknown boot source: $1" >&2; exit 2 ;;
    esac
    # A software TPM 2.0 (swtpm), its memory kept in the test volume like the
    # firmware's: what a recent laptop has soldered in.
    if [[ -n ${TPM:-} ]]; then
        mkdir -p /vm/tpm
        swtpm socket --tpm2 --tpmstate dir=/vm/tpm --ctrl type=unixio,path=/tmp/swtpm.sock --daemon
        args+=(-chardev socket,id=chrtpm,path=/tmp/swtpm.sock -tpmdev emulator,id=tpm0,chardev=chrtpm -device tpm-crb,tpmdev=tpm0)
    fi
    qemu-system-x86_64 "${args[@]}"
}
# sysdo COMMAND...: run COMMAND with the disk's system partition mounted on /mnt/sys.
sysdo() {
    start=$(sfdisk -J "$disk" | awk -F'[:,]' '/"start"/ { s = $2 } /milvagoos-sys/ { print s }')
    loop=$(losetup -f --show -o $((start * 512)) "$disk")
    mkdir -p /mnt/sys
    mount "$loop" /mnt/sys
    "$@" || true
    umount /mnt/sys
    losetup -d "$loop"
}
inspect() {
    sfdisk -l "$disk"
    sysdo sh -c 'ls -la /mnt/sys /mnt/sys/slot-*; grub-editenv /mnt/sys/boot/grub/grubenv list'
}

for s in "$@"; do
    case $s in
        newdisk) off; rm -f "$disk" /vm/vars-secure.fd; truncate -s 40G "$disk" ;;
        boot:*) boot "${s#boot:}" ;;
        wait:*) sleep "${s#wait:}" ;;
        key:*) mon "sendkey ${s#key:}" ;;
        type:*)
            text=${s#type:}
            for ((i = 0; i < ${#text}; i++)); do
                c=${text:i:1}
                case $c in   # QEMU key names, US keyboard
                    [A-Z]) c=shift-${c,,} ;;
                    .) c=dot ;; /) c=slash ;; -) c=minus ;; ,) c=comma ;; :) c=shift-semicolon ;; ' ') c=spc ;;
                esac
                mon "sendkey $c"
                sleep 0.05
            done
            ;;
        click:*) xy=${s#click:}; click "${xy%x*}" "${xy#*x}" ;;
        shot:*) mon "screendump /out/shot-${s#shot:}.png -f png"; sleep 1; echo "screenshot ${s#shot:}" ;;
        inspect) inspect ;;
        usb)
            if [[ ! -f /vm/usb.img ]]; then
                command -v mkfs.vfat > /dev/null || apt-get install -y -qq dosfstools > /dev/null
                truncate -s 64M /vm/usb.img && mkfs.vfat -n TESTSTICK /vm/usb.img > /dev/null
            fi
            mon "drive_add 0 if=none,id=usb1,file=/vm/usb.img,format=raw"
            mon "device_add usb-storage,id=stick,drive=usb1"
            ;;
        unusb) mon "device_del stick" ;;
        tpm) TPM=1 ;;                # the next boot gets a software TPM 2.0
        mem:*) MEM=${s#mem:} ;;      # the next boot gets this much memory, in MiB
    smp:*) SMP=${s#smp:} ;;      # ... and this many processors
    cpu:*) CPU=${s#cpu:} ;;      # the next boot gets this QEMU processor model (Westmere: no AVX)
    card:*) CARD=${s#card:} ;;   # the next boot gets this QEMU display card (virtio-vga: a card whose 3D driver fails)
        debug) sysdo sed -i 's/ quiet loglevel=3$/ quiet loglevel=3 systemd.debug_shell=ttyS0/' /mnt/sys/boot/grub/grub.cfg ;;
        sh) { printf '%s\n' "$VM_CMD"; sleep "${VM_WAIT:-3}"; } | socat - UNIX-CONNECT:/tmp/serial | tr -d '\r' ;;
        sshkey) [[ -f /vm/test-key ]] || ssh-keygen -q -t ed25519 -N '' -C milvagoos-test -f /vm/test-key; cat /vm/test-key.pub ;;
        ssh)
            ssh -p 2222 -i /vm/test-key -o BatchMode=yes -o ConnectTimeout=10 \
                -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null root@127.0.0.1 "$VM_CMD" || echo "ssh failed: $?"
            ;;
        off) off ;;
        *) echo "unknown step: $s" >&2; exit 2 ;;
    esac
done
