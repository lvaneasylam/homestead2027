# 从 Homestead 15 迁移

1. 保留旧目录、Box、数据库和 VM 不动。先用新的独立路径、名称、IP 和端口验证。原版 `laravel/homestead` 与 14.x 约束须替换。只迁移审核过的 `sites`、`folders`、`features`、`variables` 等配置，不直接覆盖新文件。
2. 先通过示例站点再添加自己的项目；按需打开共享目录。旧的 `keys` 会把宿主私钥复制到来宾，建议删除该字段。默认关闭 SSH Agent 转发。不要把敏感信息放进共享的 YAML、项目归档或日志。只使用可信配置和脚本。
3. 新 VM 在首次 provision 时安装 Noble 默认 MySQL 8.0，或者设置 `mariadb: true` 选择发行版 MariaDB；两者互斥。禁用两者可用 `mysql: false`。不要在服务列表里启用已禁用的数据库。已有数据不自动转换。数据库迁移使用单独备份和经确认的导入流程，先校验业务数据，再切换访问入口。

```yaml
name: homestead2027
box: local/homestead2027
version: "15.0.0"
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

4. `vagrant reload --provision` 重新生成站点、PHP 环境变量并收敛 FPM 服务。全局 `php` 控制 CLI；每个站点独立选择 FPM。只想额外启动 FPM 可以添加 `- php8.5: true`。始终将版本写成带引号的字符串。使用 `php86` 等命令不会修改站点版本。较旧 PHP 可能无法运行新版 Composer，必要时通过 `php8.6 /usr/local/bin/composer` 显式选择解释器并核对项目平台约束。
5. 默认本地数据库账户 `homestead` / `secret`。为兼容 PHP 5.6 等旧客户端，开发机 MySQL 8.0 的默认握手使用 `mysql_native_password`，也会影响未显式指定插件的新账户。仅监听来宾 `127.0.0.1`，root 保留 `auth_socket`。不要改为对外监听。请使用 SSH 隧道访问；不要把此配置复制到生产环境或 MySQL 8.4。若要回退，先关停新机，继续使用旧目录，不要覆盖旧数据。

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

`admin.test/` 读 `admin.php`，不存在的路径 `/orders/list?page=2` 交给 `router.php`，ThinkPHP 的 `s` 参数为 `/orders/list`，保留 `page=2`。`app.test` 默认使用 PHP 8.6 和 `index.php`。示例文件需由项目提供；自定义入口不是把不存在的文件自动创建出来。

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
| `laravel`（默认）、`php`、`thinkphp`（含 `thinkphp5/6/8`）、`fastadmin`、`yii`、`symfony4` | 默认 `index.php`。`index: admin.php` 同时改变首页和路由。`routephp` 优先，只改变路由。ThinkPHP 和 FastAdmin 保留 `s` 参数。 |
| `frontcontroller` | 只允许单一 PHP 入口，首页与路由必须相同；其他 PHP 路径返回 404。 |
| `spa`、`vue`、`react` | 静态构建产物，默认 `index.html`，前端路由回退到首个 HTML 入口。 |
| `static` | 静态站点，默认 `index.html`，不存在的路径返回 404，不回退到首页。 |
| `go`、`golang` | `to` 填本机后端端口，复用 Nginx `proxy`。服务需自行监听，例如 `127.0.0.1:8080`。不编译、不启动业务项目。 |

`index` 可用 `"index.html index.htm index.php"` 或 `[index.html, index.htm, index.php]`，按顺序查找。PHP 模板没有单独的 `routephp` 时取列表中第一个 `.php`，没有则用 `index.php`。支持 `admin/start.php` 这样的相对路径；不要填绝对路径、上级目录、查询串或 Nginx 指令。其他专用模板保留各自入口规则，传入不支持的字段会在配置阶段报错。`index` 决定目录首页而非访问控制。

### Go 编译工具链

在 `features` 只启用一次 `golang: true`（也接受 `go` 或 `GO`），首次配置在 Ubuntu 内安装发行版 `golang-go`、`build-essential`、`pkg-config`、Git 和 CA 证书，用 `vagrant` 用户编译并运行一个调用 C 的 Go 程序。脚本只在临时目录中编译探针，不运行用户源码。重新登录后 `~/go/bin` 加入 PATH。设为 `false` 只跳过安装，不卸载已安装的软件。Go 站点代理与编译工具链开关相互独立。

```bash
vagrant ssh -c 'go version; go env GOPATH CGO_ENABLED; gcc --version; make --version; pkg-config --version'
```

完整选装入口见 `homestead/resources/Homestead.yaml`，多数为注释，按需取消注释。请先查阅 [兼容性说明](COMPATIBILITY.md)，不要全量开启第三方服务。
