# 从 Homestead 15 迁移

1. 保留旧目录、Box、数据库和 VM 不动。先用新的独立路径、名称、IP 和端口验证。原版 `laravel/homestead` 与 14.x 约束须替换。只迁移审核过的 `sites`、`folders`、`features`、`variables` 等配置，不直接覆盖新文件。
2. 先通过示例站点再添加自己的项目；按需打开共享目录。旧的 `keys` 会把宿主私钥复制到来宾，建议删除该字段。默认关闭 SSH Agent 转发。不要把敏感信息放进共享的 YAML、项目归档或日志。只使用可信配置和脚本。
3. 新 VM 在首次 provision 时安装 Noble 默认 MySQL 8.0，或者设置 `mariadb: true` 选择发行版 MariaDB；两者互斥。禁用两者可用 `mysql: false`。不要在服务列表里启用已禁用的数据库。已有数据不自动转换。数据库迁移使用单独备份和经确认的导入流程，先校验业务数据，再切换访问入口。

```yaml
name: homestead2027
box: local/homestead2027
version: "15.0.1"
ip: "192.168.56.57"
provider: parallels
memory: 4096
cpus: 2
php: "8.6"
folders:
  - map: ./example
    to: /home/vagrant/code
sites:
  - map: old.test
    to: /home/vagrant/code/public
    php: "5.6"
  - map: legacy.test
    type: thinkphp
    to: /home/vagrant/code/public
    php: "7.4"
  - map: new.test
    to: /home/vagrant/code/public
    php: "8.6"
features:
  - mysql: true
  - postgresql: false
  - docker: false
  - mongodb: false
variables:
  - key: APP_ENV
    value: local
databases:
  - homestead
```

4. `vagrant reload --provision` 重新生成站点、PHP 环境变量并收敛 FPM 服务。全局 `php` 控制 CLI；每个站点独立选择 FPM。只想额外启动 FPM 可以添加 `- php8.5: true`。始终将版本写成带引号的字符串。使用 `php86` 等命令不会修改站点版本。`composer` 随 CLI 选择兼容版本，PHP 低于 7.2.5 时使用 Composer 2.2。
5. 默认本地数据库账户 `homestead` / `secret`。为兼容 PHP 5.6 等旧客户端，开发机 MySQL 8.0 的默认握手使用 `mysql_native_password`，也会影响未显式指定插件的新账户。仅监听来宾 `127.0.0.1`，root 保留 `auth_socket`。不要改为对外监听。请使用 SSH 隧道访问；不要把此配置复制到生产环境或 MySQL 8.4。若要回退，先关停新机，继续使用旧目录，不要覆盖旧数据。

## 复用原端口，保持数据库只监听回环

如果只需宿主机访问，建议在 `Homestead.yaml` 设置 `port_transport: ssh`。示例：

```yaml
port_transport: ssh
default_ports: true
ports:
  - {send: 33060, to: 3306}
  - {send: 6379, to: 6379}
```

这会把宿主 `127.0.0.1` 上的 33060、6379 和默认的 8000、44300 转发到来宾回环端口 3306、6379、80、443。只建立 TCP 转发，不安装服务、迁移数据或开启 TLS。SSH 模式不自动更换端口，需先让旧机释放对应监听。低端口可能受宿主系统限制。使用 `127.0.0.1` 而非 `localhost` 测试，以免客户端改走 IPv6 或 Unix socket。

宿主需有支持控制套接字及 `accept-new` 的 OpenSSH 和 Vagrant 的来宾登录密钥。首次连接记录每台 VM 的主机密钥，变更时先核实机器身份。`vagrant up`、`reload`、`resume` 成功后启动隧道；`halt`、`suspend`、`reload` 前释放。隧道中断后，在已启动的机器上运行 `vagrant up --no-provision` 恢复，此操作会重建现有转发、断开使用中的连接。切换模式前先以旧配置运行 `vagrant halt`。SSH 转发不在 `vagrant port` 中列出，请看启动输出并用客户端验证。不要在 `Homestead.yaml` 填写密钥内容或密码。

默认的 `nat` 沿用 provider 的规则，不能直接访问只绑定来宾回环的服务。实测本机 Parallels 插件生成的 NAT 规则不限制宿主监听地址，不要以为声明 `host_ip` 就可以保证仅在本机可见。

## macOS 双端口配置

域名解析失效时，直接访问共享的来宾 80 可能命中其他站点或返回 404。先在目标站点设置 `port: 85`，保持 `listen80: true` 以保留域名入口。确认该站独占 85，并且宿主能用 `http://来宾私网IP:85/` 访问正确页面。若站点强制跳转到域名，需另行调整应用配置。

在 `homestead/Homestead.yaml` 中显式配置固定的私网 IPv4 `ip`，将以下两条合并到原有 `ports` 列表，保留其他映射。宿主端口不能重复或被其他程序占用。

```yaml
port_transport: ssh
ports:
  - {send: 80, to: 85, via: launchd}
  - {send: 85, to: 85, via: launchd}
```

`via: launchd` 仅支持 macOS 宿主 TCP 端口 1–1023，所有这类条目必须指向同一个来宾端口。launchd 只在宿主 `127.0.0.1` 和 `::1` 接收连接，以 `nobody` 运行系统 `nc`，直接连接来宾私网地址，不经过 SSH。其他条目仍走 SSH。两种转发都不显示在 `vagrant port` 中。

在 `homestead` 目录执行，系统需要时会弹出管理员授权，不要用 `sudo` 运行 Vagrant：

```sh
vagrant validate
ruby "scripts/macos-ports.rb" install  # 首次安装并启动，每台 Mac 只支持一组
ruby "scripts/macos-ports.rb" status   # installed 为已安装，loaded 为已加载
curl --noproxy '*' http://127.0.0.1:80/
curl --noproxy '*' http://127.0.0.1:85/
```

请将 `/` 换成站点已知可用的路径。`vagrant up`、`resume`、`reload` 后会加载已安装的配置，`halt`、`suspend`、`destroy` 后释放监听。宿主重启不会自行占用端口。直接在虚拟化软件里关机不会触发 Vagrant 钩子，请手动停止。若调整了其他 SSH 转发，按上节说明重建隧道。

```sh
ruby "scripts/macos-ports.rb" stop       # 临时释放低端口，保留安装文件
ruby "scripts/macos-ports.rb" start      # 手动恢复低端口
ruby "scripts/macos-ports.rb" uninstall  # 停止并移除这组配置
```

**先卸载，再修改 IP 或低端口配置。** 脚本会核对 `/Library/Application Support/local.homestead2027.ports.plist` 和当前配置，不会覆盖其他配置。若已经改动，请先恢复原配置并卸载，再应用新配置，按需重新安装。

## 自定义站点与选装工具

修改新版 `homestead/Homestead.yaml`，不要把下面的整个区块重复粘贴到已有同名字段后。初次启动运行 `vagrant up --provider parallels`；已经启动用 `vagrant provision`，若修改了共享目录、网络或端口则用 `vagrant reload --provision`。只更新管理端，不需要重建 Box。不要在旧版机器上执行。

### 原版列表格式

```yaml
features:
  - golang: true
  - mysql: false
sites:
  - map: admin.test
    to: /home/vagrant/code/public
    type: thinkphp
    php: "7.4"
    index: admin.php
    routephp: router.php
  - map: app.test
    to: /home/vagrant/code/public
```

`admin.test/` 读 `admin.php`，不存在的路径 `/orders/list?page=2` 交给 `router.php`，ThinkPHP 的 `s` 参数为 `//orders/list`，保留 `page=2`。`app.test` 默认使用 PHP 8.6 和 `index.php`。示例文件需由项目提供；自定义入口不是把不存在的文件自动创建出来。

### 域名简写

同一个 `sites` 下面选择一种格式，不要混用列表和映射；`features` 同样支持列表或映射。路径是来宾内的项目目录，需先配置相应 `folders`。

```yaml
features: {go: true, mysql: false}
sites:
  app.test: /home/vagrant/code/public
  admin.test: {type: thinkphp, to: /home/vagrant/code/public, php: "7.4", index: admin.php}
  api.test: {type: go, to: 8080}
  ui.test: {type: vue, to: /home/vagrant/code/dist, index: app.html}
  docs.test: {type: static, to: /home/vagrant/code/docs}
```

| 类型 | 首页与路由 |
|---|---|
| `laravel`（默认）、`php`、`thinkphp`（含 `thinkphp5/6/8`）、`fastadmin`、`yii`、`symfony4` | ThinkPHP / FastAdmin 默认 `index.html index.htm index.php`，其他默认 `index.php`。`index: admin.php` 同时改变首页和路由。`routephp` 优先，只改变路由。ThinkPHP 和 FastAdmin 保留 `s` 参数。 |
| `frontcontroller` | 只允许单一 PHP 入口，首页与路由必须相同；其他 PHP 路径返回 404。 |
| `spa`、`vue`、`react` | 静态构建产物，默认 `index.html`，前端路由回退到首个 HTML 入口。 |
| `static` | 静态站点，默认按 `index.html index.htm` 顺序查找，不存在的路径返回 404，不回退到首页。 |
| `go`、`golang` | `to` 填本机后端端口，复用 Nginx `proxy`。服务需自行监听，例如 `127.0.0.1:8080`。不编译、不启动业务项目。 |

`index` 可用 `"index.html index.htm index.php"` 或 `[index.html, index.htm, index.php]`，按顺序查找。PHP 模板没有单独的 `routephp` 时取列表中第一个 `.php`，没有则用 `index.php`。支持 `admin/start.php` 这样的相对路径；不要填绝对路径、上级目录、查询串或 Nginx 指令。其他专用模板保留各自入口规则，传入不支持的字段会在配置阶段报错。`index` 决定目录首页而非访问控制。

### Go 编译工具链

在 `features` 只启用一次 `golang: true`（也接受 `go` 或 `GO`），首次配置在 Ubuntu 内安装官方 Go 1.27.5（`golang: {version: "1.27.3"}` 可固定其他版本，`latest` 在首次解析后锁定）、`build-essential`、`pkg-config`、Git 和 CA 证书，用 `vagrant` 用户编译并运行一个调用 C 的 Go 程序。脚本只在临时目录中编译探针，不运行用户源码。重新登录后 `~/go/bin` 加入 PATH。设为 `false` 只跳过安装，不卸载已安装的软件。Go 站点代理与编译工具链开关相互独立。

```bash
vagrant ssh -c 'go version; go env GOPATH CGO_ENABLED; gcc --version; make --version; pkg-config --version'
```

完整选装入口见 `homestead/resources/Homestead.yaml`，多数为注释，按需取消注释。请先查阅 [兼容性说明](COMPATIBILITY.md)，不要全量开启第三方服务。
