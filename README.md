# 移动端自建后端 · 开源技术资料包

一套面向个人开发者与小团队的**通用技术资料**：如何把一台闲置的安卓手机改造成 24 小时在线的自建后端，并通过边缘 Cloud Worker 对外提供 HTTPS 服务；同时收录滑块验证码设计、环境与运维故障排查、以及开源发布前的隐私自检清单。

> **安全声明**：本资料包为通用技术总结，**不包含任何真实项目的名称、业务数据、价目、账号、邮箱、QQ、手机号、密码、密钥、Token、域名、公网/内网 IP、设备标识、日志或界面截图**。所有配置模板均使用占位符，请按自己的环境填写。

## 目录结构

```text
open-source-pack/
├── README.md                          本说明
├── LICENSE                            MIT 许可证
├── docs/
│   ├── 01-mobile-backend-architecture.md   架构与部署方案（含图）
│   ├── 02-slider-captcha.md                开源滑块验证码设计与实现要点
│   ├── 03-troubleshooting.md               环境与运维故障排查手册
│   └── 04-release-checklist.md             开源发布前敏感信息自检清单
└── templates/
    ├── env.example                    环境变量模板（全占位符）
    ├── wrangler.toml.example          Edge Worker 配置模板
    ├── start-backend.sh.example       手机端开机自启脚本骨架
    ├── watchdog.sh.example            定时健康检查与自动重启守护骨架
    ├── check-status.sh.example        服务健康检查脚本骨架
    ├── scan-secrets.sh                发布前敏感词扫描工具
    └── .gitignore.example             推荐忽略规则
```

## 适合谁

- 没有公网 IPv4、处于 CGNAT 网络，却想用闲置手机跑自建 API 的人
- 想用免费额度把静态页面 + API 反代放到边缘节点，同时把数据留在自己设备上的人
- 需要给注册/登录加上轻量图形验证、防止脚本批量注册的人
- 想把真实工程经验整理成可复用资料、又担心泄露隐私的人

## 快速开始

1. 阅读 `docs/01-mobile-backend-architecture.md` 了解整体架构与选型权衡。
2. 按需复制 `templates/` 中的骨架文件到自己的项目，替换全部占位符。
3. 遇到问题先查 `docs/03-troubleshooting.md`。
4. **公开仓库前务必执行** `docs/04-release-checklist.md` 与 `templates/scan-secrets.sh`。

## 技术栈（通用）

Android / Termux / Magisk · Node.js + Express · MariaDB · Cloudflare Workers + D1 + Assets · Tailscale · 自研 HMAC 滑块验证码

## 许可

MIT，详见 [LICENSE](LICENSE)。使用时请自行评估 exposing 自建服务到公网的安全风险，并保管好自己的凭据。
