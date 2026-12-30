# MilvagoOS system helpers, sourced by the installer, the updater and the
# unlock service (root), and by the session for data_partition.
#
# An installed system is a read-only image per slot on the "milvagoos-sys"
# partition:  slot-a/ and slot-b/, each with filesystem.squashfs, vmlinuz and
# initrd.img. The boot loader starts one slot; the other receives the next
# version. Nothing ever modifies the running image.

# The encrypted data partition of the disk this system started from, if any.
data_partition() (
    medium=$(findmnt -no SOURCE /run/live/medium) || exit 1
    disk=$(lsblk -dnpo PKNAME "$medium")
    [ -n "$disk" ] || exit 1
    lsblk -lnpo NAME,PARTLABEL "$disk" |
        awk '$2 == "milvagoos-data" { print $1; found = 1 } END { exit !found }'
)

# tpm_keeps_keys: whether this machine's TPM can hold the keys of the sign-in
# service (Himmelblau, --identity). That service puts them under an AES key of
# the chip's own, and some TPMs refuse an AES key as a parent: VMware's virtual
# one answers TPM_RC_TYPE (0x18a) and the service never starts. Tried here as
# the service does it (kanidm-hsm-crypto, provider/tss.rs): an AES-128-CFB
# storage primary under the owner, then an AES storage key under it. Both are
# gone when the chip is closed (/dev/tpmrm0 flushes what it was given).
# Exit 0: it can; 1: it refuses; 2: no TPM to ask.
tpm_keeps_keys() {
    perl -e 'open(my $t, "+<", "/dev/tpmrm0") or exit 2; binmode $t;
        # A busy TPM answers TPM_RC_RETRY (0x922) or YIELDED (0x908): asked again.
        sub run { (my $c = shift) =~ tr/ //d; my $r;
            for (1 .. 20) { syswrite($t, pack("H*", $c)) or exit 2; sysread($t, $r, 4096) or exit 2;
                last unless unpack("x6 N", $r) == 0x922 || unpack("x6 N", $r) == 0x908; }
            return $r }
        # Password session, empty authorization (nobody took the TPM).
        my $s = "00000009 40000009 0000 00 0000";
        # No sensitive data, a TPMT_PUBLIC (SYMCIPHER, SHA-256, the attributes
        # given, no policy, AES 128 CFB, no unique), no outside info, no PCR.
        my $k = "0004 0000 0000 0012 0025 000b %s 0000 0006 0080 0043 0000 0000 00000000";
        # TPM2_CreatePrimary(TPM_RH_OWNER): fixedTPM fixedParent
        # sensitiveDataOrigin userWithAuth restricted decrypt.
        my $r = run(sprintf("8002 0000003b 00000131 40000001 $s $k", "00030072"));
        unpack("x6 N", $r) == 0 or exit 1;
        my $parent = unpack("H8", substr($r, 10, 4));
        # TPM2_Create under it: the same, plus adminWithPolicy.
        $r = run(sprintf("8002 0000003b 00000153 $parent $s $k", "000300f2"));
        exit(unpack("x6 N", $r) == 0 ? 0 : 1)'
}

# tree_open IMAGE DIR: a writable view of a system image at DIR, ready to run
# commands in. The image is not unpacked: DIR shows it read-only, with what the
# commands change kept beside it in DIR.d. An install or an update so takes the
# room of what it adds, not of a whole system (9 GB with every option).
tree_open() {
    tree_drop "$2"
    mkdir -p "$2" "$2.d/image" "$2.d/upper" "$2.d/work"
    # A loop device of its own. "mount -o loop" reuses the one a file already
    # has, and the running system's image is held by its seal (dm-verity): the
    # mount fails, and every update with it. Detached at once: the device goes
    # away with the mount.
    tree_loop=$(losetup --find --show --read-only "$1") || return 1
    mount -o ro "$tree_loop" "$2.d/image" || { losetup -d "$tree_loop"; return 1; }
    losetup -d "$tree_loop"
    mount -t overlay overlay -o "lowerdir=$2.d/image,upperdir=$2.d/upper,workdir=$2.d/work" "$2"
    mount -t proc proc "$2/proc"
    mount --rbind /dev "$2/dev"
    mount --make-rslave "$2/dev"
    # Name resolution for apt. Removed first: a dangling symlink here would make
    # cp write outside the tree.
    rm -f "$2/etc/resolv.conf"
    cp -L /etc/resolv.conf "$2/etc/resolv.conf"
    # No service may start from a package script inside the tree.
    printf '#!/bin/sh\nexit 101\n' > "$2/usr/sbin/policy-rc.d"
    chmod 755 "$2/usr/sbin/policy-rc.d"
}

# tree_close DIR: undo what tree_open added inside the tree, keep the tree.
tree_close() {
    umount -R "$1/dev" "$1/proc" 2>/dev/null || true
    ! mountpoint -q "$1" || rm -f "$1/usr/sbin/policy-rc.d" "$1/etc/resolv.conf"
}

# tree_pack DIR SLOT_DIR: turn the tree into SLOT_DIR's image and kernel. The
# files are written beside the old ones, then renamed.
# The image is sealed (dm-verity): a hash tree beside it, and the tree's root
# hash handed to the kernel by the boot menu (verity.cfg). From then on every
# block read from the image is checked, and one changed bit stops the system.
# ponytail: the root hash sits on the same disk as the image, so this catches
# damage and tampering by a program, not someone rewriting the disk by hand;
# that takes a signed boot chain (a signing key and the TPM), not built yet.
tree_pack() {
    tree_close "$1"
    mkdir -p "$2"
    rm -f "$2"/*.new
    mksquashfs "$1" "$2/filesystem.squashfs.new" -noappend -quiet -no-progress -comp zstd
    hash=$(veritysetup format "$2/filesystem.squashfs.new" "$2/filesystem.squashfs.verity.new" |
        awk '$1 == "Root" && $2 == "hash:" { print $3 }')
    [ ${#hash} -eq 64 ] || { echo "no root hash for the image" >&2; return 1; }
    echo "set verity=$hash" > "$2/verity.cfg.new"
    cp -L "$1/vmlinuz" "$2/vmlinuz.new"
    cp -L "$1/initrd.img" "$2/initrd.img.new"
    sync
    for f in filesystem.squashfs filesystem.squashfs.verity verity.cfg vmlinuz initrd.img; do mv "$2/$f.new" "$2/$f"; done
    date '+%F %R' > "$2/built"   # shown by the session (milvagoos-setup updates)
    sync
}
# tree_drop DIR: remove a tree, whatever state it was left in.
tree_drop() {
    [ -d "$1" ] || [ -d "$1.d" ] || return 0
    tree_close "$1"
    umount "$1" "$1.d/image" 2>/dev/null || true
    if mountpoint -q "$1" || mountpoint -q "$1.d/image"; then
        echo "cannot unmount $1, not deleting it" >&2
        return 1
    fi
    rm -rf --one-file-system "$1" "$1.d"
}
