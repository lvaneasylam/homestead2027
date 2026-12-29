# Homestead 2027

**沿用 Laravel Homestead 的使用方式，用 AI 辅助更新开发环境。** 还是那份 `Homestead.yaml`，还是 `vagrant up`，现在可以在同一台 Ubuntu 24.04 LTS 虚拟机里同时运行 PHP 5.6 的老项目和 PHP 8.6 的新项目。

**下载 v15.0.1**： [源码 ZIP](https://github.com/lvaneasylam/homestead2027/releases/download/v15.0.1/homestead2027-v15.0.1.zip) · [SHA256 校验文件](https://github.com/lvaneasylam/homestead2027/releases/download/v15.0.1/SHA256SUMS) · [版本说明](https://github.com/lvaneasylam/homestead2027/releases/tag/v15.0.1) · [最新发行版](https://github.com/lvaneasylam/homestead2027/releases/latest)

**[在线生成 Homestead.yaml](https://lvaneasylam.github.io/homestead2027/)** · [快速开始](#快速开始) · [可视化配置](#可视化配置) · [配置枚举](#配置枚举) · [多站点配置](#多站点配置) · [从旧版迁移](docs/UPGRADE.md) · [选装功能](docs/COMPATIBILITY.md) · [构建指南](docs/BUILD.md) · [验收记录](docs/VERIFICATION.md)

## 为什么继续做 Homestead？

维护老项目时，换一套开发环境往往比改业务代码更费时间。多个项目可能依赖不同的 PHP 版本，有的用 `index.php`，有的用自定义后台入口，还有的需要单独的路由文件。这个项目想保留过去已经用顺手的配置，让这些项目还能在新系统上一起跑。

[Laravel Homestead](https://github.com/laravel/homestead) 于 2025 年 6 月 5 日归档。我们以其最后一个正式发行版 [v15.0.3](https://github.com/laravel/homestead/releases/tag/v15.0.3) 和 [Laravel Settler](https://github.com/laravel/settler) 为基础，结合原有的多站点配置，在 AI 辅助下更新了 Ubuntu 构建流程、PHP 多版本管理、扩展安装和站点模板，并补充了自动化测试。实际构建中遇到的 Parallels 共享目录驱动、旧版 PHP 连接 MySQL 等兼容问题，也通过虚拟机复测进行验证。

**这是独立维护的非官方续作，不是 Laravel 官方新版本。** `2027` 是项目名称；下表是本项目 15.0.1 的构建目标，不代表上游版本号或所有软件的最新补丁。

| 项目 | 当前版本或范围 |
| --- | --- |
| Vagrant 管理端 | `16.0.0-dev` |
| 本地 Box | `local/homestead2027`，版本 `15.0.1` |
| 来宾系统 | Ubuntu Server 24.04.5 LTS，Linux 6.8 |
| PHP | 5.6、7.0–7.4、8.0–8.6，共 13 个版本；默认 8.6，实测 8.6.1 |
| 常用工具 | Nginx、Composer 2、Node.js 24、Redis、Memcached、NVM |
| 按需配置 | 默认首次启动安装 MySQL 8.0；Go、Docker、MongoDB 等可单独启用 |

> 仅用于隔离的本地开发。环境中含已停止安全维护的旧版 PHP、开发用默认口令及 MySQL 兼容认证配置，不要将虚拟机或数据库暴露到公网。

## 快速开始

**下载的是源码和构建脚本，不是预装好的 `.box` 镜像。** 第一次使用需要在本机制作一次 Box（虚拟机模板），然后用它启动开发机。已有同版本、同架构的 Box 不必重新制作。无需开通云服务或配置 GitHub Actions。

以下以已实测的 **Apple Silicon Mac + Parallels Desktop** 为例。其他平台先看[构建环境要求](docs/BUILD.md#先决条件)。从旧版迁移请使用独立目录，参见[迁移指南](docs/UPGRADE.md)。

### 1. 下载、校验并解压

**浏览器下载**：将 [homestead2027-v15.0.1.zip](https://github.com/lvaneasylam/homestead2027/releases/download/v15.0.1/homestead2027-v15.0.1.zip) 和 [SHA256SUMS](https://github.com/lvaneasylam/homestead2027/releases/download/v15.0.1/SHA256SUMS) 保存到同一个空目录，保留原文件名，在终端进入该目录。不要用 GitHub 自动生成的 `Source code (zip)`，它与校验文件不匹配。

**或用终端下载**：以下命令会新建下载目录。如果目录已存在，请换一个空目录，避免覆盖已有文件。

```bash
mkdir "$HOME/Downloads/homestead2027-install" && cd "$HOME/Downloads/homestead2027-install" &&
base="https://github.com/lvaneasylam/homestead2027/releases/download/v15.0.1" &&
curl -fL -O "$base/homestead2027-v15.0.1.zip" &&
curl -fL -O "$base/SHA256SUMS"
```

两种方式都在下载目录执行以下命令。校验输出 `homestead2027-v15.0.1.zip: OK` 后才会解压并进入项目根目录。若校验失败，请重新下载同一版本的两个附件。

```bash
shasum -a 256 -c "SHA256SUMS" &&
unzip -n "homestead2027-v15.0.1.zip" &&
cd "homestead2027-v15.0.1"
```

### 2. 安装宿主机工具

1. 安装并启动 [Parallels Desktop](https://www.parallels.com/products/desktop/download/)，使用支持 `prlctl` 命令行的授权版本。无需手动创建 Ubuntu 虚拟机。
2. 安装 [Vagrant 2.4+](https://developer.hashicorp.com/vagrant/install)。需要制作 Box 时还要安装 [Packer 1.11+](https://developer.hashicorp.com/packer/install)，并准备 Python 3.9+、Ruby 和 `minitest`。下载时选择 **macOS / ARM64**。安装后如需重开终端，请回到上一步的项目根目录。
3. 执行以下命令检查工具、插件和已有 Box：

```bash
uname -m                 # Apple Silicon 原生终端应显示 arm64
prlctl --version
vagrant --version
vagrant plugin list
vagrant box list
```

只有插件列表中缺少 `vagrant-parallels` 时，才需执行一次：

```bash
vagrant plugin install vagrant-parallels
```

### 3. 准备本地 Box

根据 `vagrant box list` 的结果选择一条路径：

- **已注册 `local/homestead2027` 15.0.1（Parallels、ARM64）**：跳到第 4 步。这个名称是本地注册名，不是公共下载地址。
- **已有可信的 `.box` 文件，尚未注册**：按[导入已有镜像](docs/BUILD.md#导入已有镜像)核对摘要并导入，然后跳到第 4 步。不要复用其他电脑上包含绝对路径的 `.box.json`。
- **只有刚下载的源码**：在项目根目录（能看到 `settler/`、`homestead/` 和 `tests/`）执行下面的检查和构建命令。

首次构建需要联网，验收机使用 `192.168.56.58`，请先确认地址空闲。构建机配置为 4 核、6144 MiB 内存、64 GiB 动态磁盘，还要为 ISO、Box 和验收机预留空间。不要用 `sudo` 运行构建脚本。

```bash
packer version
python3 --version
ruby -rminitest -e 'puts Minitest::VERSION'
df -h .
```

检查通过后执行：

```bash
bash "settler/release.sh" parallels
```

看到 `PASS: parallels` 表示制作、导入和验收完成。脚本会保留已关机的验收机，不会上传镜像。无需再次导入 Box。构建中断时先看[失败恢复](docs/BUILD.md#日常使用与失败恢复)；需要重做模板时再看[构建模式](docs/BUILD.md#选择构建模式)。

### 4. 初始化配置并启动开发机

从项目根目录进入 `homestead/`。以下命令仅在没有 YAML 和 JSON 个人配置时初始化：

```bash
cd "homestead"
if [ ! -f "Homestead.yaml" ] && [ ! -f "Homestead.json" ]; then bash "init.sh"; fi
vagrant validate
vagrant status
```

首次使用时，确认状态为 `not created`，且 [Homestead.yaml 样本](homestead/Homestead.yaml.example)中的默认地址 `192.168.56.57` 未被占用。如有冲突，修改本目录的 `Homestead.yaml` 中的 `ip` 后重新运行 `vagrant validate`。如果目录已关联其他虚拟机，先核对目录，不要直接启动。

保留示例站点和挂载目录，执行以下命令。首次启动需联网，默认安装 MySQL 并创建 `homestead` 示例库。

```bash
vagrant up --provider parallels
vagrant ssh -c 'curl -fsS https://homestead2027.test/'
```

看到类似 `Homestead 2027 / PHP 8.6.1 / fpm-fcgi` 的输出即表示示例站点运行正常。请求从虚拟机内发出，无需修改宿主机的 hosts 或信任证书。

### 5. 日常使用

以后在同一个 `homestead/` 目录按需执行，不必重复初始化或构建 Box：

```bash
vagrant up       # 启动开发机
vagrant ssh      # 登录开发机，输入 exit 返回宿主机
vagrant halt     # 在宿主机上关闭开发机
```

使用 `vagrant port` 查看 provider 的端口映射。要在域名失效时用 `127.0.0.1:80` 或 `127.0.0.1:85` 打开同一站点，见 [macOS 双端口配置](docs/UPGRADE.md#macos-双端口配置)。

### 6. 可选：共享整个代码目录和私网 SSH 直连

**整目录共享**：示例只挂载 `./example`。如果希望 Mac 的 `~/code` 和来宾的 `~/code` 显示相同项目，将下面这一项放到 `folders` 下，替换原来对 `~/code` 各个子目录的单独映射。已有的 `./example → /home/vagrant/code` 也不能与它同时使用。不要重复定义 `folders`。

```yaml
folders:
  - map: ~/code
    to: /home/vagrant/code
```

先确认宿主 `~/code` 已存在，且来宾挂载点下没有会被遮住的独立文件。**默认共享可读写，来宾能访问其他项目和隐藏文件，删除共享文件也会影响宿主。** 只想共享部分项目时保留逐个映射。共享目录不等于创建网站，`sites[].to` 仍要指向真实入口目录，例如 `/home/vagrant/code/my-app/public`。

仅变更挂载、站点路径未变时，在 `homestead/` 中运行：

```bash
vagrant validate && vagrant reload --no-provision
vagrant ssh -c 'findmnt -T "$HOME/code"; ls -1 "$HOME/code"'
```

**私网 SSH**：`vagrant ssh` 和直接连接私网 IP 可能走不同网卡。使用默认地址时，在 Mac 上运行 `ssh vagrant@192.168.56.57`。第一次连接前，可通过 `vagrant ssh -c 'ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub'` 核对来宾的 ED25519 主机指纹。

- **连接超时**：用 `vagrant ssh` 登录后，检查 `ip -br -4 addr`、`sudo ufw status verbose` 和 SSH 服务。若确认 UFW 拦截，只放行宿主私网地址。例如来宾私网接口为 `eth1`、宿主为 `192.168.56.1`、来宾为 `192.168.56.57` 时，在来宾执行 `sudo ufw allow in on eth1 from 192.168.56.1 to 192.168.56.57 port 22 proto tcp`。请按实际网络替换，不要向整个局域网开放。
- **提示 `Permission denied (publickey)`**：核对 `Homestead.yaml` 的 `authorize` 是否指向宿主机的公钥文件（如 `~/.ssh/id_ed25519.pub`），修改后在宿主执行 `vagrant provision`。无需复制私钥到来宾或开启密码登录。

## 可视化配置

**[打开在线配置生成器](https://lvaneasylam.github.io/homestead2027/)**，无需安装依赖。表单填写的域名、路径和选项只在当前浏览器处理，不会上传。

离线使用：右键[下载 HTML](https://raw.githubusercontent.com/lvaneasylam/homestead2027/main/docs/index.html) 另存为 `index.html`，或双击仓库中的 [`docs/index.html`](docs/index.html)。已发布的 v15.0.1 源码包不含此页面。

1. 在「站点配置」中填写域名、站点类型及虚拟机内的根目录，核对下方共享目录。可复制站点，在「高级设置」中指定端口、首页和动态入口。
2. 在「基础环境」中选择平台和全局版本，按需勾选功能、配置网络和镜像源。未单独指定 PHP 或 Node.js 的站点会继承全局设置。
3. 核对 YAML 预览，点击「下载配置文件」。**先备份原配置**，再把下载的 `Homestead.yaml` 放进 `homestead/`。页面从示例开始生成新配置，不读取或合并旧文件。关闭或刷新前请保存。
4. 在 `homestead/` 执行 `vagrant validate`，首次启动见[快速开始](#快速开始)。页面只检查表单规则，不能确认本机路径、地址和端口是否可用。自定义域名还需配置宿主机 hosts 或 DNS。

## 配置枚举

编辑 `homestead/Homestead.yaml`。下表按 **v15.0.1** 列出可选值；“默认”指**省略字段时**的行为，不一定等于[带完整注释的样本](homestead/Homestead.yaml.example)。`sites[].type` 表示 `sites` 列表中每个站点的 `type`，不要把 `[]` 写进 YAML。布尔值写 `true` / `false`，版本号和 `"yes"` / `"no"` 用引号。

[虚拟机与网络](#虚拟机与网络) · [软件源](#软件源选项) · [运行版本](#运行版本) · [站点类型](#站点类型) · [站点开关](#站点开关) · [功能与服务](#功能与服务)

### 虚拟机与网络

| 配置项 | 可选值或格式 | 默认值与限制 |
| --- | --- | --- |
| `provider` | `parallels`、`virtualbox`、`vmware_desktop` | 省略为 `virtualbox`，样本为 `parallels`。VMware 的构建命令参数是 `vmware`，YAML 则写 `vmware_desktop`。 |
| `update_parallels_tools` / `gui` | `true`、`false` | 均默认 `false`。前者控制 Parallels 来宾工具更新，后者控制 VirtualBox / VMware 窗口。 |
| `natdnshostresolver` | `"on"`、`"off"` | VirtualBox 默认 `"on"`，使用宿主 DNS 解析器。 |
| `paravirtprovider` | `none`、`default`、`legacy`、`minimal`、`hyperv`、`kvm` | VirtualBox 专用；省略不设置。 |
| `ip` | 固定私网 IPv4 或 `autonetwork` | 默认 `192.168.56.57`；自动分配需要相应插件。 |
| `networks[].type` | `public_network`（桥接）、`private_network`（私网） | 省略 `networks` 不加网卡。`bridge` 写实际宿主接口名，不是固定枚举。 |
| `folders[].type` | 常用 `nfs`、`smb`、`rsync`、`virtiofs` | 省略通常使用虚拟化平台默认方式；支持范围取决于平台和插件。 |
| `forward_agent` / `verify_host_key` | `true`、`false` | SSH Agent 转发默认关闭；主机密钥校验省略时遵循 Vagrant 设置。 |
| `port_transport` | `nat`（平台转发）、`ssh`（SSH 隧道） | 默认 `nat`；`ssh` 仅 TCP，监听宿主 `127.0.0.1`，目标为来宾回环地址。 |
| `default_ports` | `true`、`false` | 默认 `true`，启用 `8000 → 80`、`44300 → 443`；`false` 不关闭 SSH 登录。 |
| `ports[].protocol` | `tcp`、`udp` | 默认 `tcp`；仅 `nat` 支持 `udp`。`send` / `host` 是宿主端口，`to` / `guest` 是来宾端口。 |
| `ports[].via` | 省略或 `launchd` | 省略跟随 `port_transport`。`launchd` 仅限 macOS + `ssh`，宿主 TCP 端口 1–1023，直连同一固定私网 IP 和来宾端口。需先[安装双端口转发](docs/UPGRADE.md#macos-双端口配置)。 |

旧管理端另有 `vmware_fusion`、`vmware_workstation`、`hyperv`、`libvirt` 兼容分支，不代表本项目提供对应 Box。`hyperv_enable_virtualization_extensions: true` 请求开启嵌套虚拟化，`false` 或省略不设置。

### 软件源选项

`auto` 自动测速，`cn` 固定国内源，`official` 固定官方源，`tuna` 固定清华源。**单项 `mirrors` 优先于全局 `mirror`，都没写时用 `auto`；Oh My Zsh 例外。**

| 配置项 | 全部可选值 | 国内源 / 官方源 |
| --- | --- | --- |
| `mirror` | `auto`、`cn`、`official` | 全局策略，不接受 `tuna`、`gitee` 或 URL。 |
| `mirrors.apt` | `auto`、`cn`、`official`、`tuna` | 阿里云 / Ubuntu；可另选清华。 |
| `mirrors.composer` | `auto`、`cn`、`official` | 腾讯云 / Packagist。 |
| `mirrors.pip` | `auto`、`cn`、`official`、`tuna` | 阿里云 / PyPI；可另选清华。 |
| `mirrors.npm` | `auto`、`cn`、`official` | npmmirror / npm；同时配置 pnpm 和 Yarn。 |
| `mirrors.node` | `auto`、`cn`、`official` | npmmirror / nodejs.org；只影响 NVM 下载。 |
| `mirrors.go` | `auto`、`cn`、`official` | goproxy.cn / proxy.golang.org；只影响 Go 模块代理。 |
| `mirrors.ohmyzsh` | `gitee` | 固定 Gitee，不测速；安装开关是 `features.ohmyzsh`。 |

`test` 是来宾命令 `mirror test` 的参数，不是 YAML 枚举。示例见[切换软件源](#切换软件源)。

### 运行版本

| 配置项 | 可选值或格式 | 默认值与继承规则 |
| --- | --- | --- |
| `php` / `sites[].php` | `"5.6"`、`"7.0"`、`"7.1"`、`"7.2"`、`"7.3"`、`"7.4"`、`"8.0"`、`"8.1"`、`"8.2"`、`"8.3"`、`"8.4"`、`"8.5"`、`"8.6"` | 全局默认 `"8.6"`；站点省略时继承全局。Composer 随 CLI PHP 自动切换，不用另填版本。 |
| `node` / `sites[].node` | 主版本或完整版本，如 `"24"`、`"18.13.0"` | 全局默认 `"24"`；站点省略时继承全局。主版本格式允许 14–99，实际还需有对应架构的发行包。 |
| `php_settings` | `memory_limit`、`upload_max_filesize`、`post_max_size` | 默认依次为 `512M`、`256M`、`280M`。用 1–6 位正整数加大写 `M`，请求上限必须大于单文件上限。 |
| `update_composer` | `true`、`false` | 默认 `false`；`true` 在 provision 末尾更新新版 Composer，不是选择项目版本。 |

例如全局 `php: "8.6"`、`node: "24"`，某站只写 `php: "7.4"`，该项目就使用 PHP 7.4 和 Node 24。系统与 PHP 时区固定为 `Asia/Shanghai`，没有 `timezone` 配置项。

### 站点类型

`sites[].type` 省略时为 `laravel`。括号内也是可直接填写的别名。站点的 `type` 决定 `to` 的含义以及是否支持自定义入口。

| `sites[].type` 可选值 | `to` 和入口规则 |
| --- | --- |
| `laravel`（`php`）、`yii`、`symfony4` | 来宾网站根目录。支持 `index` 和 `routephp`，默认 `index.php`。 |
| `thinkphp`（`thinkphp5`、`thinkphp6`、`thinkphp8`）、`fastadmin` | 来宾网站根目录。支持两个入口字段，默认顺序 `index.html index.htm index.php`。 |
| `frontcontroller` | 来宾网站根目录。只能有一个 PHP 入口，`index` 与 `routephp` 必须相同。 |
| `apache`、`cakephp3`、`elgg`、`magento`、`modx`、`phalcon`、`pimcore`、`silverstripe`、`statamic`、`symfony2`（`symfony`）、`umi`、`wordpress`、`zf`（`apigility`、`expressive`） | 各模板使用自己的入口规则，不接受 `index` 或 `routephp`。 |
| `spa`（`vue`、`react`） | 静态构建目录。仅支持 HTML 首页，未命中时回退到第一个入口，默认 `index.html`。 |
| `static` | 静态目录。默认 `index.html index.htm`，未命中返回 404，不接受 `routephp`。 |
| `proxy`、`apache-proxy` | 后端 URL 或端口，不自动启动后端。 |
| `go`（`golang`） | 仅填本机后端端口 1–65535，不能与该站 HTTP / HTTPS 端口相同。安装 Go 另用 `features.golang`。 |
| `crystal` | 旧版特殊模板，只停止 Nginx / Apache，不生成普通站点。 |

**`routephp` 不是路由文件名。** 它指定接收动态请求的 PHP 入口，与项目有多少个路由定义文件无关。支持自定义入口的 PHP 模板可以省略它：优先取 `index` 中第一个 `.php` 文件，没有则用 `index.php`。`index` 可写成列表或空格分隔的字符串，使用相对路径，扩展名限 `.php`、`.html`、`.htm`。

### 站点开关

| 配置项 | 可选值 | 默认值与限制 |
| --- | --- | --- |
| `sites[].port` | 1–65535 | 默认 HTTP 端口 `80`。这是来宾监听端口，不等于宿主端口转发。 |
| `sites[].listen80` | `true`、`false` | 默认 `true`。Nginx 指定非 80 端口时保留 80；`false` 要求显式指定非 80 端口。Apache 和负载均衡模式不附加 80。 |
| `sites[].ssl` | 1–65535；仅 `thinkphp` 及其别名允许 `false` | ThinkPHP 默认关闭，其他模板默认 `443`，包括 `fastadmin`。开启时填端口号，不写 `true`。 |
| `sites[].wildcard` | `"yes"`、`"no"` | 默认 `"no"`。`"yes"` 生成通配证书。 |
| `sites[].use_wildcard` | `"yes"`、`"no"` | 省略跟随 `wildcard`；显式指定使用通配证书或普通证书。 |
| `sites[].schedule` | `true`、`false` | `true` 每分钟运行 `artisan schedule:run`；`false` 或省略移除该站计划。 |
| `sites[].xhgui` | `true`、`false` | 默认 `false`；开启会配置 XHGui 和 MongoDB。 |
| `load_balancer` | `true`、`false` | 全局默认 `false`；开启后默认后端 HTTP / HTTPS 端口改为 `8111` / `8112`。 |

### 功能与服务

`features` 支持映射或单项列表。`true` 启用，`false` 跳过安装（不卸载），支持参数的功能也可填映射。除默认 MySQL、自动依赖和站点需要的 FPM 外，功能按需开启。以下列出内置功能名，平台限制见[兼容性说明](docs/COMPATIBILITY.md)。

| 分类 | `features` 可用键 |
| --- | --- |
| 关系数据库 | `mysql`、`mariadb`、`postgresql`、`timescaledb` |
| 其他数据库与存储 | `mongodb`、`couchdb`、`neo4j`、`cassandra`、`influxdb`、`dragonflydb`、`eventstore`、`minio` |
| 语言和运行环境 | `golang`（别名 `go`）、`python`、`rustc`、`r-base`、`rvm`、`crystal` |
| 额外 PHP-FPM | `php5.6`、`php7.0`、`php7.1`、`php7.2`、`php7.3`、`php7.4`、`php8.0`、`php8.1`、`php8.2`、`php8.3`、`php8.4`、`php8.5`、`php8.6` |
| 搜索、日志与监控 | `elasticsearch`、`logstash`、`solr`、`meilisearch`、`grafana`、`chronograf` |
| 队列、容器与 Web | `gearman`、`rabbitmq`、`docker`、`dockstead`、`openresty`、`pm2` |
| 工具与扩展 | `ohmyzsh`、`webdriver`、`wpcli`、`ngrok`、`flyway`、`heroku`、`blackfire`、`xhprof`、`trader` |

- `mysql` 和 `mariadb` 互斥。未启用 MariaDB 且未指定 MySQL 时默认启用 MySQL。`timescaledb` 依赖 `postgresql`，`dockstead` 依赖 `docker`，缺省时自动补齐，显式关闭依赖会报错。`dragonflydb` 会停用 Redis。
- `features.phpX.Y: true` 可额外启动对应 FPM；`false` 不能禁用站点正在使用的版本。`features.trader.php` 也使用上表 PHP 版本。

| 其他配置项 | 可选值或格式 | 默认值与说明 |
| --- | --- | --- |
| `features.golang.version` | `latest` 或 `"1.x.y"` 形式的完整版本号 | 默认 `"1.27.5"`；`latest` 首次解析后锁定。 |
| `features.solr.version` | `"9.x.y"` 形式的完整版本号 | 默认 `"9.9.0"`。 |
| `features.ohmyzsh.theme` / `plugins` | 已安装的主题名 / 空格分隔的插件名 | 默认 `robbyrussell` / `git`，不是固定枚举。 |
| `features.eventstore.run_projections` | `None`、`System`、`All` | 默认 `All`。`admin_on_ext` 可写 `true` / `false`，默认 `true`。 |
| `buckets[].policy` | `none`、`download`、`upload`、`public` | 仅 MinIO。默认 `none` 关闭匿名访问；其他值分别允许匿名下载、上传、读写。 |
| `backup` | `true`、`false` | 默认 `false`；开启后在销毁前尝试备份指定数据库，不能替代独立备份。 |
| `services[]` | `enabled`、`disabled` | 值为已安装的 systemd 服务名列表，分别启动并设为自启、停止并取消自启；省略不调整。 |

## 多站点配置

在 `homestead/Homestead.yaml` 中保留原来的列表写法。下面的例子让前台和后台共享一个目录，但使用不同的域名、PHP 版本和入口文件。请先在项目中准备相应文件。

```yaml
folders:
  - map: ./example
    to: /home/vagrant/code

sites:
  - map: www.test
    to: /home/vagrant/code/public

  - map: admin.test
    to: /home/vagrant/code/public
    type: thinkphp
    php: "7.4"
    index: admin.php
    routephp: router.php
```

在支持自定义入口的 PHP 模板中：

- 两项都不写，默认使用 `index.php`。
- 只写 `index: admin.php`，首页与路由都由 `admin.php` 处理。
- 再写 `routephp: router.php`，首页仍由 `admin.php` 处理，路由改交 `router.php`。例如在 ThinkPHP 模板中，`/orders/list?page=2` 会保留旧版路径参数 `s=//orders/list` 和查询参数 `page=2`。

也可以用域名简写。下面的配置是**另一种写法**，用它替换对应区块，不要重复定义 `sites` 或 `features`。

```yaml
sites:
  www.test: /home/vagrant/code/public
  admin.test: {type: thinkphp, to: /home/vagrant/code/public, php: "7.4", index: admin.php}
  ui.test: {type: vue, to: /home/vagrant/code/dist}
  api.test: {type: go, to: 8080}

features:
  golang: true
```

`golang: true` 会在虚拟机中安装官方 Go 1.27.5、C/C++ 编译器、Make 和 pkg-config，并编译运行一个调用 C 函数的 Go 程序。`type: go` 只配置 Nginx 反向代理，需要自行启动监听 `127.0.0.1:8080` 的服务。更多示例见[站点与选装工具](docs/UPGRADE.md#自定义站点与选装工具)。

修改站点或功能后，在管理端目录运行 `vagrant provision`。修改共享目录、IP 或端口后，运行 `vagrant reload --provision`。

## 切换软件源

管理端首次 provision 会安装 `mirror`。在 `Homestead.yaml` 中使用全局 `mirror: auto`（默认），也可以在 `mirrors` 下单独覆盖：

```yaml
mirror: auto
mirrors:
  apt: cn
  pip: tuna
  npm: official
```

`apt`、`composer`、`pip`、`npm`（含 pnpm 10 和 Yarn 1）、`node`（NVM 下载源）和 `go` 支持 `auto`、`cn`、`official`。`apt` 和 `pip` 还支持 `tuna`（清华）。Oh My Zsh 固定使用 Gitee，不参与切换。PHP 第三方 APT 仓库不变。

`auto` 每个候选源测三次，先看成功次数，再比较耗时中位数，国内源在最快耗时的 115% 以内时优先。有效样本不足两次则保留原配置，下次 provision 重试。修改 YAML 后运行 `vagrant provision`，仅应用策略发生变化的工具，其他工具保留手动选择。

Composer 每轮同时检查 `laravel/installer` 与 `psr/http-client` 的索引，避免只测到一个可用的包。测速不能保证所有依赖可下载。制作 Box 时公共依赖安装失败会自动回退到官方 Packagist；开发项目不会自动重试安装，可执行 `mirror official composer` 后自行重试。

在虚拟机内以 `vagrant` 用户运行（不要加 `sudo`）：

```bash
mirror test           # 只测速，不写入
mirror auto           # 重新测速，确认后切换
mirror cn             # 切换到国内源
mirror official pip   # 仅将 pip 切回官方源
mirror tuna apt       # 仅将 Ubuntu 源切换到清华
```

切换 NVM 下载源后重新登录终端。项目级配置和环境变量仍可能覆盖用户级源。

## 项目自动切换

交互式 Bash / Zsh 按当前目录匹配最深的项目根，使用 `sites[].php` 与 `sites[].node`，省略时继承全局 `php`、`node`，默认 8.6、24。离开项目恢复全局值。相同目录有冲突时会警告并使用全局 CLI 默认值，站点 FPM 不变。`composer` 随当前 PHP 自动选择：低于 7.2.5 使用 2.2.34，否则使用 2.11.4。`composer22`、`composer211` 可显式指定。非交互任务直接指定解释器和版本。首次下载其他 Node 版本需要网络和对应架构的官方二进制。

ThinkPHP 默认仅 HTTP，保留旧版 `s=//路径` 语义。指定独立 HTTP 端口时 Nginx 默认也监听 80，`listen80: false` 可关闭附加监听。PHP 上限及选装示例见[配置样本](homestead/Homestead.yaml.example)。镜像不包含邮件测试服务。

## 切换 PHP 版本

进入 `vagrant ssh` 后执行：

```bash
php74            # 同步切换 php、phpize、php-config
php -v
php86            # 切回 PHP 8.6
php7.4 artisan   # 仅本次命令使用 PHP 7.4
```

命令行版本与各站点的 PHP-FPM 版本相互独立。旧用户请先阅读[迁移指南](docs/UPGRADE.md)，不要直接复制旧的 `.vagrant`、SSH 私钥或数据库目录。

## 验证范围与已知限制

截至 2026 年 12 月 29 日，**ARM64 + Parallels** 已从本地 15.0.1 Box 创建新虚拟机，验证了 13 组 PHP CLI/FPM、上海时区、HTTPS 多站点、MySQL 连接、Composer 自动切换、重复配置和重启。其余五个架构与平台组合仅通过 Packer 模板校验，尚未完成实机验收。

- 15.0.1 由 Packer 自动封装，Vagrant 导入和核心验收通过。封装前曾人工中止一次卡住的公钥下载，由脚本回退到备用源。源码已补总超时，尚未从零复验该超时自动触发。
- PHP 8.6 对应的 Xdebug 为预发布版本，默认关闭。选装脚本和站点模板没有全部逐项实测，详见[兼容性说明](docs/COMPATIBILITY.md)。
- 在项目根目录运行 `bash "tests/check.sh"` 可执行不启动虚拟机的检查。初始化 Packer 插件后，使用 `bash "tests/check.sh" --packer` 额外检查六组模板。实机测试会创建新虚拟机，操作前请阅读[验收记录](docs/VERIFICATION.md)。

## 项目结构与致谢

| 目录 | 内容 |
| --- | --- |
| [`homestead/`](homestead/) | Vagrant 管理端、[配置模板](homestead/resources/Homestead.yaml)、站点与选装脚本 |
| [`settler/packer/`](settler/packer/) | Ubuntu 自动安装和各平台 Packer 模板 |
| [`settler/noble/`](settler/noble/) | 来宾系统初始化、PHP 软件包清单与镜像验证 |
| [`tests/`](tests/) | 配置检查、模板测试和虚拟机集成验收 |

感谢 Laravel Homestead、Laravel Settler 和 Chef Bento 的维护者与贡献者。项目保留了 [Homestead 的 MIT 许可证](homestead/LICENSE.txt)、[Settler 的 MIT 许可证](settler/LICENSE.txt) 和 [Bento 的 Apache 2.0 许可证](settler/packer/bento/LICENSE)。上游提交与归档摘要见[技术基线](spec/SPEC.md)。

欢迎通过 Issue 分享复现步骤、宿主架构、虚拟化平台和脱敏后的最小配置。请勿上传私钥、访问令牌、数据库备份或完整的个人配置。
