# 验证记录 · 2026-12-28

宿主：macOS ARM64，Parallels Desktop 19.1.0.54729，Vagrant 2.4.0，vagrant-parallels 2.4.1，项目内 Packer 1.16.3。仅此组合生成了 Box。其余五个组合没有生成或启动镜像。

## 构建与验收

`local/homestead2027` 15.0.0（parallels/arm64），文件名 `homestead-15.0.0-arm64-parallels.box`。SHA256：`e3631286810efecf3a3a3bc7daad2a4539567fe9ede8b747fb2f073476816b7d`。

构建中需要重试。Packer 完成来宾验证、封装前清理、关机及压缩后仍返回此前的退出码 100，未执行自动打包。此次将保留的 `.pvm` 与 `metadata.json`、`Vagrantfile` 手动封装，再用 `settler/metadata.rb` 生成外部元数据。Vagrant 校验 SHA256 后正常导入。**这不代表 `release.sh` 已经从头到尾无干预通过。**

第一台测试机发现 PHP 5.6 无法识别默认 MySQL 8.0 握手。对应修复位于管理端 `homestead/scripts/features/mysql.sh`，不是在测试机中手改数据库。通过该管理端重新配置后，13 个站点全部返回各自的版本。第二台从同一 Box 新建，使用独立的 `./example` 共享目录，对应 `/home/vagrant/code`。测试脚本不访问原 Homestead 机器或业务数据库。

| 项目 | 实测结果 |
|---|---|
| Packer HCL | fmt 检查通过；parallels、virtualbox、vmware 分别传入 arm64 和 amd64，6/6 validate 成功 |
| Vagrant | 生成 13 站点配置；Parallels validate 成功；VirtualBox 缺 VBoxManage，VMware 未注册 vmware_desktop，无法完成另两个 provider 校验 |
| Ubuntu | ARM64 ISO 通过 SHA256 校验，安装 Ubuntu Server 24.04.5 LTS，6.8.0-163-generic。DKMS 已安装 Parallels Tools，`prl_fs` 共享挂载正常 |
| PHP 软件包 | 两架构的 Noble 索引各有 13 × 39 = 507 个指定包名。ARM64 来宾构建清单 `builds/arm64-parallels-packages.tsv` 实际匹配 507/507；AMD64 仅检查索引 |
| PHP 运行时 | 5.6.40、7.0.33、7.1.33、7.2.34、7.3.33、7.4.33、8.0.30、8.1.34、8.2.37、8.3.38、8.4.29、8.5.14、8.6.1。13 组 CLI、phpize、php-config、FastCGI、核心扩展与临时加载 Xdebug 均通过。PHP 8.6 对应 Xdebug 3.6.0~alpha1，默认关闭 |
| 服务和工具 | Nginx 与 Apache 配置检查，Redis PONG，Mailpit HTTP，Memcached、Supervisor、Cron 活跃状态。Composer 2.11.4，Node 24.24.0，npm 11.21.3，Yarn 1.22.22，pnpm 10.34.10 |
| MySQL | 首次配置安装 Ubuntu MySQL 8.0.46，13 版 PDO 实际执行 `SELECT 1`。监听 127.0.0.1，兼容默认握手，root 仍为 auth_socket |
| 全新虚拟机验收 | `ruby tests/smoke.rb parallels` 返回 PASS。首启 13 个默认 Laravel 类型 HTTPS 测试站点，逐个校验证书、FPM 版本、环境变量 `first`；`reload --provision` 只保留 8.6 并切换为 `second`，运行中 FPM 从 13 个降为 1 个；普通 `reload` 后仍为 1 个。三阶段均验证 Nginx、默认 CLI 8.6、数据库和 HTTPS。未安装 13 个 Laravel 应用，也未测试其他 22 种模板 |
| 主机检查 | Ruby 配置、Python 清单与元数据、模拟 FPM 服务选择、Bash 和 Ruby 语法检查；复现命令 `bash tests/check.sh` |
| 未执行 | 其他五种镜像的实际构建与启动、全部可选插件与站点类型逐项测试、原版 Composer/PHPUnit（宿主无 PHP）、真实项目或数据迁移 |

快照是 `https://packages.sury.org/php/dists/noble/main/binary-{amd64,arm64}/Packages.gz`。无本机缓存时包名测试会明确跳过，可按下列命令重新取得（会更新本项目的测试缓存）：

```bash
mkdir -p "builds"
for arch in arm64 amd64; do
    curl -fsSL "https://packages.sury.org/php/dists/noble/main/binary-$arch/Packages.gz" -o "builds/$arch.gz"
done
bash "tests/check.sh"
```

复验时直接在已导入对应 Box 的主机执行 `ruby "tests/smoke.rb" parallels`，会新建独立虚拟机并占用 `192.168.56.58`，启动前确保地址空闲。`.verified.sha256` 只用于通过对应集成测试的 Box，不是发布商签名。

本次主机记录：`builds/release-arm64-parallels-04.log`（构建）、`builds/box-add-01.log`（导入）、`builds/smoke-run-02.log`（全新测试机）与 `builds/host-check.log`（模板和本地测试）。日志仅留在本机。验收结束后两台测试机均已关机，旧 `homestead` 仍在运行，原有 13.0.0、14.0.2 Box 均保留。不要同时启动两台共用验收 IP 的测试机。

最终运行：Ruby 8 项 / 87 个断言、Python 7 项均通过，FPM 选择模拟通过。对比原始压缩包，原版直接位于 features 的 43 个脚本及 23 个站点脚本路径均保留，另增 6 个 feature 入口。最后一次 validate 报宿主 `/opt/homebrew/opt` 目录权限过宽的 Ruby 警告；未改变宿主权限。

## 追加：管理端自定义入口与 Go 选装

上述 Box 验收早于本次管理端扩展。追加测试通过 Ruby 11 项 / 218 个断言、Python 7 项、模拟 FPM 和语法检查。覆盖入口参数、模板中 Nginx server 块的渲染、域名简写、Go 开关和无效输入；未在宿主写入 Nginx 配置。macOS 上用已有 Go 工具链编译并运行了同一个 cgo 探针；`--prepare --extras` 生成的配置通过 Parallels `vagrant validate`。

2026-12-28，实机执行 `ruby "tests/smoke.rb" parallels --extras` 返回 **PASS**。已按要求删除先前的 16660 和 28394 两台测试实例，从原 Box 15.0.0 新建并仅保留 `hs2027-smoke-parallels-17138`（已关机，目录 `builds/integration-parallels-17138`）。日志：`builds/smoke-extras-01.log`。原 `homestead` 继续运行，三个本地 Box 均保留。

- Ubuntu ARM64 客机安装 Go 1.22.2、GCC/G++ 13.3.0、Make 4.3、pkg-config 1.8.1。`CGO_ENABLED=1`，首次配置和重新配置均以 vagrant 用户成功编译、运行 Go 调 C 探针。Go 是客机按需选装，不改写 Box。
- 首启 13 个 HTTPS 站点和 13 个 FPM 服务；`reload --provision` 后只保留 PHP 8.6 ThinkPHP 模板站点，再普通重启，均通过 Nginx、HTTPS、FPM 数量与 MySQL 检查。
- `php86.test/` 经 `admin.php` 返回 `admin:first`，改配置后返回 `admin:second`；`/orders/list?page=2` 经 `router.php` 三次均返回 `/orders/list:2`。这里验证的是入口脚本及路由规则，并非完整 ThinkPHP 应用或 Go 后端代理。

如需复用现有测试机，在 `builds/integration-parallels-17138` 执行 `vagrant up`。在宿主项目根目录再次执行 `ruby "tests/smoke.rb" parallels --extras` 会另外新建虚拟机，须确认 192.168.56.58 未被占用。默认不带 `--extras` 的验收不会选装 Go。
