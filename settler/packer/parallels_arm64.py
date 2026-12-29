"""Prepare an unattended boot copy of the pinned Ubuntu ARM64 ISO for Parallels."""
import hashlib
import mmap
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

SOURCE = Path('builds/ubuntu-24.04.5-live-server-arm64.iso')
TARGET = SOURCE.with_suffix('.autoinstall.iso')
SHA256 = 'f12484464c7d4d73e2167e0a7dbda1e669f8fae9bcf778dc0944937034b320cb'


def prepare(image):
    if hashlib.sha256(image).hexdigest() != SHA256:
        raise ValueError('Unexpected Ubuntu ISO SHA256')
    # Preserve sector offsets, kernel console and boot catalog. Update the ISO's
    # built-in integrity list; trust is based on SHA256, not this legacy list.
    start = image.find(b'set timeout=30\n\nloadfont unicode')
    if start < 0:
        raise ValueError('Unexpected GRUB configuration')
    end = image.find(b'\0', start)
    original = image[start:end]
    grub = original.replace(b'Try or Install Ubuntu Server', b'Install Ubuntu', 1)
    grub = grub.replace(b'/casper/vmlinuz  ---', b'/casper/vmlinuz autoinstall ---', 1)
    if b' autoinstall ---' not in grub or len(grub) > len(original):
        raise ValueError('Unsupported kernel command line')
    grub = grub.ljust(len(original), b'\n')
    checksum = hashlib.md5(original).hexdigest().encode()
    pos = image.find(checksum + b'  ./boot/grub/grub.cfg')
    if pos < 0:
        raise ValueError('Missing GRUB checksum')
    image[start:end] = grub
    image[pos:pos+32] = hashlib.md5(grub).hexdigest().encode()


if __name__ == '__main__':
    if TARGET.exists():
        raise SystemExit(f'Output already exists: {TARGET}')
    with tempfile.NamedTemporaryFile(dir=TARGET.parent) as tmp:
        if SOURCE.is_file():
            with SOURCE.open('rb') as src:
                shutil.copyfileobj(src, tmp, 1024 * 1024)
            tmp.flush()
        else:
            subprocess.run(['curl', '-fSL', '--retry', '3', '-o', tmp.name,
                            f'https://cdimage.ubuntu.com/releases/noble/release/{SOURCE.name}'], check=True)
        with mmap.mmap(tmp.fileno(), 0) as image:
            prepare(image)
            print('Parallels boot ISO SHA256:', hashlib.sha256(image).hexdigest())
        os.link(tmp.name, TARGET)
