# Homestead 2027 技术基线

目标：保持原版 Vagrant 接口，在 Ubuntu 24.04.5 Server GA 6.8 上构建两种架构、三种 provider 的本地开发镜像。不是 Laravel 官方发行版。保留上游许可证和目录结构，使用单一 PHP 版本清单和共享构建逻辑，避免按架构复制安装代码。

| 模块 | 固定来源 | 本地责任 |
|---|---|---|
| 管理端 | [Laravel Homestead v15.0.3](https://github.com/laravel/homestead/tree/e466c30122e4e886171c6397d63c3cc7dd16770c) | YAML / JSON、站点、服务、插件、旧版兼容 |
| 制作端 | [Laravel Settler](https://github.com/laravel/settler/tree/6f67199fd8458f17c5fe657228676472700c44cc) | 历史脚本保留；新逻辑在 noble 与 packer |
| 自动装机 | [Chef Bento](https://github.com/chef/bento/tree/86c17dfb7c948452ab2e478260d9fe94738c9a25) | 引用来宾工具及网络脚本、改写 user-data，保留 DKMS 与开发工具；许可证见 settler/packer/bento |

下载归档 SHA256（依次为管理端、制作端、Bento）：

```text
477e41ec9b94129e7657dccf38013ff5843a6384738e23f0f449151491ca56e9
0ac1dd9dc1d1da0854c4c30a342dcd95c0a29fdb21be8132213594fdfec17ee7
d77732fa65b7941fa5b7b9d02ecf6430f1be809009d8360982b23473eab6a279
```

## 验收条件

1. 确认平台、架构、ISO、6.8 内核、签名软件源和来宾工具；拒绝错架构及覆盖输出。
2. 13 组 CLI、dev、FPM 和指定扩展必须全部安装。逐版本执行 CLI、FastCGI、Xdebug 临时加载、phpize 和 php-config 测试；任一失败不封装。
3. 每个 Box 独立校验 SHA256、版本及 provider，导入新的测试实例，13 站点通过 HTTPS，所有 PHP 的 PDO 通过本地数据库连接测试。修改变量、删除站点后仅保留一个 FPM，重启后再次验证。不得改动旧目录和旧 VM。
4. 可选插件按架构单独在干净实例验证安装、服务、二次配置和冲突路径。保留入口不等于通过验收。未通过的组合不得发布为稳定版。
5. 截止边界：不发布云端，不提交代码，不迁移真实数据，不在宿主上安装全局软件。本次实机范围为本地 ARM64 Parallels，其余架构或平台需要对应宿主、虚拟化软件和独立验收。
