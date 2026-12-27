# 03 · 环境与运维故障排查手册

按「现象 → 根因 → 解法 → 预防」整理的通用排障表，覆盖 Android/Termux 自建后端、边缘反代与小程序/网页工程中最常遇到的问题。

## Android / Termux 与系统层

| 现象 | 根因 | 解法 / 预防 |
| --- | --- | --- |
| Termux 启动报 `exec(.../usr/bin/login): Permission denied` 或 `CANNOT LINK EXECUTABLE ... .so not found` | root 操作后文件丢失 Android FBE 的 SELinux 类别，`untrusted_app` 无权读取 | `ls -lZ` 检查，用 `chcon` / `chcon -h` 恢复为 `u:object_r:app_data_file:s0:<categories>`；root 写入后必查类别 |
| 手机锁屏后「Termux 里的文件全没了」 | 文件级加密（FBE）下 CE 分区未挂载，只有 DE 分区可见 | 先唤醒并解锁设备再排查；`getprop ro.crypto.type` 与 CE 目录是否存在可快速确认 |
| 静态 Go 二进制解析不了域名，日志出现 `lookup ... on [::1]:53: connection refused` | Android 无 `/etc/resolv.conf`，Go resolver 退回 loopback DNS | bind mount 动态生成的 hosts 文件；从原始 `/system/etc/hosts` 重建，避免重复追加 |
| DNS 修好后报 `x509: certificate signed by unknown authority` | 二进制自带 CA bundle 过旧 | 设 `SSL_CERT_DIR=/system/etc/security/cacerts`（Go 程序支持）指向系统 CA 库 |
| Docker 容器起不来：`failed to unshare remaining namespaces` | Android 内核不支持完整 namespace，`runc` 不可用 | 用 `docker create` + `docker export` 导出镜像文件系统，直接运行其中的 arm64 静态二进制 |
| 普通用户执行检查脚本「进程全部 FAIL，但端口和接口都正常」 | 服务以 root 启动，普通 App uid 的 `ps`/`pidof` 看不到 root 进程 | 检测优先走 `su -c`，无 root 时以端口与 HTTP 健康为准 |

## 网络与访问层

| 现象 | 根因 | 解法 / 预防 |
| --- | --- | --- |
| 数据库工具报 `2002 - Can't connect ... (10061)` | 括号中是系统「目标积极拒绝」错误码，服务只监听 `127.0.0.1` | 用环境变量（如 `MYSQL_BIND=0.0.0.0`）重启数据库并确认 `ss -ltnp` 显示 `0.0.0.0:<port>`；访问控制交给账号 Host 白名单 |
| 数据库报 `1130 Host not allowed` | 来源 IP 不匹配任何授权账号 Host | 确认确实经私有组网进入，并创建对应网段的账号（如 `'appuser'@'<TAILNET_HOST>%'`） |
| `1045 Access denied` | 用错账号或改密码时只改了一个 Host 变体 | 同步更新 localhost / 127.0.0.1 / 私有网段全部 Host 的密码 |
| Edge HTTPS 报 `525` | SSL 模式 Full/Strict，而回源是 HTTP | 加密模式改 Flexible（访客 HTTPS、回源 HTTP），或给源站配合法证书 |
| 域名只有 SOA 记录、`Could not resolve host` | DNS 解析未配置或未生效 | 配好 A/CNAME 后等待传播；测试时注意本机代理环境变量干扰，必要时 `--noproxy '*'` |
| 本机代理导致外部探测结果失真 | 环境变量 `http_proxy` / `https_proxy` | 测试目标域名时显式绕过代理 |

## 应用与数据库层

| 现象 | 根因 | 解法 / 预防 |
| --- | --- | --- |
| 服务时间列总被改成当前时间 | 列带 `ON UPDATE CURRENT_TIMESTAMP`，任何 UPDATE 都会触发 | 所有 UPDATE 显式写回原值：`` SET `date` = `date`, ... `` |
| 写库失败但前端显示成功 | 客户端在 API 失败时仍跳转成功页 | API 失败必须显式报错；SQL 列数与占位符数量做单测或启动校验 |
| 杀掉旧进程后接口仍是旧代码 | 进程名与预期不同（例如 `node-MainThread`），`pidof node` 匹配不到 | 用 `ps -A -o PID,CMD \| grep <关键字>` 取真实 PID 后终止 |
| 依赖目录被拷丢导致启动找不到模块 | 只推了子目录，漏掉公共模块 | 部署脚本统一打包根目录依赖，并用 health 检查收尾 |
| 免费 Worker 报 CPU 超限（1102） | 单请求 CPU 约 10ms，密码哈希（如 scrypt 大 N）超时 | 云端降低计算强度或把重计算放回自建设备；注意安全强度权衡 |
| 无构建前端静态页缓存导致改了不生效 | 浏览器或边缘缓存旧版 JS | 静态资源带版本号或 hash，配合 `Cache-Control` 策略 |

## 小程序 / 工程打包

| 现象 | 根因 | 解法 / 预防 |
| --- | --- | --- |
| 开发者工具模拟器黑屏 / 页面高度 0 | 渲染引擎与依赖 `calc(100vh - ...)` 的布局不兼容；或 `page{display:flex}` + `flex:1` 未给高度 | 回退 WebView 渲染；用固定 `calc()` 或百分比高度，去掉无效配置项 |
| 上传报源码包超过 2MB | 项目根目录即小程序根目录，运维脚本、依赖、离线安装包、截图被一起打包 | 配置 `packOptions.ignore` 排除运维目录、依赖目录、文档与二进制资源，并在打包前做体积预检 |
| 请求报 `url not in domain list` | 小程序配置里 `urlCheck` 被私有配置文件覆盖；或使用了 HTTP 域名 | 两处配置同步关闭校验（仅开发调试），体验/正式版必须用已备案 HTTPS 合法域名 |
| 真机滑块拖不动 | 外层 `scroll-view` 抢占 `bindtouchmove` | 改 `catchtouch` 系列事件，按 touch identifier 匹配手指 |

## Windows 脚本细节

- `.bat` 文件写 **纯 ASCII + CRLF**：UTF-8 无 BOM + LF 会在 GBK 控制台乱码并把多行合并成一条命令。
- Git Bash 会把 `/data/local/tmp/...` 之类的参数转成 Windows 路径：`export MSYS_NO_PATHCONV=1` 后再调用 adb。
- 上传前检查 IDE 私有配置文件是否覆盖了主配置（端口、渲染引擎、域名校验等）。

## 一键自检思路

健康检查脚本建议覆盖 5 类，且每类都给出明确 PASS/FAIL：

1. 关键进程是否存在（区分 root / 普通 uid）；
2. 端口监听地址与端口是否符合预期（如 `0.0.0.0:<port>`）；
3. HTTP `/api/health` 返回业务依赖状态；
4. 边缘管理页登录 + 上游转发（注意先鉴权再测转发，401 先分清是哪一层）；
5. 日志尾部是否有近期错误。
