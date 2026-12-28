# 构建、验证与安装

**如果 `vagrant box list` 显示已注册 `local/homestead2027` 15.0.0 且架构及 provider 匹配，可直接跳到「使用新环境」。** 源码不包含镜像。将镜像复制到另一台匹配的 Mac 时，也需要配套的 `homestead/` 管理端，包含本次 MySQL 兼容配置。首次启动需要联网安装数据库。

## 先决条件

- 原生 ARM64 或 AMD64，Bash、Ruby（含 minitest）、Python 3.9+、shasum、Vagrant 2.4+、Packer 1.11+（本次为 1.16.3）。使用可访问 Ubuntu、Sury、GitHub、Composer、npm、Node.js 的网络。构建机为 4 vCPU、6144 MiB、64 GiB 动态盘，验收机会另占空间。确保 192.168.56.57 与 192.168.56.58 未被占用。
- Packer 优先使用 `builds/tools/packer`，否则查找 PATH。插件目录固定在 `builds/tools/plugins`，不使用用户全局插件目录。源码包不包含 Packer 或商业虚拟化软件。其他机器上先自行安装匹配平台的 Packer。Apple Silicon 不要在 Rosetta 终端构建 AMD64。

| 构建目标 | Vagrant provider | 宿主前提 |
|---|---|---|
| parallels | parallels | macOS、Parallels Desktop（具备命令行支持）、prlctl、vagrant-parallels |
| virtualbox | virtualbox | VBoxManage、匹配架构的 VirtualBox 及 Guest Additions；ARM64 为实验目标 |
| vmware | vmware_desktop | Fusion / Workstation、vmrun、Vagrant VMware Utility、vagrant-vmware-desktop；ARM64 用 Fusion |

## 分步构建

在新的源码目录根部执行。把 `parallels arm64` 改成目标平台、架构。`init` 下载本地插件，`validate` 不启动机器，`build` 才开始构建。六个组合均可执行 validate，禁止跨架构 build。仅验证时使用独立输出路径，不影响已有镜像。若 `builds/` 下已有同名官方 ISO，模板优先读取它并检查 SHA256。

```bash
bash "settler/build.sh" init
bash "tests/check.sh" --packer
bash "settler/build.sh" build parallels arm64
```

Packer 校验 ISO 的 SHA256 → 自动安装和来宾工具 → PHP 与服务 → 逐版本 FastCGI 探测 → 清理并封装。`builds/homestead-15.0.0-arm64-parallels.box` 是镜像，旁边的 `.box.json` 指向本机绝对路径且含 SHA256。**不要直接用 `--name` 添加裸文件**，否则版本可能变成 `0`。若文件移到另一台机器，先校验交付时的摘要，再按新路径重新生成元数据。

```bash
ruby "settler/metadata.rb" "builds/homestead-15.0.0-arm64-parallels.box" parallels arm64
vagrant box add "$PWD/builds/homestead-15.0.0-arm64-parallels.box.json" --provider parallels --box-version 15.0.0
ruby "tests/smoke.rb" parallels
```

每个组合各用独立的 `.box.json`。不要加 `--force`。若 Box 已导入，核对 `vagrant box list` 中名称、版本、架构与 provider 后，只重跑 smoke。`release.sh` 将以上步骤串联，完整通过后才写 `.box.verified.sha256`。这只是核心运行验收，不是所有第三方插件认证。失败时检查 `builds/integration-*`，用该目录的 `vagrant status` 查看，必要时手动 `vagrant halt`；不要对已有机器执行销毁操作。生成目录冲突时构建会停止，不自动替换文件。

## 使用新环境

在 Box 已导入的主机上，进入独立的新项目目录执行一次 `init`，确认 YAML 的 `provider` 与导入的 box 一致。示例默认是 Parallels。

```bash
cd "homestead"
bash "init.sh"
vagrant validate
vagrant up --provider parallels
vagrant ssh -c 'php -v; php5.6 -v; php8.6 -m'
vagrant ssh -c 'curl -fsS https://homestead2027.test/'
```

预计响应为 `Homestead 2027 / PHP 8.6.x / fpm-fcgi`。客户端也可以使用 `curl -H 'Host: homestead2027.test' http://127.0.0.1:8000/`，若自动端口改号请查看 `vagrant port`。该方式不需要在宿主上信任来宾 CA。Mailpit 默认只监听虚拟机回环，可用 `vagrant ssh -- -L 8025:127.0.0.1:8025`。

## 维护

Parallels Tools 19.1.0.54729 的 ARM64 共享目录驱动在 6.8 内核上需要兼容处理。`settler/packer/bento/guest_tools_parallels.sh` 只对匹配版本、架构、内核及两个文件摘要的来宾临时副本适配；不会改写宿主软件。升级 Tools 或内核后需重新验收共享目录和重启。

PHP 软件源按构建时的候选补丁更新；最低 PHP 8.6.1。升级前重新检查包索引和扩展版本。签名钥匙包、ISO、Mailpit、Node.js、Vagrant 公钥摘要变更会中断构建；核对上游后再更新，不能跳过。APT、Composer 和 npm 不是完全冻结的快照。构建机内 `/etc/homestead/packages.tsv` 记录安装清单。临时使用的测试站点只属于测试 VM；不要把测试脚本复制到业务环境执行。
