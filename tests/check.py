import hashlib
import gzip
import io
import json
import re
import runpy
import shlex
import subprocess
import tarfile
import tempfile
import unittest
from unittest.mock import Mock
from pathlib import Path


class Mirrors(unittest.TestCase):
    def setUp(self):
        self.m = runpy.run_path('homestead/scripts/hs-mirror.py')
        work = tempfile.TemporaryDirectory(dir='builds')
        self.addCleanup(work.cleanup)
        self.home = Path(work.name)
        self.run_policy = self.m['provision']
        self.speed = Mock(return_value='cn')
        self.run_policy.__globals__['benchmark'] = self.speed

    def test_composer_partial_mirror_failure(self):
        options = self.m['sources']('arm64')['composer']
        def sample(url):
            if url.endswith('/psr/http-client.json'):
                if url.startswith(options['cn'][0]):
                    raise subprocess.CalledProcessError(22, 'curl')
                return b'{"packages":{"psr/http-client":[{"name":"psr/http-client"}]}}'
            return b'{"packages":{"laravel/installer":[{"version":"v5.33.0","dist":{"reference":"41d119befc4f278f82ef6af9be93d4c763e5117e"}}]}}'
        benchmark = self.m['benchmark']
        benchmark.__globals__['sample'] = sample
        self.assertEqual(benchmark('composer', options), 'official')

    def test_manual_selection_survives_reprovision(self):
        policy = ['npm=auto', 'pip=cn']
        self.run_policy(self.home, 'arm64', policy)
        npm = self.home / '.npmrc'
        self.assertIn('npmmirror.com', npm.read_text())
        npm.write_text('registry=https://registry.npmjs.org/\n')
        self.run_policy(self.home, 'arm64', policy)
        self.run_policy(self.home, 'arm64', ['npm=auto', 'pip=tuna'])
        self.speed.assert_called_once()
        self.assertIn('registry.npmjs.org', npm.read_text())
        self.assertIn('tsinghua', (self.home / '.config/pip/pip.conf').read_text())
        self.run_policy(self.home, 'arm64', ['npm=cn', 'pip=tuna'])
        self.assertIn('npmmirror.com', npm.read_text())

    def test_failed_measurement_retries_without_touching_custom_source(self):
        npm = self.home / '.npmrc'
        npm.write_text('registry=https://custom.invalid/\n')
        self.speed.side_effect = [None, 'official']
        for _ in range(2):
            self.run_policy(self.home, 'amd64', ['pip=auto', 'npm=cn'])
        self.assertEqual(npm.read_text(), 'registry=https://custom.invalid/\n')
        self.assertIn('pypi.org', (self.home / '.config/pip/pip.conf').read_text())


class BuildCache(unittest.TestCase):
    def test_restore_uses_current_digests_and_ignores_unknown_paths(self):
        cache = runpy.run_path('settler/noble/cache.py')
        digest = hashlib.sha256(b'valid').hexdigest()
        stanza = f'Version: 1:2.0+1\nArchitecture: arm64\nFilename: pool/a.deb\nSHA256: {digest}\n\n'
        packages = dict(cache['candidates'](io.StringIO('Package: good\n'+stanza+'Package: bad\n'+stanza)))
        good = 'good_1%3a2.0+1_arm64.deb'
        self.assertEqual(packages[good], digest)
        with tempfile.TemporaryDirectory(dir='builds') as folder:
            root = Path(folder)
            archive = root / 'cache.tar'
            with tarfile.open(archive, 'w') as tar:
                for name, data in [(good,b'valid'),('bad_1%3a2.0+1_arm64.deb',b'changed'),
                                   ('old.deb',b'valid'),('../outside',b'not a package')]:
                    item = tarfile.TarInfo(name)
                    item.size = len(data)
                    tar.addfile(item, io.BytesIO(data))
            with tarfile.open(archive) as tar:
                self.assertEqual(cache['restore'](tar, packages, {}, root/'apt'), 1)
            self.assertEqual((root/'apt'/good).read_bytes(), b'valid')
            self.assertFalse((root/'outside').exists())

    def test_pinned_download_hit_and_corruption(self):
        with tempfile.TemporaryDirectory(dir='builds') as folder:
            path = Path(folder)/'node.tar.xz'
            path.write_bytes(b'example')
            digest = hashlib.sha256(path.read_bytes()).hexdigest()
            cmd = ['bash','-c','source "settler/noble/fetch.sh"; sha256sum() { shasum -a 256 "$@"; }; fetch "$1" "$2"', 'test',path,digest]
            subprocess.run(cmd, check=True, capture_output=True)
            path.write_bytes(b'changed')
            self.assertNotEqual(subprocess.run(cmd,capture_output=True).returncode, 0)


class Matrix(unittest.TestCase):
    def setUp(self):
        self.versions = Path('homestead/scripts/php-versions').read_text().split()
        self.modules = Path('settler/noble/php-packages').read_text().split()

    def test_versions(self):
        self.assertEqual(self.versions, ['5.6'] + [f'7.{i}' for i in range(5)] + [f'8.{i}' for i in range(7)])
        self.assertTrue({'dev', 'fpm', 'cli', 'mysql', 'xdebug', 'imagick', 'redis', 'memcached'} <= set(self.modules))

    def test_package_index(self):
        for arch in ['arm64', 'amd64']:
            index = Path(f'builds/{arch}.gz')
            if not index.exists():
                self.skipTest('Missing cached Sury indexes')
            with gzip.open(index, 'rt') as f:
                packages = set(re.findall(r'^Package: (\S+)$', f.read(), re.M))
            required = {f'php{v}-{m}' for v in self.versions for m in self.modules}
            self.assertEqual(required - packages, set(), arch)
            print(arch, len(required), 'package names verified')

    def test_legacy_packages(self):
        for arch in ['arm64','amd64']:
            index = Path(f'builds/{arch}.gz')
            if not index.exists():
                self.skipTest('No local PHP package index')
            with gzip.open(index, 'rt') as f:
                packages = set(re.findall(r'^Package: (\S+)$', f.read(), re.M))
            for ext, count in [('mcrypt', 3), ('recode', 5)]:
                self.assertTrue({f'php{v}-{ext}' for v in self.versions[:count]} <= packages)

    def test_sources(self):
        for name, target in [('keyring.deb', 'base'), ('vagrant.pub', 'seal')]:
            source = Path('builds') / name
            if source.is_file():
                self.assertIn(hashlib.sha256(source.read_bytes()).hexdigest(), Path(f'settler/noble/{target}.sh').read_text())
        template = Path('settler/packer/noble.pkr.hcl').read_text()
        digests = set(re.findall(r'sha256:([0-9a-f]{64})', template))
        self.assertEqual(len(digests), 3)  # two upstream ISOs and one unattended ARM64 copy
        self.assertIn(runpy.run_path('settler/packer/parallels_arm64.py')['SHA256'], digests)

    def test_environment(self):
        render = runpy.run_path('homestead/scripts/php-environment.py')['render']
        for value in ['space and \'quotes\'', 'a$HOME;b', '"quoted"', '']:
            shell, pool = render([{'key': 'APP_ENV', 'value': value}])
            self.assertEqual(shlex.split(shell), ['export', 'APP_ENV=' + value])
            self.assertTrue(pool.startswith('[www]\nenv[APP_ENV] = '))
        for key, value in [('1bad',''), ('a b',''), ('X','\n[www]')]:
            with self.assertRaises(ValueError):
                render([{'key':key, 'value':value}])
        self.assertEqual(render([])[1], '[www]\n')

    def test_feature_scripts(self):
        for p in Path('homestead/scripts/features').glob('*.sh'):
            text = p.read_text()
            for old in ['apt-key ', ' jammy ', 'rm -rf /var/lib/mysql', 'mongodb-org/6.0']:
                self.assertNotIn(old, text, str(p))

    def test_arch_guard(self):
        for target in [('typo','amd64'), ('parallels','x86')]:
            proc = subprocess.run(['bash','settler/build.sh','validate',*target])
            self.assertEqual(proc.returncode, 2)
        for mode, version in [('cached','../invalid'), ('full','16.0.0'), ('upgrade','15.0')]:
            proc = subprocess.run(['bash','settler/build.sh',mode,'parallels','arm64',version],capture_output=True)
            self.assertEqual(proc.returncode, 2)

    def test_metadata(self):
        tmp = tempfile.TemporaryDirectory(prefix='metadata with spaces ', dir='builds')
        self.addCleanup(tmp.cleanup)
        work = Path(tmp.name)
        for arch in ('arm64','amd64'):
            for target in ('vmware', 'parallels', 'virtualbox'):
                version = '15.0.2' if target == 'parallels' else '15.0.1'
                path = work / f'homestead-{version}-{arch}-{target}.box'
                path.write_bytes(b'not a real box')
                subprocess.run(['ruby', 'settler/metadata.rb',path,target,arch], check=True, capture_output=True)
                metadata = json.loads(Path(str(path)+'.json').read_text())
                self.assertEqual(metadata['versions'][0]['version'], version)
                entry = metadata['versions'][0]['providers'][0]
                self.assertEqual(entry['architecture'], arch)
                self.assertEqual(entry['url'], path.resolve().as_uri())
                self.assertEqual(entry['name'], 'vmware_desktop' if target=='vmware' else target)


if __name__ == '__main__':
    unittest.main()
