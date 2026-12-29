"""Reuse downloads, never APT indexes, project files or installed state."""
import hashlib
import re
import subprocess
import sys
import tarfile
from pathlib import Path

ARCHIVES = Path('/var/cache/apt/archives')
INCOMING = Path('/home/vagrant/cache-in.tar')
OUTGOING = Path('/home/vagrant/cache-out.tar')
# These are verified separately against pinned digests before installation.
TOOLS = {name: Path('/var/cache/homestead') / name for name in
         ('node.tar.xz', 'composer.phar', 'composer22.phar')}


def candidates(lines):
    """Use only the current, authenticated APT indexes, including epoch versions."""
    record = {}
    for line in lines:
        if line.strip():
            key, _, value = line.partition(': ')
            if key in ('Package', 'Version', 'Architecture', 'SHA256', 'Filename'):
                record[key] = value.strip()
        else:
            if len(record) == 5:
                name = '{Package}_{Version}_{Architecture}.deb'.format(**record).replace(':', '%3a')
                if re.fullmatch(r'[a-z0-9][a-zA-Z0-9+.%_~-]*\.deb', name):
                    yield name, record['SHA256']
            record.clear()


def restore(archive, packages, tools, folder):
    hits = 0
    for member in archive:
        name = member.name
        if not member.isfile() or not 0 < member.size <= 256 * 1024 * 1024:
            continue
        if name in packages:
            dest = folder / name
        elif name in tools:
            dest = tools[name]
        else:
            continue
        if dest.exists():
            continue
        data = archive.extractfile(member).read()
        if name in packages and hashlib.sha256(data).hexdigest() != packages[name]:
            continue
        dest.parent.mkdir(parents=True, exist_ok=True)
        with dest.open('xb') as stream:
            stream.write(data)
        hits += 1
    return hits


def main(mode):
    if mode == 'save':
        with tarfile.open(OUTGOING, 'w') as archive:
            for path in [*ARCHIVES.glob('*.deb'), *TOOLS.values()]:
                if path.is_file() and not path.is_symlink():
                    archive.add(path, arcname=path.name, recursive=False)
        OUTGOING.chmod(0o644)
    elif mode == 'restore' and INCOMING.stat().st_size:
        with subprocess.Popen(['apt-cache', 'dumpavail'], stdout=subprocess.PIPE, text=True) as apt:
            packages = dict(candidates(apt.stdout))
        if apt.returncode:
            raise SystemExit('Failed to read APT candidates')
        try:
            with tarfile.open(INCOMING, 'r:') as archive:
                print('Restored downloads:', restore(archive, packages, TOOLS, ARCHIVES))
        except tarfile.TarError:
            print('Invalid cache archive; downloading missing packages instead', file=sys.stderr)


if __name__ == '__main__':
    main(sys.argv[1])
