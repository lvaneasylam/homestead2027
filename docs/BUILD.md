# 从源码创建本地 Box

**Box 是虚拟机模板，不是日常开发机。** 用户从源码在本机制作一次 Box，导入本机的 Vagrant 后，再由 `homestead/` 中的配置创建自己的开发机。平时开关机、换站点都不用重做 Box。

这个流程不需要云端构建、对象存储、镜像托管账号或上传密钥。`release.sh` 名字里的 release 表示本地打包验收，不会向 GitHub 发布任何内容。下载系统和依赖会用到网络，虚拟化软件的授权、网络和硬件费用由使用者自行确认。

| 你手头有什么 | 从哪里开始 |
| --- | --- |
| 只有项目源码（首次安装） | 准备下方工具，按[本地构建](#本地构建)执行，再[创建开发机](#使用新环境)。 |
| 本机已有 `local/homestead2027` 15.0.1，架构和 provider 均匹配 | 直接[创建开发机](#使用新环境)，无需安装 Packer 或重复构建。 |
| 已有来自可信来源的 `.box` 和校验值 | 核对来源与 SHA256，按[导入已有镜像](#导入已有镜像)执行。不要复制别人的 `.vagrant/`。 |

## GitHub 源码发布（维护者）

推荐在 **Actions → Source release → Run workflow** 选择 `main`，输入未使用的版本号（如 `v15.0.1`），确认源码中的默认版本与预期一致。工作流不改写版本号。GitHub 先运行项目测试和三种 provider × 两种架构的模板校验，通过后再从同一个提交生成源码 ZIP、`SHA256SUMS` 和正式 Release。失败时查看运行日志，不要重复使用已发布的版本号。

如果直接在 Releases 页面发布，`published` 事件也会校验该标签并追加上述附件，不覆盖同名文件。此时 Release 已经可见，校验失败不会撤回它。两种方式都不构建、上传或托管 `.box`，也不启动本地虚拟机。下载用户不需要配置 Actions。

## 先决条件

- 原生 ARM64 或 AMD64，Bash、Ruby（含 minitest）、Python 3.9+、shasum、Vagrant 2.4+、Packer 1.11+（本次为 1.16.3）。使用可访问 Ubuntu、Sury、GitHub、Composer、npm、Node.js 的网络。构建机为 4 vCPU、6144 MiB、64 GiB 动态盘，验收机会另占空间。确保 192.168.56.57 与 192.168.56.58 未被占用。
- Packer 优先使用 `builds/tools/packer`，否则查找 PATH。插件目录固定在 `builds/tools/plugins`，不使用用户全局插件目录。源码包不包含 Packer 或商业虚拟化软件。其他机器上先自行安装匹配平台的 Packer。Apple Silicon 不要在 Rosetta 终端构建 AMD64。

| 构建目标 | Vagrant provider | 宿主前提 |
|---|---|---|
| parallels | parallels | macOS、Parallels Desktop（具备命令行支持）、prlctl、vagrant-parallels |
| virtualbox | virtualbox | VBoxManage、匹配架构的 VirtualBox 及 Guest Additions；ARM64 为实验目标 |
| vmware | vmware_desktop | Fusion / Workstation、vmrun、Vagrant VMware Utility、vagrant-vmware-desktop；ARM64 用 Fusion |

## 本地构建

### 1. 获取源码并检查本机

从项目仓库下载完整源码 ZIP 并解压到**新目录**，或使用已有的干净源码副本。不要只下载 `homestead/` 子目录。下文以 Apple Silicon Mac + Parallels 为例。在终端进入解压目录（路径换成你的实际路径），确认可以看到 `settler/`、`tests/` 和 `homestead/`：

```bash
cd "$HOME/code/homestead2027"
ls "settler/release.sh" "tests/check.sh" "homestead/Vagrantfile" "homestead/scripts/hs-mirror.py" "homestead/scripts/timezone.sh"
uname -m
df -h .
```

Apple Silicon 原生终端应返回 `arm64`。先安装并启动支持命令行的 Parallels Desktop，再安装与本机架构匹配的 Vagrant、Packer、Ruby 和 Python。下列检查应分别输出版本号或命令路径；若某项缺失，补齐后再继续：

```bash
command -v bash shasum prlctl
ruby -v
ruby -rminitest -e 'puts Minitest::VERSION'
python3 --version
vagrant --version
if [ -x "builds/tools/packer" ]; then "builds/tools/packer" version; else packer version; fi
vagrant plugin list
vagrant box list
```

如果插件列表没有 `vagrant-parallels`，在确认允许向本机 Vagrant 安装插件后执行一次 `vagrant plugin install vagrant-parallels`。安装 Vagrant 插件与 `settler/build.sh init` 下载 Packer 插件是两件事，不能相互替代。

Parallels 的无人值守配置通过 `cidata` 光盘提供，不依赖宿主 VPN 的 HTTP 路由。ARM64 构建还会在 `builds/` 生成约 3.6 GiB 的 `.autoinstall.iso` 副本，避免按键错过 GRUB 倒计时。脚本先验证官方 ISO 的 SHA256，再在副本中加入 `autoinstall` 并同步内部校验清单，Packer 另行验证副本的固定 SHA256。不会修改官方原件。**副本仅用于空白构建机，会自动分区和安装，不能用于有数据的机器。**

### 2. 在本机制作、导入并验收

确认本地没有同名同版本 Box、没有占用 `192.168.56.58` 的设备。验收会新建一台使用示例代码的虚拟机，在其中安装 MySQL、创建 `homestead` 测试库并重启。不要从旧项目的管理目录执行。**本节与后面的分步构建二选一**。

```bash
# 在项目根目录执行；不需要 sudo，构建过程中保持联网、不要让电脑休眠。
bash "settler/release.sh" parallels
```

脚本按宿主 CPU 自动选择 `arm64` 或 `amd64`。其他平台把末尾参数换成 `virtualbox` 或 `vmware`（不是 `vmware_desktop`）。目前只有 ARM64 + Parallels 有实机记录；15.0.1 由 Packer 完成封装，但公钥下载回退曾需人工干预，详见[验收记录](VERIFICATION.md)。

**如何判断完成？** 命令成功退出，最后看到 `PASS: parallels`，且下列检查通过：

```bash
vagrant box list
shasum -a 256 -c "builds/homestead-15.0.1-arm64-parallels.box.verified.sha256"
```

列表应有 `local/homestead2027`、`parallels`、`15.0.1`、`arm64`，校验应输出 `OK`。验收机停机保留，不是开发机。接下来[创建开发机](#使用新环境)，**不用再执行下方构建或导入命令**。

## 选择构建模式

**只改站点、PHP 选择或镜像源，不用打包**。已有开发机在 `homestead/` 内运行 `vagrant provision` 即可。需要制作新模板时，`release.sh` 的第二个参数指定模式，第三个参数是目标版本，默认 `full 15.0.1`。以下命令三选一，示例 `15.0.2` 不是已发布版本，使用前检查本机已有文件、已注册版本和 `.58` 地址。

| 模式 | 命令 | 适用范围 |
| --- | --- | --- |
| `full` | `bash "settler/release.sh" parallels full 15.0.2` | 从 ISO 安装，不读上次软件包缓存，完成后生成缓存。首次构建、更新内核和基础依赖时使用。 |
| `cached` | `bash "settler/release.sh" parallels cached 15.0.2` | 仍从 ISO 全新安装，只复用可校验的下载文件。没有缓存时按冷启动处理。 |
| `upgrade` | `bash "settler/release.sh" parallels upgrade 15.0.2` | 仅 Parallels。以本机已验收的 15.0.1 模板为底，更新 PHP 切换脚本、运行时配置、时区、别名、数据库管理脚本和 `mirror`，再验证并重新封装。不做系统发行版、内核或 PHP 大版本升级。 |

`full` 和 `cached` 按架构保存 `builds/cache/noble-<架构>.tar`。构建机重新刷新 APT 索引，按包名、版本、架构及 SHA256 匹配 `.deb`；Node 和两版 Composer 按脚本固定摘要校验。未命中或摘要不符则重新下载。不会缓存宿主项目、用户凭据或 APT 索引。安装器和 Composer、npm 的依赖解析仍需联网。选装 Go 在开发机配置时另外使用 `homestead/.cache/`，共享目录不可写时跳过写缓存。不要提交缓存。旧版构建未导出下载缓存，不能凭已有 `.box` 直接命中。

`upgrade` 要求 `builds/homestead-15.0.1-<架构>-parallels.box` 与同路径的 `.verified.sha256` 可信且齐全；Vagrant 以本地文件 URL 和摘要单独导入 `local/upgrade-…`，在 `builds/upgrade-…` 建立非链接克隆。不挂载 `/vagrant`、不转发 SSH agent、不读取开发机 YAML。准备独立导入、完整克隆及输出所需的磁盘空间。完成后保留隔离的导入和关机模板机，失败时先查看该目录的 `vagrant status`，勿从开发机目录执行封装脚本。此模式仍需联网获取经校验的 Vagrant 引导公钥。

只制作不导入时，可使用 `bash "settler/build.sh" cached parallels arm64 15.0.2`，其中 `cached` 可替换为 `full` 或 `upgrade`，旧命令 `build` 等同 `full`。分步导入时同步替换文件名和 `--box-version`，使用 `HS_SMOKE_VERSION=15.0.2 ruby "tests/smoke.rb" parallels` 验收该版本。新建开发机需显式设置 `version: "15.0.2"`，已有机器不会自动切换模板。不要复用旧版本号或并发构建同一输出。

## 分步构建

在新的源码目录根部执行。把 `parallels arm64` 改成目标平台、架构。`init` 下载本地插件，`validate` 不启动机器，`build` 才开始构建。六个组合均可执行 validate，禁止跨架构 build。仅验证时使用独立输出路径，不影响已有镜像。若 `builds/` 下已有同名官方 ISO，模板优先读取它并检查 SHA256。

```bash
bash "settler/build.sh" init
bash "tests/check.sh" --packer
bash "settler/build.sh" build parallels arm64
```

Packer 校验 ISO 的 SHA256 → 自动安装和来宾工具 → PHP 与服务 → 逐版本 FastCGI 探测 → 清理并封装。`builds/homestead-15.0.1-arm64-parallels.box` 是镜像，旁边的 `.box.json` 指向本机绝对路径且含 SHA256。继续执行下面的导入和验收。分步流程不会自动写 `.verified.sha256`。

## 导入已有镜像

若镜像来自另一台机器，先用 `shasum -a 256 "builds/homestead-15.0.1-arm64-parallels.box"` 与可信来源的摘要逐字比对，不一致就停止。确保文件名、版本、架构及 provider 匹配。只在镜像移动过或缺少元数据时运行下面第一行；本机分步构建已生成它。**不要直接用 `--name` 添加裸文件**，否则版本可能变成 `0`。

```bash
ruby "settler/metadata.rb" "builds/homestead-15.0.1-arm64-parallels.box" parallels arm64
vagrant box add "$PWD/builds/homestead-15.0.1-arm64-parallels.box.json" --provider parallels --box-version 15.0.1
ruby "tests/smoke.rb" parallels
```

每个组合各用独立的 `.box.json`。不要加 `--force`。若 Box 已导入，核对 `vagrant box list` 中名称、版本、架构与 provider 后，只重跑 smoke。`release.sh` 将以上步骤串联，完整通过后才写 `.box.verified.sha256`。这只是核心运行验收，不是所有第三方插件认证。失败时检查 `builds/integration-*`，用该目录的 `vagrant status` 查看，必要时手动 `vagrant halt`；不要对已有机器执行销毁操作。生成目录冲突时构建会停止，不自动替换文件。

核心验收使用 13 个独立示例目录，检查站点、时区、MySQL、Bash 的目录切换与 Composer 兼容版本。再将站点减至一个，先重新配置、再普通重启，检查已删除的项目是否回到全局版本。可选的 `ruby "tests/smoke.rb" parallels --extras` 会**另建一台机器**，额外安装 Go、Gitee 版 Oh My Zsh 和项目 Node 18.13.0，并检查 Zsh、ThinkPHP 路由及双端口。运行前同样要确认 `.58` 空闲；只想生成配置时加 `--prepare`。

## 使用新环境

在已经导入 Box 的主机上，从项目根目录进入管理端。第一次只用自带示例，不用准备业务代码、SSH 私钥或数据库备份。

```bash
cd "homestead"
if [ ! -f "Homestead.yaml" ] && [ ! -f "Homestead.json" ]; then bash "init.sh"; fi
```

打开 `Homestead.yaml`，按[带注释的样本](../homestead/Homestead.yaml.example)核对：

- `box: local/homestead2027`、`version: "15.0.1"`，`provider: parallels` 与导入结果一致。VMware 此处写 `vmware_desktop`。多实例必须使用独立管理目录、不同 `name` 和空闲 `ip`，不要复制旧机状态。
- 保留 `folders` 的 `./example` 和 `sites` 的 `homestead2027.test`。默认端口转发如有冲突，可设置 `default_ports: false`，仍能通过下面的 SSH 命令验收。
- `mirror: auto` 在开发机首次配置时测速，国内优先；固定国内或官方源分别写 `cn`、`official`。该设置**不改变之前制作 Box 时的下载源**。项目没有要求开通公共镜像托管服务。
- 默认安装 MySQL 8.0 并创建本地示例库。只试 Web 时，在现有 `features` 列表中启用 `- mysql: false`，将整个 `databases` 列表替换为 `databases: []`。不要重复写顶层键。

保存后仍在 `homestead/` 目录运行。先检查 `vagrant status`，首次应为 `not created`；若已经关联其他机器，先停止操作并核对目录。

```bash
vagrant validate
vagrant status
vagrant up --provider parallels
vagrant ssh -c 'php -v; php5.6 -v; php8.6 -m'
vagrant ssh -c 'command -v mirror && mirror cn --dry-run'
vagrant ssh -c 'curl -fsS https://homestead2027.test/'
```

预计响应为 `Homestead 2027 / PHP 8.6.x / fpm-fcgi`。客户端也可以使用 `curl -H 'Host: homestead2027.test' http://127.0.0.1:8000/`，若自动端口改号请查看 `vagrant port`。该方式不需要在宿主上信任来宾 CA。本版不安装邮件测试服务，不需要 8025。

## 日常使用与失败恢复

| 情况 | 下一步 |
| --- | --- |
| 下班关机、次日启动 | 在 `homestead/` 执行 `vagrant halt`，下次 `vagrant up`。不要重复运行 `release.sh` 或 `init.sh`。 |
| 来宾已启动，但首次配置中断或 `mirror` 不存在 | 确认脚本齐全，先排查报错的源、网络或挂载，再在 `homestead/` 运行 `vagrant provision`。不要重做 Box。 |
| 改了站点、软件源或网络 | 站点或源变更运行 `vagrant provision`；IP、转发、共享目录变更运行 `vagrant reload --provision`。 |
| 找不到 `local/homestead2027` 或尝试从外网下载它 | 先看 `vagrant box list`。名称、版本、架构和 provider 必须都对；缺少本地 Box 时先构建或导入。 |
| 构建出现 `Output exists` 或 `Output already exists` | 不覆盖现有产物。已有完整 `.box` 则核验后继续导入；若只有未完成的构建目录，保留日志并在新的干净源码目录排查重试。 |
| Box 已导入但验收失败 | 在日志指定的 `builds/integration-*` 实际目录执行 `vagrant status`，排除报错并确认旧验收机停机、`.58` 空闲后，再从项目根目录运行 `ruby "tests/smoke.rb" parallels`。 |
| 官方 ISO 找不到或校验失败 | 查看 `settler/packer/noble.pkr.hcl` 的版本和架构。可将可信且匹配的 ISO 放入 `builds/`（本例为 `ubuntu-24.04.5-live-server-arm64.iso`）。不要跳过摘要校验。 |

## 维护

Parallels Tools 19.1.0.54729 的 ARM64 共享目录驱动在 6.8 内核上需要兼容处理。`settler/packer/bento/guest_tools_parallels.sh` 只对匹配版本、架构、内核及两个文件摘要的来宾临时副本适配；不会改写宿主软件。升级 Tools 或内核后需重新验收共享目录和重启。

PHP 软件源按构建时的候选补丁更新；最低 PHP 8.6.1。升级前重新检查包索引和扩展版本。签名钥匙包、ISO、NVM、Node.js、Vagrant 公钥摘要变更会中断构建；核对上游后再更新，不能跳过。APT、Composer 和 npm 不是完全冻结的快照。构建机内 `/etc/homestead/packages.tsv` 记录安装清单。临时使用的测试站点只属于测试 VM；不要把测试脚本复制到业务环境执行。
