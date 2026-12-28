# Homestead 2027

**沿用 Laravel Homestead 的使用方式，用 AI 辅助更新开发环境。** 还是那份 `Homestead.yaml`，还是 `vagrant up`，现在可以在同一台 Ubuntu 24.04 LTS 虚拟机里同时运行 PHP 5.6 的老项目和 PHP 8.6 的新项目。

[快速开始](#快速开始) · [多站点配置](#多站点配置) · [从旧版迁移](docs/UPGRADE.md) · [选装功能](docs/COMPATIBILITY.md) · [构建指南](docs/BUILD.md) · [验收记录](docs/VERIFICATION.md)

## 为什么继续做 Homestead？

维护老项目时，换一套开发环境往往比改业务代码更费时间。多个项目可能依赖不同的 PHP 版本，有的用 `index.php`，有的用自定义后台入口，还有的需要单独的路由文件。这个项目想保留过去已经用顺手的配置，让这些项目还能在新系统上一起跑。

[Laravel Homestead](https://github.com/laravel/homestead) 于 2025 年 6 月 5 日归档。我们以其最后一个正式发行版 [v15.0.3](https://github.com/laravel/homestead/releases/tag/v15.0.3) 和 [Laravel Settler](https://github.com/laravel/settler) 为基础，结合原有的多站点配置，在 AI 辅助下更新了 Ubuntu 构建流程、PHP 多版本管理、扩展安装和站点模板，并补充了自动化测试。实际构建中遇到的 Parallels 共享目录驱动、旧版 PHP 连接 MySQL 等兼容问题，也通过虚拟机复测进行验证。

**这是独立维护的非官方续作，不是 Laravel 官方新版本。** `2027` 是项目名称；下表是本项目当前开发版的实测基线，不代表上游版本号或所有软件的最新补丁。

| 项目 | 当前版本或范围 |
| --- | --- |
| Vagrant 管理端 | `16.0.0-dev` |
| 本地 Box | `local/homestead2027`，版本 `15.0.0` |
| 来宾系统 | Ubuntu Server 24.04.5 LTS，Linux 6.8 |
| PHP | 5.6、7.0–7.4、8.0–8.6，共 13 个版本；默认 8.6，实测 8.6.1 |
| 常用工具 | Nginx、Composer 2、Node.js 24、Redis、Memcached、Mailpit |
| 按需配置 | 默认首次启动安装 MySQL 8.0；Go、Docker、MongoDB 等可单独启用 |

> 仅用于隔离的本地开发。环境中含已停止安全维护的旧版 PHP、开发用默认口令及 MySQL 兼容认证配置，不要将虚拟机或数据库暴露到公网。

## 快速开始

以下示例适用于已实测的 **Apple Silicon Mac + Parallels Desktop**。需要 Vagrant 2.4+、`vagrant-parallels` 和可用的 `prlctl`。首次配置数据库或安装选装功能时需要联网。

### 1. 准备本地 Box

**源码不包含 `.box` 镜像。** `local/homestead2027` 是本地注册名，不是可自动下载的公共镜像地址。在项目根目录执行 `vagrant box list`，根据结果选择一种方式：

- **已注册** `local/homestead2027` 15.0.0（Parallels、ARM64）：直接进入第 2 步。
- **只有源码**：按照[构建指南](docs/BUILD.md)准备 Packer 和插件，构建并导入与宿主匹配的 Box。请在独立目录操作，避免覆盖旧环境。
- **已有可信的 `.box` 文件**：先核对提供方的 SHA256，再将文件放到 `builds/` 下，按下面的命令生成本机元数据并导入。不要复用其他电脑上的 `.box.json`，其中包含绝对路径。

```bash
ruby "settler/metadata.rb" "builds/homestead-15.0.0-arm64-parallels.box" parallels arm64
vagrant box add "$PWD/builds/homestead-15.0.0-arm64-parallels.box.json" --provider parallels --box-version 15.0.0
```

### 2. 启动示例站点

从项目根目录进入管理端。`init.sh` 只需在首次使用时执行一次。

```bash
cd "homestead"
bash "init.sh"
vagrant validate
vagrant up --provider parallels
vagrant ssh -c 'curl -fsS https://homestead2027.test/'
```

预期输出类似 `Homestead 2027 / PHP 8.6.1 / fpm-fcgi`。这条命令在虚拟机内访问示例站点，无需修改宿主机的 hosts 或信任证书。默认 IP 为 `192.168.56.57`，如有端口冲突，可用 `vagrant port` 查看实际映射。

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
- 再写 `routephp: router.php`，首页仍由 `admin.php` 处理，路由改交 `router.php`。例如在 ThinkPHP 模板中，`/orders/list?page=2` 会保留路径参数 `s=/orders/list` 和查询参数 `page=2`。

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

`golang: true` 会在虚拟机中安装 Go、C/C++ 编译器、Make 和 pkg-config，并编译运行一个调用 C 函数的 Go 程序。`type: go` 只配置 Nginx 反向代理，需要自行启动监听 `127.0.0.1:8080` 的服务。更多示例见[站点与选装工具](docs/UPGRADE.md#自定义站点与选装工具)。

修改站点或功能后，在管理端目录运行 `vagrant provision`。修改共享目录、IP 或端口后，运行 `vagrant reload --provision`。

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

截至 2026 年 12 月 28 日，**ARM64 + Parallels** 已从本地 Box 创建新虚拟机，验证了 13 组 PHP CLI/FPM、HTTPS 多站点、MySQL 连接、ThinkPHP 自定义入口、Go/CGO 编译、重复配置和重启。其余五个架构与平台组合仅通过 Packer 模板校验，尚未完成实机验收。

- 本次实测镜像在 Packer 重试后由保留的虚拟机手动封装，再通过 Vagrant 导入验收。尚未验证全流程无人值守构建。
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
