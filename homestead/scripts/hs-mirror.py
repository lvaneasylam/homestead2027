#!/usr/bin/python3
"""Choose public mirrors for a Homestead 2027 guest. No persistent network detection."""
import argparse
import hashlib
import json
import os
import platform
import re
import subprocess
import sys
import tempfile
import time
from pathlib import Path
from statistics import median

APT = Path('/etc/apt/sources.list.d/ubuntu.sources')
# Small immutable public samples. Never run downloaded code or use project package names.
DIGESTS = {
    'apt': 'cdb2f31d809f589719a53c6ad15f255b27569c4059542ada282aaa21b8e164b0',
    'npm': 'c17d3797fb9a9115bf375e31bfd30058cac6bc9c3b8807a3d8cb2094794b51ca',
    'pip': '70761cfe03c773ceb22aa2f671b4757976145175cdfca038c02654d061d6dcc6',
    'node': 'b32739fdcdf461db1b6a446350f9fbc8fe147e65bc38976015c6553181de21cb',
    'go': 'e736e1acca78c9550fa78f54de78d9cf15d5db1ca7d92537900c8591e6ab79c0',
}


def sources(arch):
    ubuntu = 'ubuntu-ports' if arch == 'arm64' else 'ubuntu'
    official = 'ports.ubuntu.com' if arch == 'arm64' else 'archive.ubuntu.com'
    wheel = '/packages/f9/9b/335f9764261e915ed497fcdeb11df5dfd6f7bf257d4a6a2a686d80da4d54/requests-2.32.3-py3-none-any.whl'

    def pair(china, upstream, path):
        return {name: (url, url + path) for name, url in [('cn', china), ('official', upstream)]}

    apt = pair('https://mirrors.aliyun.com/' + ubuntu, 'https://' + official + '/' + ubuntu,
               '/dists/noble/InRelease')
    tuna = 'https://mirrors.tuna.tsinghua.edu.cn/' + ubuntu
    apt['tuna'] = (tuna, tuna + '/dists/noble/InRelease')
    return {
        'apt': apt,
        'composer': pair('https://mirrors.cloud.tencent.com/repository/composer',
                         'https://repo.packagist.org', '/p2/laravel/installer.json'),
        'pip': {'cn': ('https://mirrors.aliyun.com/pypi/simple', 'https://mirrors.aliyun.com/pypi' + wheel),
                'tuna': ('https://pypi.tuna.tsinghua.edu.cn/simple', 'https://pypi.tuna.tsinghua.edu.cn' + wheel),
                'official': ('https://pypi.org/simple', 'https://files.pythonhosted.org' + wheel)},
        'npm': pair('https://registry.npmmirror.com', 'https://registry.npmjs.org', '/yarn/-/yarn-1.22.22.tgz'),
        'node': pair('https://npmmirror.com/mirrors/node', 'https://nodejs.org/dist', '/v24.24.0/SHASUMS256.txt'),
        'go': pair('https://goproxy.cn', 'https://proxy.golang.org', '/golang.org/x/mod/@v/v0.21.0.zip'),
    }


def verify(tool, body):
    if tool == 'composer':
        packages = json.loads(body)['packages']['laravel/installer']
        for item in packages:
            if item['version'] == 'v5.33.0' and item['dist']['reference'] == '41d119befc4f278f82ef6af9be93d4c763e5117e':
                return packages[0]['version']
    elif hashlib.sha256(body).hexdigest() == DIGESTS[tool]:
        return None
    raise ValueError('样本不匹配')


def pick(samples):
    # Require two successes, favour reliable endpoints, then prefer China within 15%.
    count = max(map(len, samples.values()))
    if count < 2:
        return None
    times = {k: median(v) for k, v in samples.items() if len(v) == count}
    fastest = min(times, key=times.get)
    domestic = [k for k in times if k != 'official' and times[k] <= 1.15 * times[fastest]]
    return min(domestic, key=times.get) if domestic else fastest


def sample(url):
    return subprocess.run(['curl', '-qfsL', '--proto', '=https', '--connect-timeout', '3',
                           '--max-time', '7', '--max-filesize', '4194304', url],
                          stdout=subprocess.PIPE, check=True).stdout


def benchmark(tool, options):
    times = {key: [] for key in options}
    versions = {}
    order = list(options)
    for _ in range(3):
        for name in order:
            start = time.monotonic()
            try:
                base, url = options[name]
                version = verify(tool, sample(url))
                if tool == 'composer':
                    # A mirror can serve the installer index but fail on a dependency.
                    dependency = json.loads(sample(base + '/p2/psr/http-client.json'))
                    if dependency['packages']['psr/http-client'][0]['name'] != 'psr/http-client':
                        continue
                versions[name] = version
            except (subprocess.CalledProcessError, KeyError, TypeError, ValueError, IndexError):
                continue
            times[name].append((time.monotonic() - start) * 1000)
        order = order[1:] + order[:1]
    for name, results in times.items():
        summary = f'{median(results):.0f} ms' if results else '无有效样本'
        print(f'{tool:9} {name:9} {len(results)}/3  {summary:12} {options[name][0]}', flush=True)
    if tool == 'composer' and 'official' in versions and 'cn' in versions and versions['cn'] != versions['official']:
        print('Composer 镜像版本与官方不一致，跳过该镜像。')
        times['cn'] = []
    return pick(times)


def apt_text(text, arch, name):
    options = sources(arch)['apt']
    base = options[name][0]
    security = 'https://security.ubuntu.com/ubuntu'
    allowed = {url[0] for url in options.values()} | {security}
    blocks = re.split(r'(\n[ \t]*\n)', text)
    found = False
    for i, block in enumerate(blocks):
        uri = re.search(r'^URIs:[ \t]*(.*)$', block, re.M)
        if not uri:
            continue
        if uri[1].strip().rstrip('/').replace('http://', 'https://') not in allowed:
            raise ValueError('存在自定义 APT 源，不覆盖')
        suites = re.search(r'^Suites:[ \t]*(.*)$', block, re.M)
        if not suites or not suites[1].strip() or not all(re.fullmatch('noble(-updates|-security|-backports)?', s) for s in suites[1].split()):
            raise ValueError('仅支持 Ubuntu 24.04')
        url = base
        if name == 'official' and arch == 'amd64' and suites[1].strip() == 'noble-security':
            url = security
        blocks[i] = block[:uri.start()] + 'URIs: ' + url + block[uri.end():]
        found = True
    if not found:
        raise ValueError('未找到 Ubuntu DEB822 源')
    return ''.join(blocks)


def read(path):
    if path.is_symlink():
        raise ValueError(f'不覆盖符号链接：{path}')
    return path.read_text() if path.exists() else ''


def changes(home, tool, url):
    allowed = {v[0] for v in sources('arm64')[tool].values()}
    output = {}

    def check(old):
        if not isinstance(old, str) or old.rstrip('/') not in allowed:
            raise ValueError(f'{tool} 已有自定义源，不覆盖')

    def line(filename, pattern, setting, section=False):
        path = home / filename
        text = read(path)
        matches = list(re.finditer(pattern, text, re.M | re.I))
        if section:
            header = re.search(r'^\[global\][ \t]*$', text, re.M | re.I)
            if matches and (not header or header.start() > matches[0].start() or
                            re.search(r'^\[', text[header.end():matches[0].start()], re.M)):
                raise ValueError('pip 已有自定义分区配置，不覆盖')
        if len(matches) > 1:
            raise ValueError(f'{path} 中存在多个源配置，不覆盖')
        if matches:
            match = matches[0]
            check(match[1].strip().strip('"\''))
            text = text[:match.start()] + setting + text[match.end():]
        elif section and header:
            text = text[:header.end()] + '\n' + setting + text[header.end():]
        else:
            if text and not text.endswith('\n'):
                text += '\n'
            text += ('[global]\n' if section else '') + setting + '\n'
        output[path] = text

    if tool == 'composer':
        folder = home / '.config/composer'
        if (home / '.composer').exists():
            if folder.exists():
                raise ValueError('存在两个 Composer 配置目录，无法确定生效目录')
            folder = home / '.composer'
        path = folder / 'config.json'
        config = json.loads(read(path) or '{}')
        repos = config.setdefault('repositories', {})
        if not isinstance(repos, dict) or 'packagist.org' in repos:
            raise ValueError('Composer 已有自定义仓库配置，不覆盖')
        if 'packagist' in repos:
            old = repos['packagist']
            if not isinstance(old, dict) or set(old) != {'url', 'type'} or old['type'] != 'composer':
                raise ValueError('Composer 已有自定义源，不覆盖')
            check(old['url'])
        if url == 'https://repo.packagist.org':
            # Restore Composer’s built-in Packagist, not a duplicate repository.
            if 'packagist' not in repos:
                return {}
            del repos['packagist']
            if not repos:
                del config['repositories']
        else:
            repos['packagist'] = {'type': 'composer', 'url': url}
        output[path] = json.dumps(config, ensure_ascii=False, indent=4) + '\n'
    elif tool == 'npm':
        allowed.add('https://registry.yarnpkg.com')
        line('.npmrc', r'^[ \t]*registry[ \t]*=(.*)$', 'registry=' + url + '/')
        line('.yarnrc', r'^[ \t]*"?registry"?[ \t]+(.*)$', f'registry "{url}/"')
    elif tool == 'pip':
        line('.config/pip/pip.conf', r'^[ \t]*index[-_]url[ \t]*[:=](.*)$', 'index-url = ' + url, True)
    elif tool == 'go':
        line('.config/go/env', r'^GOPROXY=(.*)$', 'GOPROXY=' + url)
    elif tool == 'node':
        for rc in ('.bashrc', '.zshrc'):
            line(rc, r'^[ \t]*(?:export[ \t]+)?NVM_NODEJS_ORG_MIRROR=(.*)$',
                 'export NVM_NODEJS_ORG_MIRROR=' + url)
    return output


def apply_files(files):
    for path, content in files.items():
        if path == APT:
            old = read(APT)
            def write_apt(data):
                subprocess.run(['sudo', 'tee', str(APT)], input=data, text=True,
                               stdout=subprocess.DEVNULL, check=True)
            try:
                write_apt(content)
                subprocess.run(['sudo', 'apt-get', '-o', 'Dir::Etc::sourcelist=' + str(APT),
                                '-o', 'Dir::Etc::sourceparts=-', '-o', 'APT::Get::List-Cleanup=false',
                                'update', '--error-on=any'], check=True)
            except (subprocess.CalledProcessError, KeyboardInterrupt):
                write_apt(old)
                raise
        else:
            path.parent.mkdir(parents=True, exist_ok=True)
            with tempfile.NamedTemporaryFile(mode='w', dir=path.parent, delete=False) as tmp:
                tmp.write(content)
            os.replace(tmp.name, path)
        print('已更新', path)


def pending(home, arch, tool, name):
    files = ({APT: apt_text(read(APT), arch, name)} if tool == 'apt' else
             changes(home, tool, sources(arch)[tool][name][0]))
    return {p: text for p, text in files.items() if read(p) != text}


def provision(home, arch, policies):
    # Cache the last YAML intent, not the selected endpoint. A manual change then
    # survives ordinary provision runs, including edits to unrelated tools.
    state = home / '.homestead-features/mirror-policy.json'
    previous = json.loads(read(state) or '{}')
    catalog = sources(arch)
    for policy in policies:
        tool, _, mode = policy.partition('=')
        if tool not in catalog or (mode != 'auto' and mode not in catalog[tool]):
            raise ValueError('无效的镜像策略')
        if previous.get(tool) == mode:
            continue
        options = catalog[tool]
        name = benchmark(tool, options) if mode == 'auto' else mode
        if not name:
            print(f'{tool}: 有效样本不足，保留原配置，下次 provision 重试。')
            continue
        try:
            plan = pending(home, arch, tool, name)
        except ValueError as error:
            print(f'跳过 {tool}: {error}', file=sys.stderr)
            continue
        print(f'{tool} → {options[name][0]}', flush=True)
        apply_files(plan)
        previous[tool] = mode
        apply_files({state: json.dumps(previous, sort_keys=True) + '\n'})
    return 0


def main():
    arch = 'arm64' if platform.machine() in ('aarch64', 'arm64') else 'amd64'
    catalog = sources(arch)
    parser = argparse.ArgumentParser(prog='mirror', description='Homestead 软件源切换：默认国内优先；不修改项目文件、PHP 第三方源或 Oh My Zsh。')
    parser.add_argument('--provision', nargs='+', help=argparse.SUPPRESS)
    parser.add_argument('mode', nargs='?', default='test', choices=['test', 'auto', 'cn', 'official', 'tuna'],
                        help='test 仅测速（默认）；auto 测速择优；cn 国内；official 官方；tuna 清华（apt/pip）')
    parser.add_argument('tool', nargs='?', choices=['all', *catalog], default='all',
                        help='npm 包括 pnpm 10、Yarn 1；node 指 NVM 下载源')
    parser.add_argument('--dry-run', action='store_true', help='仅显示选源计划')
    args = parser.parse_args()
    if args.mode == 'tuna' and args.tool not in ('apt', 'pip'):
        parser.error('清华源仅支持指定 apt 或 pip')
    if args.provision and (args.dry_run or args.mode != 'test' or args.tool != 'all'):
        parser.error('provision 不能与手动模式同时使用')
    preview = args.dry_run or (not args.provision and args.mode == 'test')
    if not preview and (not Path('/etc/homestead/php-versions').is_file() or
                        Path.home() != Path('/home/vagrant') or os.geteuid() == 0):
        parser.error('请在 Homestead2027 虚拟机内以 vagrant 用户运行，无需 sudo；只读预览请加 --dry-run')
    if args.provision:
        return provision(Path.home(), arch, args.provision)
    choices = {}
    failed = False
    for tool, options in catalog.items():
        if args.tool not in ('all', tool):
            continue
        name = benchmark(tool, options) if args.mode in ('auto', 'test') else args.mode
        if name is None:
            failed = True
            print(f'{tool}: 有效样本不足，保持原配置')
            continue
        choices[tool] = name
        print(f'{tool} → {options[name][0]}', flush=True)
    if preview:
        print('只读模式：未修改配置。')
        return int(failed)
    plan = {}
    for tool, name in choices.items():
        try:
            plan.update(pending(Path.home(), arch, tool, name))
        except ValueError as error:
            print(f'跳过 {tool}: {error}', file=sys.stderr)
            failed = True
    if not plan:
        print('没有需要写入的配置。')
        return int(failed)
    print('⚠️ 危险操作检测！\n操作类型：切换软件源\n影响范围：', *plan, sep='\n')
    print('风险评估：更改后续下载来源；APT 将刷新 Ubuntu 索引，可能需要 sudo。')
    if input('请确认是否继续？[是 / 确认 / 继续] ').strip() not in ('是', '确认', '继续'):
        print('已取消。')
        return 1
    apply_files(plan)
    if 'node' in choices:
        print('请重新登录终端以加载 NVM 下载源。')
    return int(failed)


if __name__ == '__main__':
    try:
        sys.exit(main())
    except (OSError, subprocess.CalledProcessError, EOFError, ValueError) as exc:
        sys.exit(f'操作未完成：{exc}')
