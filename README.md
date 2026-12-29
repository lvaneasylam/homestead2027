# Homestead 2027

**沿用 Laravel Homestead 的使用方式，用 AI 辅助更新开发环境。** 还是那份 `Homestead.yaml`，还是 `vagrant up`，现在可以在同一台 Ubuntu 24.04 LTS 虚拟机里同时运行 PHP 5.6 的老项目和 PHP 8.6 的新项目。

[快速开始](#快速开始) · [多站点配置](#多站点配置) · [从旧版迁移](docs/UPGRADE.md) · [选装功能](docs/COMPATIBILITY.md) · [构建指南](docs/BUILD.md) · [验收记录](docs/VERIFICATION.md)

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

**本项目分发源码和构建脚本，由用户在自己的电脑上制作 Box，再用 Box 创建开发虚拟机。** 不需要开通云主机、对象存储、GitHub Actions 或镜像仓库。仍需本地硬件、网络以及所选虚拟化软件的合法授权。

以下以 **Apple Silicon Mac + Parallels Desktop** 为例。第一次使用请先看[从源码创建本地 Box](docs/BUILD.md#从源码创建本地-box)，里面有工具检查、构建命令、成功标志和失败恢复。使用已有 Box 时只需要 Vagrant 2.4+、`vagrant-parallels` 和可用的 `prlctl`，不需要 Packer。

从 [GitHub Releases](https://github.com/lvaneasylam/homestead2027/releases/latest) 下载 `homestead2027-v15.x.y.zip` 和 `SHA256SUMS`，在下载目录执行 `shasum -a 256 -c SHA256SUMS`，看到 `OK` 后解压。校验文件对应同一版本的命名附件，不适用于 GitHub 自动生成的 `Source code (zip)`。

### 1. 准备本地 Box

**源码不包含 `.box` 镜像。** `local/homestead2027` 是本地注册名，不是可自动下载的公共镜像地址。在项目根目录执行 `vagrant box list`，根据结果选择一种方式：

- **已注册** `local/homestead2027` 15.0.1（Parallels、ARM64）：直接进入第 2 步。
- **要重新制作模板**：参见[选择构建模式](docs/BUILD.md#选择构建模式)，区分全量安装、复用下载缓存和从已验收的本地 Box 更新脚本。日常配置变更不需要重新打包。
- **只有源码**：在独立源码目录准备好[构建依赖](docs/BUILD.md#先决条件)后，执行 `bash "settler/release.sh" parallels`。它只在本机制作、导入和测试 Box，**不会上传或发布**。看到 `PASS: parallels` 后进入第 2 步，不要再重复导入。
- **已有可信的 `.box` 文件**：先核对提供方的 SHA256，再将文件放到 `builds/` 下，按下面的命令生成本机元数据并导入。不要复用其他电脑上的 `.box.json`，其中包含绝对路径。

```bash
ruby "settler/metadata.rb" "builds/homestead-15.0.1-arm64-parallels.box" parallels arm64
vagrant box add "$PWD/builds/homestead-15.0.1-arm64-parallels.box.json" --provider parallels --box-version 15.0.1
```

### 2. 启动示例站点

从项目根目录进入管理端。`init.sh` 仅适用于没有个人配置的新目录；已有 `Homestead.yaml` 时跳过初始化。首次启动需联网，样本默认安装 MySQL 并创建本地示例库。先确认 `192.168.56.57` 未被占用。

```bash
cd "homestead"
bash "init.sh"
vagrant validate
vagrant up --provider parallels
vagrant ssh -c 'curl -fsS https://homestead2027.test/'
```

预期输出类似 `Homestead 2027 / PHP 8.6.1 / fpm-fcgi`。这条命令在虚拟机内访问示例站点，无需修改宿主机的 hosts 或信任证书。默认 IP 为 `192.168.56.57`，可用 `vagrant port` 查看 provider 的端口映射。要在域名失效时用 `127.0.0.1:80` 或 `127.0.0.1:85` 打开同一站点，见 [macOS 双端口配置](docs/UPGRADE.md#macos-双端口配置)。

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
