<p align="center">
  <img src="./AppScope/resources/base/media/app_icon.png" width="112" height="112" alt="拾忆 Memora 应用图标" />
</p>

# 拾忆 Memora（HarmonyOS 7 + Android 双端客户端）

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](./LICENSE)
[![Build & Release Memora](https://github.com/TimeEternal/memora-harmony/actions/workflows/build.yml/badge.svg)](https://github.com/TimeEternal/memora-harmony/actions/workflows/build.yml)
[![HarmonyOS 7.0+](https://img.shields.io/badge/HarmonyOS%207.0%2B-API%2026%20%7C%20ArkTS-0A59F7?logo=harmonyos&logoColor=white)](https://developer.huawei.com/consumer/cn/harmonyos/)
[![Android 8.0+](https://img.shields.io/badge/Android%208.0%2B-API%2026%20%7C%20Compose-3DDC84?logo=android&logoColor=white)](https://developer.android.com/compose)
[![Companion Server](https://img.shields.io/badge/Server-memora--server-FF9900?logo=amazonwebservices&logoColor=white)](https://github.com/TimeEternal/memora-server)

**随手一拾，随时可忆。**  
拾忆（Memora）是一款支持 **HarmonyOS 7.0+（API 26 / ArkTS）** 与 **Android 8.0+（API 26 / Kotlin + Jetpack Compose + Material 3）** 的个人生活记忆中心与主动召回助手，配套 AWS Serverless 后端仓库 [`memora-server`](https://github.com/TimeEternal/memora-server)。

> **系统要求**：鸿蒙端最低兼容 **`HarmonyOS 7.0（API 26 / 26.0.0）`**；安卓端最低兼容 **`Android 8.0（API 26）`**。

---

## 界面预览

<p align="center">
  <img src="./docs/screenshots/memora-feed.png" width="290" alt="拾忆 · 双列瀑布流与全局语音光球" />
  &nbsp;&nbsp;&nbsp;&nbsp;
  <img src="./docs/screenshots/memora-now.png" width="290" alt="此刻 · 主动情境雷达与附近记忆" />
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

## 使用教程

> 首次上手建议按 **「安装应用 → 配置 AI 模型（可选 BYOK）→ 长按 `✦` 说话存/问记忆」** 的顺序体验，全程 1 分钟即可跑通。

### 第一步：下载与安装

- **方式 A（直接安装 Release 包）**：前往本仓库 **[Releases](https://github.com/TimeEternal/memora-harmony/releases)** 下载最新安装包（`Memora-harmonyos-release.zip`），解压后通过 `hdc install -r Memora-harmonyos-release.hap` 安装到 **HarmonyOS 7.0+（API 26）** 设备（或上传 `.app` 至华为 AGC 邀请测试）。
- **方式 B（自行编译，连接自己的后端）**：参见下方「本地开发与构建」章节（需 **DevEco Studio SDK 26.0.1+**），配置 `.env.local` 后用 DevEco Studio 或 `hvigorw` 编译安装。

### 第二步：配置 AI 模型（3 种模式任选）

拾忆支持 **端侧离线 + 自带 API Key（BYOK）+ 免费多模态容灾** 三种工作模式：

1. **模式 A · 开箱即用（零配置）**：
   - 默认内置鸿蒙 `Core Vision Kit` 端侧离线 OCR；
   - 若连接到你部署的 [`memora-server`](https://github.com/TimeEternal/memora-server)，无需额外配置即可使用后端的免费多模态容灾链路。
2. **模式 B · 自带大模型 API Key（BYOK，推荐长期主力）**：
   - 打开 App，点击底部导航 **「空间」→「自带模型 BYOK」**；
   - 填写 **API Base URL**、**模型名称** 和 **API Key**，点击保存；
   - 密钥会加密存入鸿蒙 **`AssetStoreKit` 硬件级安全存储**，请求由手机端侧**直连你填写的模型服务商**（仅允许 HTTPS），不经拾忆服务器中转。

   **常用免费 / 高性价比多模态（支持看图）配置参考：**

   | 平台 | 免费额度说明 | API Base URL | 推荐模型名称 | 获取 API Key |
   | :--- | :--- | :--- | :--- | :--- |
   | **魔搭 ModelScope** | 每日免费推理额度 | `https://api-inference.modelscope.cn/v1` | `Qwen/Qwen3.8-Flash-Next` | [ModelScope API 令牌](https://modelscope.cn/my/myaccesstoken) |
   | **智谱 BigModel** | `glm-4v-flash` 永久免费 | `https://open.bigmodel.cn/api/paas/v4` | `glm-4v-flash` 或 `glm-4.1v-thinking-flash` | [智谱开放平台](https://open.bigmodel.cn/usercenter/apikeys) |
   | **OpenRouter** | 多款 `:free` 免费视觉模型 | `https://openrouter.ai/api/v1` | `nvidia/nemotron-3.5-super-vl:free` 或 `google/gemma-4-31b-it:free` | [OpenRouter Keys](https://openrouter.ai/keys) |
   | **任意 OpenAI 兼容服务** | 按各服务商计费 | `https://<你的HTTPS域名>/v1` | 如 `gpt-4o-mini`、`qwen-vl-max` | 对应服务商控制台 |

3. **模式 C · 隐私保护（仅存本机）**：
   - 保存身份证、付款码、验证码等敏感内容时，开启 **「仅存本机 · 不上云」**；
   - 该类记忆会自动拦截，**严禁上传云端，也严禁发送给任何外部 AI 模型**。

### 第三步：日常三大核心用法

#### 1. 长按底部 `✦` 光球说话（最推荐 · 自动判断「存」还是「问」）
- **存记忆（不用先选图）**：按住底部 `✦` 说话，松手即止，例如：
  - *「明天晚上约朋友去吃海底捞火锅」* → 自动识别为「存记忆」，理解探店动机并自动配实景美食图保存；
  - *「我车停在地下二层 A36 车位」* → 自动绑定当前位置与停车位临时卡片。
- **问记忆（自然语言召回）**：按住 `✦` 直接提问，例如：
  - *「上个月朋友推荐的杭州烧烤店叫什么？」* / *「我的取件码是多少？」*
  - AI 按语义相关度排序，直接跳入得分最高的记忆详情页，底部浮窗可一键切换其他相关记忆。
- **一键兜底**：若偶发把「问」误存成了卡片，底部黑色提示条提供 **「其实是想找？去搜索 ›」**，一键撤销存档并立即转入搜索。

#### 2. 轻点底部 `✦` 选图 + 按住补一句
- 轻点 `✦` 打开捕获面板，点击 **「选图」** 导入照片或截图，再按住底部语音按钮补充 2 秒说明；
- App 会自动读取照片 **EXIF 拍摄时间/节假日**、**EXIF 经纬度并解析为真实景点/地标名**（而非原始门牌号），再结合画面内容与语音生成结构化记忆卡。

#### 3. 左右滑切三大页签 + 一键行动
- **此刻（左滑）**：主动情境雷达——展示当前区域、待处理取件码/停车位/临期券，右侧按钮支持 **一键复制码 / 设提醒 / 拉起多地图导航**（自动识别本机已安装的花瓣、高德、百度、腾讯地图）；
- **拾忆（居中默认）**：全部记忆双列瀑布流，点击右上角 **「问搜」** 可随时输入人话检索；
- **共享（右滑）**：与家人、朋友、旅行搭子共享记忆流；在 **「空间」** 可创建共享空间、复制邀请码拉人加入。

### 第四步：账号登录与跨设备同步（可选）
- 本地匿名态即可完整体验核心功能；
- 如需换机云同步或使用共享空间，进入 **「空间 → 账号与云同步」**，支持华为 `Account Kit` 一键登录或手机验证码登录。

---

## 核心特性一览

- **四域清晰信息架构**：「此刻」主动雷达 · 「拾忆」瀑布流与问搜 · 「共享」协作动态流 · 「空间」专辑与安全中心。
- **帧同步跟手页签 & 线性马达反馈**：原生 `Tabs` + `onGestureSwipe` + `onAnimationStart` 弹性滑块与 GPU `.scale()` / `.opacity()` 1:1 跟手同步，搭配 `@kit.SensorServiceKit` 分层微震动。
- **多信号融合意图引擎**：画面像素（多模态 VL）+ EXIF 景点地标 + EXIF 拍摄时间 + 端侧 OCR + 语音口述联合理解动机。
- **零明文密钥工程规范**：服务端地址、区域、签名证书与 API Key 均不入库，全部通过构建期环境变量 / GitHub Secrets 注入。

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
│   ├── FluidPlasmaOrb.ets       # 原生 Canvas 流体粒子光球（多层花瓣 + 轨道微粒）
│   ├── VoiceOrbOverlay.ets      # 浅色毛玻璃高对比语音浮层与一键兜底提示条
│   ├── CaptureSheetView.ets     # 自适应高度多模态捕获面板（骨架屏 / 开关 / 内嵌光球）
│   ├── NowRadarView.ets         # 「此刻」主动情境雷达
│   ├── SharedStreamView.ets     # 「共享」协作圈子动态流
│   ├── SpacesHubView.ets        # 「空间」专辑与账号安全中心（IBestCellGroup）
│   ├── MemoryCardView.ets       # 画廊风瀑布流记忆卡片
│   └── MemoraModals.ets         # 召回排序 / 创建加入空间 / 账号登录 / BYOK 配置弹窗
└── services/
    ├── ai/ByokAiService.ets     # 端侧 BYOK 直连 & 后端多模态/语义路由接口
    ├── auth/AuthService.ets     # 华为 Account Kit & 验证码登录会话管理
    ├── harmony/                 # TextSearchToolkit / MemoryRecallEngine / ContextEngineService / NativeKitsService / HapticFeedback
    ├── security/                # SecureVaultService (AssetStoreKit)
    └── storage/                 # LocalMemoryRepository & SyncService
```

---

## 本地开发与构建

> **环境要求**：DevEco Studio（SDK **`26.0.1` / API 26** 及以上）、真机或模拟器需运行 **HarmonyOS 7.0+（OpenHarmony 7.0）**。

### 1. 配置本地后端地址（不入库）
```bash
git clone https://github.com/TimeEternal/memora-harmony.git
cd memora-harmony
cp .env.example .env.local
```
编辑 `.env.local`，填入你部署的 [`memora-server`](https://github.com/TimeEternal/memora-server) 地址与区域：
```ini
MEMORA_SERVER_BASE_URL=https://<your-api-id>.execute-api.<your-region>.amazonaws.com
MEMORA_AWS_REGION=<your-region>
```
> 每次执行 `hvigorw` 或在 DevEco Studio 中构建时，`entry/hvigorfile.ts` 会自动读取环境变量或 `.env.local` 生成已忽略的 `entry/src/main/ets/config/LocalEnv.ets`；若未配置则回退至安全占位地址，保证全新克隆可直接编译。

### 2. 编译与真机安装（鸿蒙端）
```bash
ohpm install --all
hvigorw assembleHap --no-daemon
hdc install -r entry/build/default/outputs/default/entry-default-signed.hap
hdc shell aa start -a EntryAbility -b com.timeeternal.memora
```

### 3. Android 客户端（`android/`）本地构建
Android 端采用 **Kotlin + Jetpack Compose + Material 3** 与鸿蒙端 1:1 功能对齐：
- **核心能力**：Warm Alabaster & Obsidian Gallery 设计系统、Route B 原生 `Canvas` 流体粒子光球、抗 OCR 空格/拼音/Frecency 检索引擎、ML Kit 端侧中文 OCR、Android `SpeechRecognizer` 语音识别、EXIF 拍摄时间与 GPS/地标识别、多地图导航拉起（高德/百度/腾讯/系统默认）、系统分享接收（`ACTION_SEND` / `ACTION_SEND_MULTIPLE`）、`Android Keystore` AES-256-GCM 加密存储 BYOK 密钥与会话、以及 `memora-server` 云同步。
```bash
cd android
./gradlew testDebugUnitTest assembleRelease --no-daemon
# 产物：android/app/build/outputs/apk/release/app-release.apk
```
> 可在环境变量、`android/local.properties` 或仓库根目录 `.env.local` 中设置 `MEMORA_SERVER_BASE_URL` 与 `MEMORA_AWS_REGION`；未配置时自动以完整的本地离线模式运行。

---

## CI/CD 与 GitHub Secrets 配置

仓库已接入 **GitHub Actions + git-cliff**（见 [`.github/workflows/build.yml`](.github/workflows/build.yml)）：
- 推送 `main` 分支：自动注入 Secrets、编译鸿蒙安装包并更新滚动 `latest` Release；
- 推送 `v*` 标签（如 `git tag v0.2.0 && git push origin v0.2.0`）：自动生成 `git-cliff` 分类更新日志并发布正式 Release。

Fork 本仓库后，在 **Settings → Secrets and variables → Actions** 中配置以下 Secrets：

| Secret 名称 | 必填 | 说明 |
| :--- | :---: | :--- |
| `MEMORA_SERVER_BASE_URL` | 推荐 | 后端 API 网关地址（构建时注入 `LocalEnv.ets`，不写入日志与源码） |
| `MEMORA_AWS_REGION` | 推荐 | 后端部署的 AWS Region（如 `us-east-1`） |
| `OHOS_SIGNING_BUNDLE_B64` | 推荐 | Base64 编码的鸿蒙签名包（含 `.p12`/`.cer`/`.p7b`/`sign-config.json5`），配置后自动产出已签名的 `.app` 与 `.hap` |

---

## 本地检索引擎增强

客户端召回引擎（`TextSearchToolkit.ets` / `MemoryRecallEngine.ets` / `LocalMemoryRepository.ets`）支持：

- **抗 OCR 空格折叠与高亮定位**：检索与高亮共用同一套汉字去空格规范化规则，详情页命中 OCR 原文时自动展开核对并高亮匹配片段；
- **行内与自然语言筛选**：支持 `券:西湖`、`in:周末聚餐`、`7d 烤肉`、`上个月`、`archived:`、`private:` 等筛选表达与条件冲突检测；
- **拼音全拼 / 首字母 / 前缀匹配**：单手输入 `xihu`、`shaok`、`qjm` 即可快速命中标题、地点或备注，并支持常用多音字；
- **Frecency 排序与双阶段稳定归并**：按访问频次与时间衰减在同相关度层级内提权；语音召回先出本地词法结果，云端语义命中仅稳定追加不打乱已有顺序；
- **异步管线状态与防复活保护**：本地维护位掩码管线状态（OCR / AI 增强 / 定位 / 同步）、失败退避与版本/墓碑校验，绝不覆盖用户修改或复活已删记录。

---

## 设计致谢

本仓库保持 **MIT License** 开源，所有检索与业务逻辑代码均为 100% 独立编写的 ArkTS 实现。
- UI 组件库与动效：接入 [`@ibestservices/ibest-ui`](https://github.com/ibestservices/ibest-ui)（`2.2.8`，MIT，用于提醒日期选择器、骨架屏、操作菜单、确认弹窗、开关、分组列表与空状态），流体粒子光球采用原生 ArkUI `Canvas` 自绘（`FluidPlasmaOrb.ets`）。
- 架构设计灵感：「抗 OCR 空格文本折叠与偏移映射、行内筛选语法、拼音分层召回、Frecency 排序、双阶段稳定归并及位掩码异步管线」参考了 [Ciao1019/kestray](https://github.com/Ciao1019/kestray)，特此致谢。
