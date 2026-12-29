# 兼容性与验收范围

本次实机平台为 macOS ARM64 + Parallels。下表描述当前实现和已知限制，不是全平台支持认证表。具体实测范围见 [验证记录](VERIFICATION.md)。

| 范围 | 实现与限制 |
|---|---|
| PHP | 13 个版本，每版 39 个基础软件包，旧版另补 mcrypt 和 recode（含 CLI、CGI、FPM、dev、phpdbg 等，并非 39 个扩展）。原有 PHP feature 由版本清单统一处理，不再走 Jammy 安装脚本。默认关闭 Xdebug；快照里 PHP 8.6 的 Xdebug 是 3.6.0~alpha1，不承诺稳定。部分旧版 PHP 已结束官方安全支持，务必仅在隔离网络使用。 |
| Web | 保留原版 23 个站点脚本、证书、通配符、Cron、负载均衡、服务开关、环境变量、aliases、after.sh、备份触发器。Nginx 默认，Apache 单独选择，不支持同一端口混用。FPM 最终状态由 sites 和启用的 PHP feature 决定。原版 22.04 WSL 引导不属于六个 Box 目标。 |
| 核心服务 | Redis、Memcached、Beanstalkd、Supervisor、Cron、SQLite、PostgreSQL 16（默认关闭）、PostGIS、Composer 2、Laravel Installer、Envoy、Node.js 24.24.0、npm、Yarn 1、pnpm 10。PHP 编译工具和 DKMS 保留。 |
| mysql / mariadb / postgresql | MySQL 与 MariaDB 首次配置按需安装发行版包，不提供自动切版；不能混用，不能覆盖已有数据。PHP 5.6 等旧版 mysqlnd 需要 MySQL 8.0 兼容握手，详见 [迁移说明](UPGRADE.md)。PostgreSQL 单独启用。使用 SSH 隧道访问回环服务。 |
| mongodb / couchdb / neo4j | MongoDB 8.0 Noble 源与各 PHP 版本的扩展包、mongosh；CouchDB 回环地址；Neo4j 首次密码为 `homestead-local`，原版用户创建方式未沿用。MongoDB 还受 CPU 指令集限制。 |
| cassandra / timescaledb / influxdb | Cassandra 5.0 服务端，不装旧 Ubuntu 18.04 DataStax PHP 驱动；TimescaleDB 针对 PG16；InfluxDB 2 和 CLI 的上游源及密钥需要实机验证。 |
| docker / dockstead | Docker 与 Compose v2 选装，Dockstead 依赖 Docker，默认使用 VM 私网 IP。原版 MySQL 5.7 容器镜像的架构可用性另验。 |
| gearman / rabbitmq / dragonflydb | Gearman 与 AMQP 对应多个 PHP ABI；Dragonfly 会停用 Redis，不能把两者视为同时运行。 |
| elasticsearch / logstash / solr / meilisearch | Elastic 默认 8.x；Solr 使用 9.x 和 Java 17；Meilisearch 仍依赖上游安装器。分别验证 JVM 和内存需求。 |
| grafana / openresty / minio | 更新软件源或按架构选择发行包；MinIO 强制校验下载摘要，上游若不再提供二进制或摘要会中止，未做源码回退。 |
| chronograf / flyway | 原版安装源限定 AMD64，ARM64 显式停止。未将这两项标为全平台可用。 |
| blackfire / xhprof / trader / XHGui | Blackfire 依赖厂商凭据和 PHP ABI。XHProf 按版本安装；Trader 按选定 PHP 单独构建，不能跨 ABI 复制。XHGui 通过站点 xhgui 开启，依赖 MongoDB 和上游安装结构，尚未验证新版适配。 |
| python / golang / r-base / rustc / rvm / crystal | Python 采用独立 venv；Go 使用核对 SHA256 的官方包，R 使用 Ubuntu 包；Rust、RVM、Crystal/Lucky 依赖上游安装器或旧发行版。 |
| ohmyzsh / pm2 / webdriver / ngrok / wpcli | 选装。WebDriver 依赖 Chromium/Snap 可用性；`share` 需 ngrok；WP-CLI 通过 Composer 全局包。 |
| eventstore / heroku | 保留上游安装入口，并对失败返回非零。旧仓库、安装地址和配置格式仍需人工核实。 |

## 验证可选功能

一次在干净实例只启用一个目标及其依赖。先审阅 `homestead/scripts/features` 中该脚本及远端安装来源；若上游地址失效、仅提供另一架构、或未校验安装器，不应在共享、生产或含有秘密的机器运行。部分历史脚本会访问外部安装器或改变服务监听地址，不能批量全部启用。检查安装退出码、服务状态、版本、连接、重启与第二次 provision，按架构分别记录。命令行程序使用实际 `--version` 或最小调用，不能仅检查标志文件。
