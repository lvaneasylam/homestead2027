import hashlib
import gzip
import json
import re
import runpy
import shlex
import subprocess
import tempfile
import unittest
from pathlib import Path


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

    def test_sources(self):
        for name, target in [('keyring.deb', 'base'), ('vagrant.pub', 'seal')]:
            source = Path('builds') / name
            if source.is_file():
                self.assertIn(hashlib.sha256(source.read_bytes()).hexdigest(), Path(f'settler/noble/{target}.sh').read_text())
        self.assertEqual(len(re.findall(r'sha256:[0-9a-f]{64}', Path('settler/packer/noble.pkr.hcl').read_text())), 2)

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

    def test_metadata(self):
        tmp = tempfile.TemporaryDirectory(prefix='metadata with spaces ', dir='builds')
        self.addCleanup(tmp.cleanup)
        work = Path(tmp.name)
        for arch in ('arm64','amd64'):
            for target in ('vmware', 'parallels', 'virtualbox'):
                path = work / f'homestead-15.0.0-{arch}-{target}.box'
                path.write_bytes(b'not a real box')
                subprocess.run(['ruby', 'settler/metadata.rb',path,target,arch], check=True, capture_output=True)
                metadata = json.loads(Path(str(path)+'.json').read_text())
                entry = metadata['versions'][0]['providers'][0]
                self.assertEqual(entry['architecture'], arch)
                self.assertEqual(entry['url'], path.resolve().as_uri())
                self.assertEqual(entry['name'], 'vmware_desktop' if target=='vmware' else target)


if __name__ == '__main__':
    unittest.main()
