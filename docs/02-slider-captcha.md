# 02 · 轻量开源滑块验证码设计与实现要点

面向个人站点与小应用的防批量注册方案：不依赖第三方商业服务与 Java 运行时，用服务端签发带 HMAC 签名的挑战票据，前端用原生 DOM / 小程序原生组件渲染图形并上报拖动坐标。

## 流程

```mermaid
sequenceDiagram
    autonumber
    participant U as 用户
    participant F as 前端组件
    participant S as 服务端
    participant DB as 业务库

    U->>F: 打开登录 / 注册
    F->>S: POST /api/captcha/get?_t=<随机>
    S-->>F: captchaId / token / 缺口坐标 / shapes[]
    Note over F: 用同一份 shapes 绘制背景<br/>响应头 no-store，禁止缓存
    U->>F: 拖动滑块
    F->>S: POST /api/captcha/check
    alt 坐标在容差内
        S-->>F: 200 captchaVerification（一次性票据）
        F->>S: 业务请求携带票据
        S->>DB: 校验票据后执行写库
        S-->>U: 成功
    else 坐标偏差
        S-->>F: 400 CAPTCHA_MISMATCH（可重试）
    else 已使用 / 过期 / 超过尝试次数
        S-->>F: CAPTCHA_USED / EXPIRED / TOO_MANY
        F->>S: 自动换新挑战
    end
```

## 票据设计

| 项 | 建议 |
| --- | --- |
| 挑战内容 | `captchaId`、随机 nonce、缺口坐标 `notchX/notchY`、图形数组 `shapes` |
| 签名 | HMAC-SHA256（`SESSION_SECRET` 派生），防止伪造票据 |
| 有效期 | 3–5 分钟 |
| 一次性 | **仅在校验通过时**把 nonce 标记为已消费 |
| 尝试次数 | 同一挑战最多 5–6 次，超过即作废，防暴力试坐标 |
| 容差 | 水平容差约 10–14px，按图片宽度等比换算 |
| 缓存控制 | 挑战接口 `POST` + 随机查询参数 + `Cache-Control: no-store` |

错误码建议细分，便于前端决定「原地重拖」还是「自动换票」：

- `CAPTCHA_MISMATCH`：坐标偏差，保留挑战让用户再拖一次；
- `CAPTCHA_USED` / `CAPTCHA_EXPIRED` / `CAPTCHA_TOO_MANY` / `CAPTCHA_INVALID`：自动换新；
- `CAPTCHA_REQUIRED`：业务接口缺少票据。

## 前后端图形一致性

常见 bug 是后端生成了图形数据，前端却只画了一个 CSS 渐变背景，看起来像「坏图」。建议：

- 后端 `generateShapes()` 产出统一结构（若干圆形 + 条纹等基础图形），既用于拼 SVG 背景图，也以 `shapes` 字段下发；
- 前端按 `width / baseWidth` 缩放图形坐标与缺口 Y 坐标，保持**等比**，否则圆形会被拉成椭圆；
- 拼图块在未拖动时就可见，成功态给出明确视觉反馈（缺口与滑块变绿）。

## 五个高频坑

| 坑 | 表现 | 解法 |
| --- | --- | --- |
| 启发式缓存 | 「验证码只能用一次」「换一张卡死」 | 挑战接口改 POST + `?_t=` + `no-store`；仅在成功时消费挑战 |
| 手势被滚动容器抢走 | 模拟器能拖、真机拖不动 | 用 `catchtouchstart/move/end/cancel`，按 touch `identifier` 匹配手指；滑轨宽度为 0 时用窗口宽度兜底 |
| 失败无重试入口 | 页面停在「加载失败」 | 失败态提供可点「重试」按钮，并限制自动重试次数防死循环 |
| 换票污染表单 | 换一张后已填内容被清空 | 只重绘验证码容器，不重绘整张表单 |
| 旧票据未清空 | 换票后注册必失败 | `reset` 事件同步清空业务表单里的 `captchaVerification` |

## 接口契约示例

```json
// POST /api/captcha/get
{
  "captchaId": "<opaque-id>",
  "token": "<hmac-signed-token>",
  "notchX": 168,
  "notchY": 42,
  "width": 300,
  "height": 160,
  "shapes": [{ "type": "circle", "x": 20, "y": 30, "r": 16, "color": "#..." }]
}

// POST /api/captcha/check  ->  200
{ "captchaVerification": "<one-time-hmac-ticket>" }
```

> 合规提示：验证码只是提高批量注册成本，请同时配合限流、密码强度校验与日志监控；不要在没有合规评估的情况下把它当作唯一风控手段。
