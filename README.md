<p align="center">
  <img src="./AppScope/resources/base/media/app_icon.png" width="112" height="112" alt="拾忆 Memora 应用图标" />
</p>

# 拾忆 Memora（原生鸿蒙客户端）

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](./LICENSE)
[![Build & Release Memora HarmonyOS](https://github.com/TimeEternal/memora-harmony/actions/workflows/build.yml/badge.svg)](https://github.com/TimeEternal/memora-harmony/actions/workflows/build.yml)
[![HarmonyOS NEXT](https://img.shields.io/badge/HarmonyOS%20NEXT-ArkTS%20%2F%20ArkUI-0A59F7?logo=harmonyos&logoColor=white)](https://developer.huawei.com/consumer/cn/harmonyos/)
[![Companion Server](https://img.shields.io/badge/Server-memora--server-FF9900?logo=amazonwebservices&logoColor=white)](https://github.com/TimeEternal/memora-server)

**随手一拾，随时可忆。**  
拾忆（Memora）是一款面向 **HarmonyOS NEXT（ArkTS / ArkUI）** 的个人生活记忆中心与主动召回助手，配套 AWS Serverless 后端仓库 [`memora-server`](https://github.com/TimeEternal/memora-server)。

---

## 界面预览

### 1. 此刻主动雷达 · `✦` 全局语音光球 · 空间专辑中心
<p align="center">
  <img src="./docs/screenshots/memora-radar-orb-spaces.jpg" width="100%" alt="拾忆 Memora 此刻主动雷达、全局语音光球与空间专辑中心预览" />
</p>

### 2. 拾忆双列瀑布流 · 语音极速补一句 · 地理情境详情页
<p align="center">
  <img src="./docs/screenshots/memora-feed-voice-detail.jpg" width="100%" alt="拾忆 Memora 瀑布流、语音输入与详情页预览" />
</p>

---

## 为什么做「拾忆」？（设计动机）

你有没有发现，现在很多人的手机已经变成了一个巨大的信息垃圾场？

- 微信里收藏的文章，再也没打开过。
- 小红书收藏的旅游攻略，真正出发的时候找不到。
- 截图保存的商品，过几天就忘记了。
- 朋友推荐的餐厅，不记得叫什么名字。
- 某个月买的东西，不知道什么时候过保。
- 医生说三个月后复查，结果忘了。
- 停车的时候拍了一张照片，回来翻半天相册。
- 之前研究过的装修方案，又重新搜索了一遍。

这些事情其实有一个共同点：

> **我们已经有太多保存信息的方式，却缺少一个能在需要时重新找到信息的工具。**

### 我设想的产品

用户不需要整理文件夹，不需要自己打标签，也不需要学习复杂的笔记系统。  
只需要把截图、图片、链接、文字、语音分享给它。

| 用户保存的内容 | App 可以做什么 |
| :--- | :--- |
| 一张停车场照片 | 识别并记录停车位置 |
| 一张快递截图 | 提取取件码，设置临时卡片 |
| 一张演唱会门票 | 提取时间、地点，生成提醒 |
| 一张购物订单 | 记录商品、价格、保修期限 |
| 一篇旅游攻略 | 归入对应目的地 |
| 一张聊天截图 | 提取其中约定的事情 |
| 一张菜谱截图 | 自动归入食谱 |
| 一张装修效果图 | 归入装修灵感 |

用户之后可以直接搜索：

> 「上个月朋友推荐的那家杭州烧烤店叫什么？」
>
> 「我去年买的显示器多少钱？」
>
> 「我之前收藏的云南旅游攻略有哪些？」
>
> 「我最近有什么事情快到期了？」

### 它和普通笔记软件有什么区别？

- **普通笔记软件要求用户主动整理，而这个产品的目标是让用户尽可能不整理。**
- **普通相册保存的是图片，而它保存的是图片背后的事情。**
- 全部收集均通过用户主动分享、选择照片、语音口述及授权导入完成，**不依赖后台读取其他应用的聊天记录**。

### 为什么值得长期做？

随着时间积累，用户保存的信息越来越多，产品能提供的价值也越来越高：

- **第一天**，它可能只是一个截图与随手记整理工具。
- **一年后**，它可能成为用户自己的生活资料库。
- **三年后**，它可以成为一个真正了解用户过去生活经历的个人助手。

---

## 核心特性

### 1. 四域清晰信息架构
- **此刻（顶栏 Tab 0 · 主动情境雷达）**：深色情境头卡（时段问候 + 当前区域 + 待办/附近统计）→ **⚡ 立刻处理**（取件码/停车位/临期提醒，一键复制或导航）→ **📍 你在附近**（按真实距离升序排列）。
- **拾忆（顶栏 Tab 1 · 全量记忆流 + 自然语言问搜）**：小红书 × 得物风格双列瀑布流，支持自然语言语义提问与记忆直达。
- **共享（顶栏 Tab 2 · 协作圈子动态流）**：面向家人/好友/旅行搭子的共享记忆空间，横向圈子切换、一键复制邀请码与成员归属动态。
- **空间（底栏 Tab 2 · 专辑与账号安全中心）**：视觉空间专辑、华为账号 / 验证码登录、BYOK 模型密钥管理与隐私统计。

### 2. 旗舰级交互与多模态意图理解
- **帧同步跟手页签**：原生 `Tabs` 结合 `onGestureSwipe` + `onAnimationStart`，顶部弹性滑块与标题 GPU `.scale()` / `.opacity()` 1:1 跟手同步，零延迟、零布局重排。
- **底部 `✦` 全局语音光球（双模式）**：
  - **轻点**：打开图文/语音捕获面板，融合 **多模态看图 + EXIF GPS 景点地标解析 + EXIF 拍摄时间/节假日 + 端侧 OCR + 语音口述** 理解用户动机；
  - **长按说话，松手即止**：AI 自动分流**「存记忆」**与**「问记忆」**——存记忆支持无图自动配实景图，问记忆直达高分记忆并附带相关记忆浮窗，同时提供一键撤销/改搜兜底。
- **线性马达触觉反馈 & 多图导航选择器**：接入 `@kit.SensorServiceKit` 分层微震动，以及 `bundleManager.canOpenLink` 多地图选择器（花瓣 / 高德 / 百度 / 腾讯 / 系统默认地图）。

### 3. 安全与隐私设计
- **仓库零明文敏感信息**：后端服务器地址、区域、签名证书与 API Key 均**不提交至 Git**。
- **硬件级密钥存储**：登录 Token 与自带大模型 API Key（BYOK）统一加密存入鸿蒙 `AssetStoreKit`。
- **端侧优先与私密隔离**：支持标记「仅存本机」私密记忆，自动拦截禁止外发云端或 AI 模型。

---

## 代码架构（MVVM + 单一职责组件）

```text
entry/src/main/ets/
├── config/
│   ├── AppConfig.ets            # 运行时配置入口（读取构建期生成的 LocalEnv.ets）
│   └── LocalEnv.example.ets     # 环境变量示例（真实 LocalEnv.ets 已加入 .gitignore）
├── pages/
│   ├── Index.ets                # 根页面协调器（Tabs / 预计算状态切片 / 全局光球 / 独立 Modal 锚点）
│   └── MemoryDetailPage.ets     # 记忆详情页（统一底部动作栏 / 多地图导航 / 相关记忆召回）
├── components/
│   ├── NowRadarView.ets         # 「此刻」主动情境雷达
│   ├── SharedStreamView.ets     # 「共享」协作圈子动态流
│   ├── SpacesHubView.ets        # 「空间」专辑与账号安全中心
│   ├── MemoryCardView.ets       # 瀑布流记忆卡片
│   └── MemoraModals.ets         # 召回排序 / 创建加入空间 / 账号登录 / BYOK 配置弹窗
└── services/
    ├── ai/ByokAiService.ets     # 端侧 BYOK 直连 & 后端多模态/语义路由接口
    ├── auth/AuthService.ets     # 华为 Account Kit & 验证码登录会话管理
    ├── harmony/                 # NativeKitsService / ContextEngineService / HapticFeedback
    ├── security/                # SecureVaultService (AssetStoreKit)
    └── storage/                 # LocalMemoryRepository & SyncService
```

---

## 本地开发与构建

### 1. 配置本地环境变量（不入库）
```bash
cp .env.example .env.local
```
在 `.env.local` 中填入你的后端服务地址与区域：
```ini
MEMORA_SERVER_BASE_URL=https://<your-api-id>.execute-api.<your-region>.amazonaws.com
MEMORA_AWS_REGION=<your-region>
```
> 每次执行 `hvigorw` 或在 DevEco Studio 中构建时，`entry/hvigorfile.ts` 会自动读取环境变量或 `.env.local` 生成已忽略的 `entry/src/main/ets/config/LocalEnv.ets`；若未配置，会自动回退到安全占位地址，保证全新克隆即可直接编译通过。

### 2. 编译与真机安装
```bash
ohpm install --all
hvigorw assembleHap --no-daemon
hdc install -r entry/build/default/outputs/default/entry-default-signed.hap
hdc shell aa start -a EntryAbility -b com.timeeternal.memora
```

---

## CI/CD 与 GitHub Secrets 配置

仓库已接入 **GitHub Actions + git-cliff**（见 [`.github/workflows/build.yml`](.github/workflows/build.yml)）：
- 推送 `main` 分支：自动注入 Secrets、编译鸿蒙安装包并更新滚动 `latest` Release；
- 推送 `v*` 标签（如 `git tag v0.2.0 && git push origin v0.2.0`）：自动生成 `git-cliff` 分类更新日志并发布正式 Release。

请在 GitHub 仓库 **Settings → Secrets and variables → Actions** 中配置以下 Secrets：

| Secret 名称 | 必填 | 说明 |
| :--- | :---: | :--- |
| `MEMORA_SERVER_BASE_URL` | 推荐 | 后端 API 网关地址（构建时注入 `LocalEnv.ets`，不写入日志与源码） |
| `MEMORA_AWS_REGION` | 推荐 | 后端部署的 AWS Region（如 `us-east-1`） |
| `OHOS_SIGNING_BUNDLE_B64` | 推荐 | Base64 编码的鸿蒙签名包（含 `.p12`/`.cer`/`.p7b`/`sign-config.json5`），配置后自动产出已签名的 `.app` 与 `.hap` |
