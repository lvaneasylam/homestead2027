#!/usr/bin/python3
"""Replace only Homestead-managed environment entries on reprovision."""
import base64
import json
import os
import re
import shlex
from pathlib import Path


def render(items):
    shell, pool = [], ['[www]']
    for item in items:
        key, value = item['key'], str(item['value'])
        if not re.fullmatch('[A-Za-z_][A-Za-z_0-9]*', key) or any(c in value for c in '\r\n\x00'):
            raise ValueError('Invalid environment entry: ' + key)
        shell.append('export ' + key + '=' + shlex.quote(value))
        escaped = value.replace('\\', '\\\\').replace('"', '\\"').replace('$', '\\$')
        pool.append(f'env[{key}] = "{escaped}"')
    return '\n'.join(shell) + '\n', '\n'.join(pool) + '\n'


if __name__ == '__main__':
    os.umask(0o077)
    profile, conf = render(json.loads(base64.b64decode(os.environ['HOMESTEAD_VARS'], validate=True)))
    Path('/etc/homestead/environment').write_text(profile)
    for version in Path('/etc/homestead/php-versions').read_text().splitlines():
        Path(f'/etc/php/{version}/fpm/pool.d/zz-homestead.conf').write_text(conf)
