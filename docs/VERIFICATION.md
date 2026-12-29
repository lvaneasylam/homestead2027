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

## 2026-12-29 · ARM64 + Parallels 复验

本次复用已注册的 `local/homestead2027` 15.0.0，新建隔离测试机，不重建或重新导入 Box。Box、ISO、三份上游归档摘要与项目记录一致。`bash "tests/check.sh" --packer` 通过（Ruby 11 项 / 218 个断言，Python 7 项，FPM 模拟，语法检查，6 组 Packer validate）。两份初始化模板和 Parallels 配置校验通过；VirtualBox 缺少 VBoxManage，VMware 缺少 provider。宿主 Ruby 仍提示 `/opt/homebrew/opt` 权限过宽，未修改宿主权限。

| 实测项目 | 结果与边界 |
|---|---|
| 核心流程 | `ruby "tests/smoke.rb" parallels --extras` 通过。13 个 HTTPS 站点 → 重新配置后 1 个 → 再重启仍为 1 个。复验了共享目录双向读写、Go/CGO、ThinkPHP 首页和路由、Go 回环后端经 Nginx HTTPS 代理传递路径和查询串。 |
| 运行时 | 13 版 CLI、FastCGI、扩展、Xdebug 临时加载、phpize/php-config 切换、MySQL 8.0.46 PDO 查询均通过。Redis、Memcached、Beanstalkd、SQLite、Mailpit、Cron、Supervisor、Postfix、Composer、Laravel Installer、Envoy、Node、npm、Yarn 和 pnpm 做了服务状态、响应或版本检查。 |
| 管理端 PHPUnit | 客机临时副本使用 PHP 8.2 和锁定依赖。初测 4 项仍断言旧版模板的值；更新模板预期后，57 项 / 94 断言，0 失败，1 项原有的 per-project aliases 测试跳过。 |
| 迁移演练 | 只挂载模拟文件，未运行业务代码。8 个 ThinkPHP 站点，PHP 7.1、7.2、7.4，含前后台共享目录、独立入口和旧版首页优先级。演练使用本机专用 `after.sh` 补回 HTTP 80，非公共模板默认行为。每站检查 80、独立 HTTP 端口和 HTTPS 的首页及路由，首启和 `reload --provision` 后共 96 项通过。另从宿主验证一个站点的回环转发和私网端口。 |
| Oh My Zsh | `ohmyzsh: true` 和 `golang: true` 同时启用。验证默认 Shell、Zsh 5.9 交互登录、robbyrussell 主题、git 插件、Homestead 别名和路径。二次配置跳过已安装项，`.zshrc`、`.zprofile` 摘要未变。自定义主题和插件仅做模拟测试。旧脚本首次安装会覆盖已有 `.zshrc`，修改参数不会自动更新已安装配置。 |
| Nginx + MariaDB | MariaDB 10.11.14 测试库可查询。20 个 Nginx 站点脚本及 Vue、React、static 的 HTTPS 入口探针和静态 404 均通过，重启复测通过。首次启动缺少 CakePHP 3 所需的站点根目录同级 `logs/`，补齐模拟目录后从重启 Web 服务步骤继续。混用代理与 HTTP/2 模板有协议选项告警。WordPress 使用现有 `wp/` 模拟目录，不测试下载；均不是完整框架安装。 |
| Apache + PostgreSQL | PostgreSQL 16.16 测试库、Apache PHP 和反向代理 HTTPS 探针在首启和重启后通过。有全局 ServerName 告警。第 23 个原始站点脚本 Crystal 仅停用运行中的 Nginx/Apache，已验证停服和恢复，不代表安装了 Crystal 应用。 |
| Docker 与 MongoDB | 分别在独立实例安装并重复执行各自的 provisioner。Docker 29.1.3、Compose 2.40.3、普通用户 `docker ps` 和示例 HTTPS 站点正常，未拉取容器镜像。MongoDB 8.0.40 的 `mongosh` ping 正常，13 版 PHP 均能加载 MongoDB 扩展。重启后复验 Docker 客户端、Compose、示例站点和 MongoDB ping 通过。 |

补充检查了 39 个非 PHP 版本功能开关的列表与映射写法、启用和禁用分派，不代表 39 个软件均已实装。未覆盖其他五种镜像的实机运行、无人值守封装、全部第三方服务、业务数据或域名切换。测试日志保留在本机 `builds/`，不随源码发布。

## 2026-12-29 · 上海时区与镜像源实机复验

在 ARM64 + Parallels 上用本地 `15.0.0` Box 创建独立测试机，只挂载测试目录和示例代码，未启用 MySQL、MariaDB、桥接或业务端口转发。首次 provision 前 `date +%z` 已显示 `+0800`，但 `/etc/timezone` 是 `Etc/UTC`，PHP CLI 是 `UTC`，因此不能只看系统偏移量。

- 首次 provision、修改单项源后再次 provision、恢复默认策略并执行普通 `vagrant reload` 后，三轮均核对 `timedatectl`、`/etc/localtime`、`/etc/timezone` 和去掉 TZ 环境变量后的系统偏移。结果均为 `Asia/Shanghai`、`+0800`。
- 每轮对 13 个 PHP 版本分别执行 CLI 和直接 FastCGI 请求，全部返回 `Asia/Shanghai`、`+08:00` 并兼容 `PRC`。非活动 FPM 仅在检查时临时启动，随后恢复；示例站仅保留 8.6 FPM。重启后通过 Nginx HTTPS 检查 `tests/smoke.rb` 的时区探针，返回 `fpm-fcgi:Asia/Shanghai:+08:00:PRC`。
- `mirror` 安装在 `/usr/local/bin`。手动切换 npm 后 npm、pnpm、Yarn 一致生效；YAML 只覆盖 pip 为清华源，未重置 npm。移除覆盖后只有 pip 重新测速。最终 npm 恢复国内源，pip 选中阿里云。已验证 Gitee 上游地址、Zsh 登录 Shell 和 `.zshrc`、`.zprofile` 摘要稳定。未执行 Go / pip 依赖安装。

本次验证的是既有 Box 经当前管理端配置后的行为，不代表旧 `.box` 文件被重写，也不是从源码重新构建或真实业务站点验收。

## 2026-12-29 · 15.0.1 从官方 ISO 重新构建（Parallels / ARM64）

- 首次引导进入交互式键盘配置；改用 `cidata` 后能读取自动安装配置，但仍要求手工确认。仅调整按键等待时间无法可靠传入内核参数。两次均取消本轮构建，未复用旧 VM。增加第三个 ISO 摘要后，原本只允许两个的本地检查也已更新。
- 对固定摘要的官方 ISO 生成单独的自动安装副本，保留官方原件。实测无需输入即可通过分区确认、安装系统、连接 SSH，并在内核 `6.8.0-163-generic` 下安装 Parallels Tools。新来宾的系统与 13 版 PHP CLI 均为上海时区。PHP 5.6、7.0、7.1 已装 mcrypt，5.6 至 7.3 已装 recode。
- 管理端 Ruby 15 项 / 266 个断言，Python 11 项，FPM 选择模拟、脚本语法、Packer 六组模板及 Parallels 扩展测试配置 `vagrant validate` 通过。模板校验不是其他架构的运行结果。
- 宿主只读 `mirror test` 三轮样本中位数（毫秒，国内 / 官方）：APT 76 / 1657，Composer 598 / 2393，pip 60 / 156，npm 255 / 1262，Node 197 / 717，Go 89 / 2272。npm 官方有效 2/3，其他上述样本均 3/3。仅代表当时网络的小文件请求，不是大包下载带宽，也不代替来宾测速。
- 制作 Box 时腾讯云的 `psr/http-client` 索引返回 HTTP 567，脚本自动回退官方 Packagist，安装 43 个包。随后在管理端 `mirror` 的 Composer 测速中增加第二个依赖索引，并模拟单项故障验证回退。宿主复测时腾讯云已恢复，双索引请求中位数 985 / 2392 毫秒，两边均成功 3/3。新增检查由 Vagrant provision 部署，构建时预装的副本尚未包含此变更。
- 来宾内 `verify.sh` 的 13 版 CLI 与直接 FastCGI 均返回成功（包含上海时区、PRC 别名、旧扩展及上传上限）；Nginx、Apache 配置校验通过；本地 Redis 返回 `PONG`。PHP 7.1 和 8.6 运行 `composer` 分别命中 2.2.34 与 2.11.4。这不是外部 VPN Redis 验收。
- 封装时主源 `raw.githubusercontent.com` 连接后超过三分钟未返回公钥。手动终止该下载进程后，脚本走备用 CDN，公钥 SHA256 校验通过，系统正常关机。源码现已在该步骤的两个 URL 增加单次 20 秒总超时；**本轮未实测此超时自动触发，不能算全程无人干预**。
- Packer 在 47 分 41 秒后完成本地封装，无需手工拼装 Box。Vagrant 校验并注册 `local/homestead2027` 15.0.1（parallels/arm64），文件大小 4,134,753,076 字节，SHA256 `592a1913bc9728aba4d77d2da212782eafded5678193f22f3282ac3f911f0e0b`。
- 新验收机使用 NAT 共享网络和 `192.168.56.58` 私网，不使用桥接和业务端口转发。来宾 `mirror` 摘要与管理端一致。来宾自动测速（毫秒，国内 / 官方）：APT 76 / 2475、Composer 双索引 1014 / 3453、pip 47 / 852、npm 280 / 990、Node 238 / 732、Go 102 / 1300，均选国内。
- 首次 `vagrant up` 后，13 个不同目录的 HTTPS 示例站点、PHP 版本与环境变量、CLI 和 FPM 时区、MySQL 测试查询、Bash 目录选择 7.1 / 8.6、手动切换 5.6 / 8.6、相应 Composer 版本及 Node 24 全部通过。
- 附加检查：在临时网络和挂载命名空间中仅使用回环地址，按 7 组本地 ThinkPHP 站点参数生成测试入口和实际 Nginx 配置。初次临时目录权限导致 502；在测试进程设置 `umask 022` 后，端口 80 和各站独立端口共 14 次请求均验证了 PHP 版本、时区、路径与查询串。未挂载业务源码或访问外部 Redis、数据库；该项不是应用业务验收。
- `reload --provision` 后由 13 个站点收敛为 1 个，普通 `reload` 后仍只有一个 FPM 服务。两个阶段均验证 HTTPS、CLI、环境变量、时区和 MySQL，原项目目录回到全局 8.6。`release.sh` 退出码 0，`PASS: parallels`，验收机关机，`shasum -a 256 -c` 复核 `OK`。核心日志保存在本机 `builds/release-15.0.1-04.log`，原有 Box 未替换。
- 核心验收结束后复用同一台新机，按独立的双站点配置选装 Go 1.27.5 和 Gitee 版 Oh My Zsh，从 npmmirror 下载 Node 18.13.0。初次配置和 `vagrant reload --provision` 后各一次 `PASS: extras`：Go/cgo 编译运行、Zsh 登录 Shell 和 Git 远端、Bash/Zsh 项目目录 PHP 7.1 / 8.6、Node 18.13.0 / 24.24.0、Composer 两版本、pnpm 与 Yarn、MySQL 查询和本地 Redis 均通过。PHP 7.1 示例 HTTPS、ThinkPHP 的 80 和 85 双端口、自定义首页与路由、时区探针均通过。验收机最终正常关机并保留双站点测试配置。日志为 `builds/15-04-extras.log` 与 `builds/15-04-extras-reload.log`；未运行真实业务应用。

## 2026-12-29 · 构建提速改动的验证边界

- 上一次全量构建用时 47 分 41 秒。其中 Packer 阶段各条 APT `Fetched` 用时合计约 25 分 33 秒，包含索引和软件包下载，不是压缩用时，也不是预计能全部省下的时间。
- 从已验收的本地 15.0.1 模板建立 ARM64 / Parallels 开发机。使用新安装列表在当前包状态和空 `dpkg` 状态下分别执行 `apt-get -s`，13 版 PHP 的 507 个通用包和 8 个旧版特有包均通过联合依赖解析。未执行软件变更。来宾 APT 索引解析、包摘要匹配、损坏缓存拒用和版本元数据测试通过。
- 六组 Packer 目标通过模板验证；增量模式的独立 Vagrantfile 通过 `vagrant validate`，状态为 `not_created`。这些检查不能替代完整的冷构建、缓存复用、增量封装和新产物启动测试。目前没有优化后耗时实测值。

## 2026-12-29 · macOS 本机端口切换

- 旧机正常停机，保留原 VM。新机六个在用站点通过域名默认端口和独立端口各请求一次，共 12 次符合约定。一个接口只检查能否收到签名校验响应，不代表业务鉴权通过。退役站点不纳入验收。
- 低端口服务停止后监听释放。在已运行的新机执行 `vagrant up --provider parallels --no-provision`，监听恢复。`127.0.0.1`、`localhost`、`[::1]` 分别访问 80、85，无自定义 Host 或业务凭据的六次 GET 均收到目标接口的 HTTP 200 和预期业务码。监听地址仅为 IPv4、IPv6 回环。未实测宿主重启、整机停启、挂起恢复或正式服务卸载。
- 另有九个 SSH 转发只监听宿主 IPv4 回环。已验证 MySQL 握手、Redis `PONG` 和通过 8000 指定 Host 访问六站。其余六个端口的来宾服务未启动，只确认宿主监听。
