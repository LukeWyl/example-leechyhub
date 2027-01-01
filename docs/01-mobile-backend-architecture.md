# 01 · 移动端自建后端架构与部署方案

## 适用约束

个人自建服务常常同时遇到三个现实限制：

1. 家庭宽带或手机蜂窝网络处于 **CGNAT**，没有公网 IPv4，也没有可用公网 IPv6；
2. 云厂商免费额度有 CPU 时长限制（例如边缘 Worker 免费版单请求约 10ms CPU），而密码哈希等计算偏重；
3. 微信等生态对 request 合法域名有 HTTPS 与备案要求，本地 `127.0.0.1` 无法在真机/体验版访问。

把「计算与数据留在自己设备、边缘只做 HTTPS 入口与转发」，是低成本且可控的一种解法。

## 最终架构

```mermaid
flowchart TB
    subgraph Client["客户端"]
        APP["移动端应用"]
        WEB["浏览器网页"]
        TOOL["数据库管理工具"]
    end

    subgraph Edge["边缘层"]
        WORKER["Edge Worker<br/>静态资源 + /api/* 反向代理"]
        FALLBACK[("兜底 SQLite 库")]
    end

    subgraph Device["自建设备（Android + Termux）"]
        API["Express API :<API_PORT>"]
        DB[("MariaDB :<DB_PORT>")]
        WEBUI["内网穿透管理页 :<WEBUI_PORT>"]
        SSH["SSH :<SSH_PORT>"]
    end

    TUNNEL["私有组网<br/>Tailscale tailnet"]

    APP --> WORKER
    WEB --> WORKER
    WORKER -->|"UPSTREAM_ORIGIN"| API
    WORKER -.->|"上游不可用时"| FALLBACK
    TOOL -->|"仅 tailnet 来源"| DB
    TUNNEL -.-> API
    TUNNEL -.-> DB
```

### 组件职责

| 组件 | 职责 | 注意事项 |
| --- | --- | --- |
| Edge Worker | 托管静态页面、`/api/*` 反代到自建设备 | 配置 `UPSTREAM_ORIGIN` secret；上游失败可降级到兜底库 |
| Express API | 鉴权、业务接口、静态文件托管 | 监听 `0.0.0.0`，配合限流、CORS 白名单、统一错误处理 |
| MariaDB | 单实例多库，作为唯一事实源 | 用账号 `Host` 白名单做访问控制，不依赖监听地址 |
| Magisk 模块 | 开机自启、等待用户解锁、服务守护 | 需处理 Android 文件级加密（FBE）与 SELinux 上下文 |
| Tailscale | tailnet 内免脚本直连、Funnel 对外暴露 | IP 会变化，配置中不要硬编码 |

## 数据一致性策略

- **单一事实源**：业务数据只写自建库；边缘兜底库仅作为上游不可用时的降级读取，避免双向同步冲突。
- **单一价目/配置源**：静态配置在两处保持同一份 JSON 结构，通过 `/api/catalog` 统一输出，并由测试断言两份一致。
- **服务端覆盖客户端**：与账号绑定的字段（联系方式、游戏资料等）由服务端从会话对应账号读取并覆盖请求体，防止客户端伪造。

## 开机自启链

```mermaid
flowchart TD
    A["post-fs-data.sh<br/>脚本赋权"] --> B["service.sh<br/>等待 FBE 解锁与运行环境就绪"]
    B --> C["start-backend.sh"]
    C --> D["恢复环境变量配置<br/>清理残留 socket / pid"]
    D --> E["启动数据库并等待 ping 成功"]
    E --> F["自动建库补列<br/>启动 API"]
    F --> G["启动 SSH / 内网穿透管理页"]
    G --> H["按需开启 Funnel 暴露 API 端口"]
```

要点：
- 开机脚本**幂等**：服务已运行时直接跳过，不重复拉起、不报端口占用。
- 第一次启动做 schema 迁移（建表、补列、索引去重），应用后续升级不用手工改库。
- 健康检查脚本同时看进程、监听端口、HTTP health、上游转发，并区分「普通用户 uid 看不到 root 进程」带来的误报。

## 进程守护与自动恢复

开机自启只解决「重启后能起来」，无法解决运行期进程崩溃、OOM 被杀或僵死。手机上通常没有 crontab，更稳的做法是由 `service.sh` 在开机流程末尾后台拉起一个 root 常驻守护脚本（参见 `templates/watchdog.sh.example`）：

```mermaid
flowchart TD
    A["每 N 秒请求 health 接口"] --> B{"连续 M 次失败?"}
    B -- 否 --> A
    B -- 是 --> C{"数据库进程存活?"}
    C -- 否 --> D["调用 start-backend.sh<br/>拉起数据库与 API"]
    C -- 是 --> E["仅停止命令行匹配入口文件的 API 进程<br/>再 nohup 重启"]
    D --> F["轮询 health 直到恢复"]
    E --> F
    F -- 成功 --> A
    F -- 失败 --> G["记录错误，下周期重试"] --> A
```

设计要点：
- **以 HTTP health 为准而不是只看 PID**：进程还在但事件循环卡死时，PID 判断会漏报。
- **连续失败 M 次才恢复**（如 30 秒 × 2 次）：避免一次网络抖动误杀正常服务。
- **精准匹配命令行再 kill**：只停入口文件匹配的进程，不要 `killall node`，以免误伤设备上其他 Node 服务。
- **PID 文件单实例锁**：启动时与每轮循环双重检查，防止重复拉起多个守护实例。
- **日志轮转**：守护日志设体积上限并保留末尾若干行，避免长期运行撑爆存储。
- **手动入口**：提供 `--status`（查状态）与 `--once`（立即检测一次）方便排障。

## 数据库直连的访问控制

不建议只靠监听 `127.0.0.1` 来限制访问，因为一旦需要 tailnet 内其他设备直连就要改监听地址。更稳妥的做法是：

- 数据库监听 `0.0.0.0`，但只创建匹配私有网段 Host 的账号，例如 `'user'@'<TAILNET_HOST>%'`；
- 其余来源即使能连到端口，认证阶段也会被拒绝；
- 应用账号只授予所需库的最小权限；管理员与运维账号分离。

```sql
-- 示意：仅允许私有组网网段来源，请替换为自己网段与用户名
CREATE USER 'appuser'@'<TAILNET_HOST>%' IDENTIFIED BY '<STRONG_PASSWORD>';
GRANT SELECT, INSERT, UPDATE, DELETE ON `<YOUR_DB>`.* TO 'appuser'@'<TAILNET_HOST>%';
FLUSH PRIVILEGES;
```

> 修改密码时必须同步更新所有 Host 变体（localhost / 127.0.0.1 / 私有网段），否则不同入口密码不一致。

## 迁移路线（真实踩过的三次转身）

```mermaid
flowchart LR
    A["本机单机<br/>本机数据库 + 本地 API"] -->|"真机/体验版无法访问"| B["全托管云端<br/>Edge Worker + 托管 SQLite"]
    B -->|"CPU 限制 / 双份数据不同步"| C["自建设备为主<br/>边缘反代 + 私有组网直连"]
```

选型结论：数据留在自有设备 + 边缘负责 HTTPS 与分发，兼顾成本、数据主权与两端一致性；代价是需要自己维护设备供电、自启和备份。
