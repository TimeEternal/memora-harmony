# 拾忆 Memora — 原生鸿蒙客户端 (`memora-harmony`)

**拾忆（Memora）** 是一款面向 **HarmonyOS NEXT（ArkTS / ArkUI）** 的 AI 原生情境记忆与主动召回应用。  
它不是传统的文件夹笔记或被动相册，而是融合 **画面像素（多模态 VL）+ 照片 EXIF 经纬度/景点地标 + 拍摄时间/节假日 + 端侧 OCR + 语音口述**，自动理解用户背后的**动机**，在你需要的时候把记忆主动推到眼前。

> 配套后端仓库：[`memora-server`](https://github.com/TimeEternal/memora-server)（AWS Serverless 原型后端）

---

## 核心特性

### 1. 清晰的四域信息架构
- **此刻（顶栏 Tab 0 · 主动情境雷达）**：深色情境头卡（时段问候 + 当前区域 + 待办/附近统计）→ **⚡ 立刻处理**（取件码/停车位/临期提醒，一键复制或导航）→ **📍 你在附近**（按真实距离升序排列）。
- **拾忆（顶栏 Tab 1 · 全量记忆流 + 自然语言问搜）**：小红书 × 得物风格双列瀑布流，支持自然语言语义提问（如「我车停在哪」「杭州烧烤店叫什么」）。
- **共享（顶栏 Tab 2 · 协作圈子动态流）**：横向共享空间圈子切换、一键复制邀请码与成员归属动态流。
- **空间（底栏 Tab 2 · 专辑与账号安全中心）**：个人/共享视觉空间专辑、华为账号 / 验证码登录、BYOK 模型密钥管理与隐私统计。

### 2. 旗舰级交互与触觉体验
- **帧同步跟手页签**：原生 `Tabs` 结合 `onGestureSwipe` + `onAnimationStart`，顶部弹性滑块与标题 GPU `.scale()` / `.opacity()` 1:1 跟手同步，零延迟、零布局重排。
- **底部 `✦` 全局光球（双模式）**：
  - **轻点**：打开图文/语音捕获面板（支持照片 EXIF GPS 自动转景点地标、EXIF 拍摄时间解析与多模态看图）；
  - **长按说话，松手即止**：AI 自动区分**「存记忆」**与**「问记忆」**——存记忆支持无图自动配实景图与动机归类，问记忆直达得分最高的记忆卡片并附带可切换的相关记忆浮窗，同时提供一键撤销/改搜兜底。
- **线性马达触觉反馈**：基于 `@kit.SensorServiceKit` 封装分层微震动（页签切换 / 轻点 / 光球长按）。
- **多图导航选择器**：通过 `bundleManager.canOpenLink` 自动识别已安装的花瓣地图、高德地图、百度地图、腾讯地图与系统默认地图。

### 3. 安全与隐私设计
- **仓库零明文敏感信息**：后端服务器地址、区域、签名证书与 API Key 均**不提交至 Git**。
- **硬件级密钥存储**：用户登录 Token 与自带大模型 API Key（BYOK）统一加密存入鸿蒙 `AssetStoreKit`。
- **端侧优先与私密隔离**：支持标记「仅存本机」私密记忆，自动拦截外发云端或 AI 模型。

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
