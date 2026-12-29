#!/usr/bin/env bash
# Also run by Packer with no project overrides. Never source user startup files as root.
set -euo pipefail
cli=${1:?PHP version}; shift
node=${1:?Node version}
cd /home/vagrant
install -d /usr/local/lib/homestead
if [[ ! -f /usr/local/bin/composer22 ]]; then
    phar=/etc/homestead/composer22.phar
    digest=8ccdb1cb7916d8e383802388065308e2f3360f0d94f96490d1eb7a4b603fd3ef
    if [[ -s /var/cache/homestead/composer22.phar ]]; then cp /var/cache/homestead/composer22.phar "$phar"; fi
    for url in https://getcomposer.org/download/2.2.34/composer.phar https://github.com/composer/composer/releases/download/2.2.34/composer.phar; do
        if [[ -s $phar ]] && printf '%s  %s\n' "$digest" "$phar" | sha256sum -c -; then break; fi
        curl -fLsS --connect-timeout 10 --max-time 90 --retry 2 --retry-all-errors "$url" -o "$phar" || continue
    done
    printf '%s  %s\n' "$digest" "$phar" | sha256sum -c -
    install -m 0755 "$phar" /usr/local/bin/composer22
fi
if [[ ! -f /usr/local/bin/composer211 ]]; then
    install -m 0755 /usr/local/bin/composer /usr/local/bin/composer211
fi
cat > /usr/local/bin/composer <<'PHP'
#!/usr/bin/env php
<?php
$phar = PHP_VERSION_ID < 70205 ? '/usr/local/bin/composer22' : '/usr/local/bin/composer211';
pcntl_exec(PHP_BINARY, array_merge(array($phar), array_slice($argv, 1)));
exit(1);
PHP
chmod 0755 /usr/local/bin/composer
if [[ ! -s /usr/local/lib/homestead/nvm.sh ]]; then
    for url in https://gitee.com/mirrors/nvm/raw/v0.40.3/nvm.sh https://cdn.jsdelivr.net/gh/nvm-sh/nvm@v0.40.3/nvm.sh https://raw.githubusercontent.com/nvm-sh/nvm/v0.40.3/nvm.sh; do
        if curl --connect-timeout 8 --max-time 45 -fsSL "$url" -o /etc/homestead/nvm.sh &&
           echo '390260ab9eb1da20e8bc0ebea2ee90f528d53e5e9f6e13b16717db4af454df9d  /etc/homestead/nvm.sh' | sha256sum -c -; then
            install -m 0644 /etc/homestead/nvm.sh /usr/local/lib/homestead/nvm.sh
            break
        fi
    done
    test -s /usr/local/lib/homestead/nvm.sh
fi
python3 - "$cli" "$node" <<'PY'
import base64, json, os, shlex, sys
from pathlib import Path

def settings(name):
    return json.loads(base64.b64decode(os.environ.get(name,'e30='),validate=True))

limits={'memory_limit':'512M','upload_max_filesize':'256M','post_max_size':'280M'}
limits.update(settings('HS_LIMITS'))
ini=''.join(f'{k} = {v}\n' for k,v in limits.items())
versions=Path('/etc/homestead/php-versions').read_text().split()
for v in versions:
    for sapi in ('cli','fpm'):
        Path(f'/etc/php/{v}/{sapi}/conf.d/zz-homestead-limits.ini').write_text(ini)
    folder=Path('/usr/local/lib/homestead')/v
    folder.mkdir(exist_ok=True)
    for tool in ('php','phpize','php-config'):
        link=folder/tool
        if not link.is_symlink(): link.symlink_to('/usr/bin/'+tool+v)
conf=Path('/etc/nginx/conf.d/homestead.conf')
lines=[line for line in conf.read_text().splitlines() if not line.strip().startswith('client_max_body_size ')]
conf.write_text('\n'.join(lines)+f"\nclient_max_body_size {limits['post_max_size']};\n")
projects=settings('HS_PROJECTS')
with Path('/etc/homestead/projects.sh').open('w') as stream:
    print('hs_project() {\n  case "$PWD/" in',file=stream)
    for root,(php,node) in sorted(projects.items(),key=lambda row:-len(row[0])):
        print(f'    {shlex.quote(root+"/")}*) hs_php={php}; hs_node={node} ;;',file=stream)
    print(f'    *) hs_php={sys.argv[1]}; hs_node={sys.argv[2]} ;;\n  esac\n}}',file=stream)
    for v in versions:
        print('php'+v.replace('.','')+'() { hs_use_php '+v+'; }',file=stream)
PY
cat > /etc/homestead/runtime.sh <<'SHELL'
# Interactive sessions only. Keep the selected PHP in PATH for child processes too.
case $- in *i*) ;; *) return ;; esac
[ -z "${HS_LOADED:-}" ] || return
HS_LOADED=1
export NVM_DIR="$HOME/.nvm"
. /usr/local/lib/homestead/nvm.sh --no-use
. /etc/homestead/projects.sh
hs_use_php() {
    if [ -n "${HS_PHP_BIN:-}" ]; then
        PATH=":$PATH:"; PATH=${PATH//:$HS_PHP_BIN:/:}; PATH=${PATH#:}; PATH=${PATH%:}
    fi
    export HS_PHP_BIN="/usr/local/lib/homestead/$1"
    export PATH="$HS_PHP_BIN:$PATH"
    hash -r
}
hs_cd() {
    [ "${hs_dir:-}" != "$PWD" ] || return 0
    hs_dir=$PWD
    hs_project
    if [ "${hs_last_php:-}" != "$hs_php" ]; then hs_use_php "$hs_php"; hs_last_php=$hs_php; fi
    if [ "${hs_last_node:-}" != "$hs_node" ]; then
        nvm use --silent "$hs_node" || return 1
        hs_last_node=$hs_node
    fi
}
if [ -n "${ZSH_VERSION:-}" ]; then
    autoload -Uz add-zsh-hook
    add-zsh-hook chpwd hs_cd
else
    PROMPT_COMMAND="hs_cd${PROMPT_COMMAND:+; $PROMPT_COMMAND}"
    cd() { builtin cd "$@" && hs_cd; }
fi
hs_cd
SHELL
sudo -Hu vagrant bash -e -s -- "$@" <<'NVM'
export NVM_DIR="$HOME/.nvm"
mkdir -p "$NVM_DIR"
export NVM_NODEJS_ORG_MIRROR=$(sed -n 's/^export NVM_NODEJS_ORG_MIRROR=//p' "$HOME/.bashrc" | tail -1)
. /usr/local/lib/homestead/nvm.sh --no-use
for v in "$@"; do
    if ! nvm use --silent "$v"; then
        nvm install -b "$v" || NVM_NODEJS_ORG_MIRROR=https://nodejs.org/dist nvm install -b "$v" || exit 1
    fi
    actual=$(node -p 'process.versions.node')
    IFS=. read -r major minor patch <<< "$actual"
    if (( major < 16 || major == 16 && minor < 14 )); then pn=7
    elif (( major < 18 || major == 18 && minor < 12 )); then pn=8
    else pn=10; fi
    if [[ ! -x $NVM_BIN/pnpm || ! -x $NVM_BIN/yarn ]]; then
        npm install -g "pnpm@$pn" yarn@1 --ignore-scripts --no-audit --no-fund
    fi
    npm --version; pnpm --version; yarn --version
done
nvm alias default "$1"
for rc in "$HOME/.bashrc" "$HOME/.zshrc"; do
    grep -Fxq '. /etc/homestead/runtime.sh' "$rc" 2>/dev/null || printf '\n. /etc/homestead/runtime.sh\n' >> "$rc"
done
NVM
