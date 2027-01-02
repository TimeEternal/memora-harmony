# 拾忆 Memora · UI/UX 与双端客户端架构设计规范

视觉定调：**Warm Alabaster & Obsidian Gallery**（温润雪花石膏白画布 × 曜石黑主动感知雷达 × 克制高对比微点缀），融合画廊式双列瀑布流、极简高对比排版与清晰的信息行动层级。

本规范在 **HarmonyOS 7.0+（API 26 / ArkTS）** 与 **Android 8.0+（API 26 / Kotlin + Jetpack Compose + Material 3）** 双端保持 **1:1 视觉 Token、无障碍双通道编码、UI 呈现模型与领域召回/同步架构对齐**。

---

## 1. 核心 Design Tokens（[`MemoraTheme.ets`](../entry/src/main/ets/theme/MemoraTheme.ets) / [`MemoraTheme.kt`](../android/app/src/main/java/com/timeeternal/memora/theme/MemoraTheme.kt)）

| 语义分类 | ArkTS (`MemoraTheme`) | Compose (`MemoraThemeTokens`) | 色值 / 规格 | 用途说明 |
| :--- | :--- | :--- | :--- | :--- |
| **画布底色** | `BG_CANVAS` | `BgCanvas` | `#F6F5F2` | 全局温润灰白画布底色，降低长时间浏览眩光 |
| **卡片表层** | `BG_CARD` / `BG_SUBTLE` | `BgCard` / `BgSubtle` | `#FFFFFF` / `#EFECE7` | 瀑布流卡片、弹窗底板与次级胶囊填充 |
| **曜石深色表面** | `BG_OBSIDIAN` / `BG_OBSIDIAN_ELEVATED` | `BgObsidian` / `BgObsidianElevated` | `#12131A` / `#1A1C28` | 全局主行动键、暗色浮层与高对比强调块 |
| **主动雷达渐变** | `RADAR_START` → `RADAR_MIDDLE` → `RADAR_END` | `RadarStart` → `RadarMiddle` → `RadarEnd` | `#121420` → `#1D1930` → `#122226` | 「此刻」情境感知雷达主卡三段线性渐变 |
| **细描边与分割** | `BORDER_HAIRLINE` / `BORDER_STRONG` | `BorderHairline` / `BorderStrong` | `#E8E5DF` / `#DDD8CF` | `0.5vp`/`0.5dp` 卡片极细描边与高亮边框 |
| **墨色文字层级** | `INK_PRIMARY` / `INK_SECONDARY` / `INK_MUTED` | `InkPrimary` / `InkSecondary` / `InkMuted` | `#141418` / `#575B66` / `#676C77` | 主标题、正文摘要与弱元信息三级对比 |
| **紧迫珊瑚微点缀** | `ACCENT_CORAL` / `CORAL_TEXT` / `ACCENT_CORAL_SOFT` | `AccentCoral` / `CoralText` / `AccentCoralSoft` | `#F43F5E` / `#BE123C` / `#FFF1F2` | 临期提醒、待办计数角标与检索命中高亮（暗底采用 `CORAL_ON_DARK` `#FF6B81`） |
| **生效薄荷微点缀** | `ACCENT_MINT` / `MINT_TEXT` / `ACCENT_MINT_SOFT` | `AccentMint` / `MintText` / `AccentMintSoft` | `#0D9488` / `#0F766E` / `#E6F7F5` | 共享空间、地理围栏与匹配度胶囊（暗底采用 `MINT_ON_DARK` `#5EEAD4`） |
| **AI 紫罗兰微点缀** | `ACCENT_VIOLET` / `ACCENT_VIOLET_SOFT` | `AccentViolet` / `AccentVioletSoft` | `#7C3AED` / `#F3EEFF` | AI 动机标签、语义召回徽标与洞察面板 |
| **圆角与间距系统** | `RADIUS_CARD` / `RADIUS_SHEET` / `RADIUS_DOCK` | `RadiusCard` / `RadiusSheet` / `RadiusDock` | `18` / `28` / `32` (`vp`/`dp`) | 卡片圆角 `18`、半模态面板 `28`、悬浮底栏 `32`、页边距 `16`、列间距 `12`、主按钮高度 `44` |

- **等宽数字排版（Tabular Numerals）**：距离、匹配百分比、待办计数、取件码与金额统一启用 `fontFeatureSettings = "tnum"`（`MemoraThemeTokens.tabularStyle`），防止动态刷新或列表对齐时发生数字跳动。
- **色彩解析有界缓存**：Android 端 `parseHexColor(hex, fallback)` 内置 128 槽位 `ConcurrentHashMap` 缓存，消除自定义卡片主题色在重组期间的重复十六进制解析。

---

## 2. 红绿色弱友好的双通道无障碍设计（Deuteranopia-Safe Dual-Channel Design）

为保障红绿色弱（Deuteranopia）及强光户外场景下的瞬时可读性，拾忆全面执行**「色彩 + 几何符号/数字」双通道冗余编码规范**——任何状态绝不单靠红/绿颜色区分：

### 2.1 顶栏 `此刻` 数字待办角标（替代纯色小红点）
- 当存在临时卡片、停车记录或临期提醒（`nowUrgentMemories` 非空）时，顶栏 `此刻` 页签**弃用纯色无文字小红点**，改为高对比珊瑚色胶囊内嵌**等宽数字待办计数角标**（直接展示待处理项数），让用户无需分辨红绿即可一眼获知是否存在紧急事项及其数量。

### 2.2 空间归属与隐私三态符号前缀（`🔒` / `◎` / `•`）
在瀑布流卡片底栏（[`MemoryCardView.ets`](../entry/src/main/ets/components/MemoryCardView.ets) / [`MemoryCardView.kt`](../android/app/src/main/java/com/timeeternal/memora/ui/components/MemoryCardView.kt)）与共享流筛选胶囊（[`SharedStreamView.ets`](../entry/src/main/ets/components/SharedStreamView.ets) / [`SharedStreamView.kt`](../android/app/src/main/java/com/timeeternal/memora/ui/components/SharedStreamView.kt)）中，状态圆点始终配对显式符号前缀（由 `MemoryFormatters` 统一产出 `spacePrefixSymbol` + `spaceDisplayLabel`）：

| 状态类别 | 符号前缀 | 展示文案示例 | 辅助圆点色 | 业务与安全语义 |
| :--- | :---: | :--- | :--- | :--- |
| **本机私密记忆** | `🔒` | `🔒 仅存本机` | `INK_MUTED` (`#676C77`) | `privacy == "local_only"`，物理阻断云同步与外部大模型调用 |
| **共享协作空间** | `◎` | `◎ 周末聚餐` / `◎ 周末聚餐 · 3人` | `ACCENT_MINT` (`#0D9488`) | `isSharedSpace == true`，支持邀请码加入与多成员动态流同步 |
| **个人云同步空间** | `•` | `• 我的拾忆` | `INK_PRIMARY` (`#141418`) | 个人默认/自定义空间，支持跨设备加密云同步 |

### 2.3 卡片叠层与「此刻」雷达状态胶囊（`⏰` / `⚡` / `📍`）
- **`⏰` 期限与预约提醒**：卡片左下角紧迫胶囊（`urgencyPill`，如 `⏰ 剩2天预约`）、雷达待办默认标签 `⏰ 待处理` 以及雷达主卡统计项 `⏰ 待办 / 临时`。
- **`⚡` 临时生命周期卡片**：取件码、临时车位等短期有效记忆（`lifecycle == "temp"`）在雷达列表中标记为 `⚡ 临时卡片`（或保留 `⚡` 前缀紧迫徽标），与中长期截止事项清晰区分。
- **`📍` 地理围栏与距离定位**：卡片左上角毛玻璃定位胶囊（`locationPill`，如 `📍 西湖 320m`）、雷达附近记忆距离胶囊（`radarNearbyTag`，如 `📍 320m` 或 `📍 围栏已开`）、雷达统计项 `📍 附近记忆` 以及共享流地点标签 `📍 <地点名>`。

### 2.4 主动召回匹配来源徽标（`RecallMatchKind`：`⏰` / `🅿` / `🔑` / `拼` / `✦` / `◈`）
在语音/问搜召回排序面板 `RankedRecallModal`（[`MemoraModals.ets`](../entry/src/main/ets/components/MemoraModals.ets) / [`MemoraModals.kt`](../android/app/src/main/java/com/timeeternal/memora/ui/components/MemoraModals.kt)）中，每条候选记忆均通过 `ScoredRecallCandidate.accessibleMatchLabel` 渲染带唯一前置符号的来源徽标：

| `RecallMatchKind` | 徽标前缀 | 渲染文案示例 | 触发通道 |
| :--- | :---: | :--- | :--- |
| `DEADLINE` (`'deadline'`) | `⏰` | `⏰ 期限提醒` | `DeadlineRecallStrategy` 命中到期/预约/复查/待办意图 |
| `PARKING` (`'parking'`) | `🅿` | `🅿 停车定位` | `ParkingRecallStrategy` 命中找车/停车位意图 |
| `CODE_VOUCHER` (`'code_voucher'`) | `🔑` | `🔑 凭证取件` | `CodeVoucherRecallStrategy` 命中取件码/快递码/核销券码意图 |
| `PINYIN` (`'pinyin'`) | `拼` | `拼 拼音首字母` | 词法未直接命中时，通过全拼/首字母/前缀匹配兜底命中 |
| `FILTER` / `LEXICAL` (`'filter'` / `'lexical'`) | `✦` | `✦ 标题与备注` / `✦ 图片文字 OCR` / `✦ 筛选命中` | 行内筛选条件命中或多层级抗空格折叠词法命中 |
| `SEMANTIC` (`'semantic'`) | `◈` | `◈ <来源> · 补充` | 第二阶段云端向量/多模态语义召回稳定追加项 |

---

## 3. 四域信息架构与核心交互流程

1. **主页协调器（[`Index.ets`](../entry/src/main/ets/pages/Index.ets) / [`HomeScreen.kt`](../android/app/src/main/java/com/timeeternal/memora/ui/screens/HomeScreen.kt)）**：
   - **顶栏三域跟手页签**：`此刻`（带待办数字角标的主动情境雷达 `NowRadarView`）· `拾忆`（双列视觉瀑布流 + 单行频道胶囊 `全部` / `附近` / `待预约` / `探店` / `取件` / `私密` + 商圈主动推荐横幅）· `共享`（协作空间动态流 `SharedStreamView`），右侧常驻 `问搜` 检索入口；
   - **底部悬浮毛玻璃 Dock**：左侧 `拾忆` | **居中原生 `Canvas` 流体粒子光球（[`FluidPlasmaOrb.ets`](../entry/src/main/ets/components/FluidPlasmaOrb.ets) / [`FluidPlasmaOrb.kt`](../android/app/src/main/java/com/timeeternal/memora/ui/components/FluidPlasmaOrb.kt)）** | 右侧 `空间`（[`SpacesHubView.ets`](../entry/src/main/ets/components/SpacesHubView.ets) / [`SpacesHubView.kt`](../android/app/src/main/java/com/timeeternal/memora/ui/components/SpacesHubView.kt)）；
   - **光球双模态手势**：**轻点**展开多模态捕获面板 `CaptureSheetView`；**长按说话**唤起 `GlobalVoiceOrbCapsule`（[`VoiceOrbOverlay.ets`](../entry/src/main/ets/components/VoiceOrbOverlay.ets) / [`VoiceOrbOverlay.kt`](../android/app/src/main/java/com/timeeternal/memora/ui/components/VoiceOrbOverlay.kt)），松手自动判定「存记忆（SAVE）」或「问记忆（ASK）」，并在存档后通过 `OrbSwitchBanner` 提供 `其实是想找？去搜索 ›` 一键纠偏。
2. **多模态捕获面板（[`CaptureSheetView.ets`](../entry/src/main/ets/components/CaptureSheetView.ets) / [`CaptureSheetView.kt`](../android/app/src/main/java/com/timeeternal/memora/ui/components/CaptureSheetView.kt)）**：
   - 导入照片/截图或接收系统分享后立即落盘沙箱，并行提取端侧离线 OCR、照片 EXIF 拍摄时间与 EXIF 经纬度逆地理地标候选；
   - 若 `ByokAiService.isLikelySensitive` 检测到身份证号、银行卡或一次性验证码，自动强制开启 `🔒 仅存本机` 并阻断云端推理。
3. **记忆详情与行动页（[`MemoryDetailPage.ets`](../entry/src/main/ets/pages/MemoryDetailPage.ets) / [`MemoryDetailScreen.kt`](../android/app/src/main/java/com/timeeternal/memora/ui/screens/MemoryDetailScreen.kt)）**：
   - 展示全宽头图或凭证卡片、语音备注、命中高亮的 OCR 原文折叠核对区、地理围栏开关、双向关联记忆串，以及吸底一键行动栏（复制取件码/券码、设提醒、拉起本机多地图导航、归档完成）。

---

## 4. UI 呈现解耦与高性能渲染架构（UI Presentation & Rendering Architecture）

```mermaid
flowchart LR
  Card["MemoryCard (@Immutable)"] -->|"resolvePresentation(card)"| Formatter["MemoryFormatters (256-entry LRU + MRU Fast Path)"]
  Formatter --> Pres["MemoryCardPresentation (@Immutable)"]
  Pres --> Hero["CardHeroModel: Photo | TextHero"]
  Pres --> Pills["Dual-Channel Pills: 📍 / ⏰ / ⚡ + 🔒 / ◎ / •"]
  Hero --> Masonry["MemoryCardView (2-Col Masonry)"]
  Hero --> Stream["SharedStreamView (LazyColumn)"]
  Hero --> Modal["RankedRecallModal (#1 Hero & Peers)"]
  Pills --> Radar["NowRadarView (LazyColumn)"]
  Pills --> Masonry
```

### 4.1 精简密封头图模型 `CardHeroModel`（`Photo` vs `TextHero`）
- 在 [`MemoryFormatters.kt`](../android/app/src/main/java/com/timeeternal/memora/utils/MemoryFormatters.kt) 中定义精简密封接口 `CardHeroModel`，仅保留两个正交渲染分支并在 `MemoryCardView`、`SharedStreamView` 与 `RankedRecallModal` 间完全复用：
  - `CardHeroModel.Photo`：包含本地沙箱图片、远端签名图片或内置实景视觉类型（`photo_food` / `photo_desk`），叠加底部 `54dp`/`54vp` 渐变暗角保障白色胶囊可读性；
  - `CardHeroModel.TextHero(eyebrow, headline, subline, isProminentCode)`：无图结构化排版卡片（`PRIVATE` / `VOUCHER` / `PICKUP` / `UPDATE` 等眉标），当 `isProminentCode == true`（取件码/核销券）时自动切换 `22sp`/`22vp` 等宽粗体大字突出展示核心凭证号。
- 鸿蒙端 [`MemoryFormatters.ets`](../entry/src/main/ets/utils/MemoryFormatters.ets) 在 ArkTS 严格类型约束下输出等价扁平字段（`hasPhoto`、`eyebrow`、`isProminentCodeHero`、`clampedHeroHeight`），跨组件共享同一套映射逻辑。

### 4.2 预格式化 `MemoryCardPresentation` 与双端记忆化
- **零滚动帧格式化开销**：`MemoryFormatters.resolvePresentation(card)` 将头图高度钳制（`[112, 220]`）、十六进制主题色解析、米/千米距离换算、商圈后缀裁剪以及无障碍前缀拼装一次性预计算为不可变的 `MemoryCardPresentation`，底层由 256 容量有界 LRU 缓存托管（复合缓存键覆盖 `memoryId`、`syncVersion`、`location.distanceMeters`、`urgencyBadge`、`relatedMemoryIds` 长度、`threadCount`、`lifecycle`、`privacy`、`visualKind` 与 `heroHeadline`）。
- **Jetpack Compose 精确重组跳过**：所有领域模型（`MemoryCard`、`LocationContext`、`ExtractedFields`、`SpaceItem`）与呈现模型均标注 `@Immutable`，组件层通过 `remember(card) { MemoryFormatters.resolvePresentation(card) }` 以完整 `MemoryCard` 实例为记忆键——列表滚动时直接跳过未变更卡片重组，而在建立双向关联（`relatedMemoryIds` 变更）或定位距离刷新时立即精准失效重算。
- **ArkTS 单次解析 `@Builder` 传递与 1-Slot MRU 快路径**：`MemoryCardView.ets` 与 `NowRadarView.ets` 在每次组件 `build()` 中仅调用一次 `resolvePresentation` 并将结果作为参数传入 `CardInner`、`NonPhotoHero`、`ActionableCardRow`、`CardThumbnail` 等 `@Builder` 子函数（同时缓存 `now_geofence` 本地化资源字符串避免逐行同步查询 `resourceManager`）；`MemoryFormatters.ets` 额外维护 `lastHitKey` / `lastHitPres` 与 `mruKey` 快路径，连续命中同一卡片时零 `Map` 删插抖动。

### 4.3 长列表虚拟化（`LazyColumn` & 预计算视图切片）
- **Android 端**：[`NowRadarView.kt`](../android/app/src/main/java/com/timeeternal/memora/ui/components/NowRadarView.kt) 与 [`SharedStreamView.kt`](../android/app/src/main/java/com/timeeternal/memora/ui/components/SharedStreamView.kt) 全面采用 `LazyColumn` 虚拟化容器，为雷达主卡、分区标题、待办/附近行与共享动态卡配置稳定 `key`（如 `"urg_${it.memoryId}"`、`"near_${it.memoryId}"`、`"shared_${it.memoryId}"`）与 `contentType`，配合主瀑布流 `LazyVerticalStaggeredGrid` 实现高帧率滑动回收。
- **HarmonyOS 端**：`Index.refreshFeed()` 在状态变更时一次性预计算 `leftMemories`、`rightMemories`、`nowUrgentMemories`、`nowNearbyMemories` 与 `sharedMemories` 切片，`build()` 内零重复过滤，并通过包含 `memoryId`、`syncVersion` 与 `distanceMeters` 的稳定键驱动 `ForEach` 差量更新。

---

## 5. 主动召回引擎与单飞云同步架构（Active Recall & Sync Design）

```mermaid
flowchart TD
  subgraph Recall["本地混合主动召回管线 (MemoryRecallEngine)"]
    Q["自然语言 / 行内筛选输入"] --> Parse["TextSearchToolkit.parseSearchQuery"]
    Parse --> Index["MemorySearchIndex.compile (512-entry LRU, syncVersion 校验)"]
    Index --> Reg["RecallIntentStrategy 可插拔策略注册表"]
    Reg -->|"deadline (⏰)"| S1["DeadlineRecallStrategy"]
    Reg -->|"parking (🅿)"| S2["ParkingRecallStrategy"]
    Reg -->|"code_voucher (🔑, 排除车位卡)"| S3["CodeVoucherRecallStrategy"]
    Reg -->|"未命中专属策略"| Lex["多级词法 + 同义词/二元词组 + 拼音兜底 (拼) + Frecency"]
    S1 & S2 & S3 & Lex --> Merge["mergeRecallCandidates (+ 云端语义补充 ◈)"]
  end

  subgraph Network["网络传输与单飞缓存管线 (HttpClient + SyncService)"]
    Call["SyncService / AuthService / ByokAiService"] --> Cache["BoundedSingleFlightCache (LRU + TTL + 并发单飞合并)"]
    Cache --> Pipe["HttpRequestInterceptor 管线 (X-Memora-Client + Bearer Token)"]
    Pipe --> Pool["ApiTimeoutProfile 池化客户端 / NetworkKit 确定性销毁"]
  end
```

### 5.1 按版本记忆化的预折叠检索索引 `MemorySearchIndex`
- 在 [`MemoryRecallEngine.ets`](../entry/src/main/ets/services/harmony/MemoryRecallEngine.ets) 与 [`MemoryRecallEngine.kt`](../android/app/src/main/java/com/timeeternal/memora/services/engine/MemoryRecallEngine.kt) 中，`MemorySearchIndex` 维护容量上限为 `512` 的有界 LRU 索引，缓存每张卡片在特定 `syncVersion` 下的预折叠文档 `CompiledMemoryDoc`（一次性折叠 `spaceNameFold`、`titleNoteFold`、`locationFold`、`tagsFold`、`ocrFold` 及组合检索串）。
- **收益与一致性**：用户连续输入检索词时无需对每张卡片重复执行 5 次抗 OCR 空格折叠与字符串拼接；当卡片编辑升级 `syncVersion` 时自动重编译，当卡片在 [`LocalMemoryRepository.ets`](../entry/src/main/ets/services/storage/LocalMemoryRepository.ets) / [`LocalMemoryRepository.kt`](../android/app/src/main/java/com/timeeternal/memora/services/storage/LocalMemoryRepository.kt) 中被删除或撤销存档时同步调用 `MemorySearchIndex.evict(memoryId)` 立即驱逐。

### 5.2 可插拔 `RecallIntentStrategy` 策略注册表
- `MemoryRecallEngine` 暴露 `RecallIntentStrategy` 接口（`id`、`matches(foldedQuery)`、`evaluate(...)`）及 `registerStrategy` / `unregisterStrategy` 注册入口；自定义策略按注册逆序优先于内置策略执行，无需修改引擎主干即可扩展垂直生活场景。
- **三大内置领域策略**：
  1. **`DeadlineRecallStrategy`（`id = "deadline"`，徽标 `⏰`）**：识别「到期 / 快过 / 截止 / 预约 / 待办 / 提醒 / 复查」等时效意图，聚合带 `urgencyBadge` 或卡券/通知/医疗/票务类别的待处理记忆。
  2. **`ParkingRecallStrategy`（`id = "parking"`，徽标 `🅿`）**：识别「车停 / 车位 / 停车 / 找车」意图，直达最近停车记录与楼层车位号。
  3. **`CodeVoucherRecallStrategy`（`id = "code_voucher"`，徽标 `🔑`）**：识别「取件码 / 快递码 / 券码 / 核销码」意图，具备两项关键防误召回设计：
     - **显式排除停车位卡片**：过滤掉 `category == "parking"` 的卡片（避免保存在 `pickupOrVoucherCode` 字段中的 `B2-A36` 等车位号混入取件码/券码问答）；
     - **防毫秒时间戳溢出的双键比较器**：按「目标类别匹配提权（`1` vs `0`，区分找券码 `coupon` 与找取件码 `pickup`）→ `syncVersion` 降序」进行两级独立比较排序，彻底规避将 13 位毫秒级 epoch `syncVersion` 参与乘法加权时可能引发的整数/精度溢出。

### 5.3 可组合 `HttpRequestInterceptor` 管线与连接池管理
- **端点与超时收敛**：[`HttpClient.ets`](../entry/src/main/ets/services/network/HttpClient.ets) 与 [`HttpClient.kt`](../android/app/src/main/java/com/timeeternal/memora/services/network/HttpClient.kt) 统一维护 `MemoraEndpoints` 路径常量与五档 `ApiTimeoutProfile` 超时预设（`FAST_REALTIME` 5s/7s、`PHOTO_VISION` 8s/16s、`STANDARD` 10s/20s、`AI_ENRICH` 12s/20s、`BYOK_COMPLETION` 10s/25s）。
- **连接池复用与资源回收**：Android 端通过 `sharedClient.newBuilder()` 按 `(connectTimeoutSec, readTimeoutSec)` 键在 `derivedClients` 中池化复用底层连接池与线程池，杜绝逐请求新建 `OkHttpClient`；鸿蒙端在 `try / finally` 中确定性调用 `req.destroy()` 释放 `@kit.NetworkKit` 句柄。
- **请求拦截器隔离**：[`AuthService.ets`](../entry/src/main/ets/services/auth/AuthService.ets) 与 [`AuthService.kt`](../android/app/src/main/java/com/timeeternal/memora/services/auth/AuthService.kt) 注册服务端作用域的 `HttpRequestInterceptor`——仅当请求目标匹配 `SERVER_BASE_URL` 时自动注入 `X-Memora-Client`（`harmonyos` / `android`）与当前会话 `Bearer` 令牌，确保端侧直连第三方 BYOK 模型服务商时绝不附带拾忆会话凭证。
- **强类型 DTO 包络**：[`SyncService.kt`](../android/app/src/main/java/com/timeeternal/memora/services/storage/SyncService.kt) 与 `AuthService.kt` 使用 `@Serializable` 强类型响应包络（`SpacesEnvelope`、`SpaceEnvelope`、`LinkEnvelope`、`ContextRecommendationsEnvelope`、`PresignUploadSlot`、`AuthBundleDto`）单次反序列化，消除动态 `JsonElement` 二次序列化开销。

### 5.4 抗取消死锁的 `BoundedSingleFlightCache` 与会话缓存清理
- **并发单飞合并与协程取消安全**：`BoundedSingleFlightCache` 同时实现有界 LRU 淘汰、TTL 过期校验与同键并发请求单飞合并（N 个并发调用共享同一次上游请求，异常绝不写入缓存）。Kotlin 实现采用**非挂起 `synchronized(lock)` 仅包裹内存 `store` / `inFlight` 字典读写**，将挂起的 `loader()` 与 `existingDeferred.await()` 置于锁外执行——即使发起方协程在网络请求途中被取消，`catch` 块也能无阻塞清理 `inFlight` 槽位并将异常传播给等待者，彻底杜绝挂起锁在取消竞争下卡死后续请求。
- **三大云同步缓存策略（[`SyncService.ets`](../entry/src/main/ets/services/storage/SyncService.ets) / [`SyncService.kt`](../android/app/src/main/java/com/timeeternal/memora/services/storage/SyncService.kt)）**：
  1. **空间列表缓存（`spacesCache`，上限 8，TTL 30s）**：合并首页与空间页并发拉取，调用 `createSpace` 或 `joinSharedSpace` 成功后主动 `invalidate`；
  2. **~110m GPS 网格情境推荐缓存（`recommendationsCache`，上限 32，TTL 45s）**：`buildRecommendationCacheKey` 将经纬度按小数点后 3 位量化（`round(lat * 1000)`，约 **110 米网格**）并结合商圈名分桶，消除细微 GPS 漂移引发的重复推荐请求；
  3. **S3 预签名上传槽位复用（`presignUploadCache`，上限 64，TTL 240s）**：以 `cloudSpaceId|assetDigestKey|byteSize` 为键缓存短期有效的 S3 预签名 `PUT` 地址，弱网上传重试时直接复用已有预签名槽位，并在 `POST /v1/assets` 资产注册成功后立即 `invalidate` 消费该单次槽位。
- **登出同步失效保护**：`AuthService.signOutLocal()`（以及短信验证码登录切换新会话时）**同步调用 `SyncService.invalidateAllCaches()`** 并清除硬件级安全存储（`AssetStoreKit` / `Android Keystore`）中的令牌，确保账号退出或切换后内存与磁盘均零跨账号数据残留。

---

## 6. 自动化测试与质量门禁

Android 核心领域逻辑由 [`MemoraCoreTest.kt`](../android/app/src/test/java/com/timeeternal/memora/MemoraCoreTest.kt) 中的 **15 项 JUnit 单元测试**持续守护，覆盖：
- 抗 OCR 空格折叠与跨空格高亮片段切分、全拼/首字母拼音检索、行内筛选语法与冲突检测、中文相对日期解析；
- 语音 `SAVE` vs `ASK` 意图路由、身份证与验证码敏感隐私拦截、停车/取件场景草稿推断与 Haversine 球面距离计算；
- `BoundedSingleFlightCache` 并发单飞合并/协程取消恢复/LRU 淘汰、`HttpClient` 超时客户端池化与 `HttpRequestInterceptor` 链、DTO 包络反序列化与 ~110m GPS 网格缓存键量化；
- `MemorySearchIndex` 按 `syncVersion` 记忆化与删除驱逐、`RecallIntentStrategy` 自定义注册/车位排除/毫秒级 `syncVersion` 安全排序，以及 `CardHeroModel` / `MemoryCardPresentation` 关联记忆变更失效验证。

本地校验命令：

```bash
cd android
./gradlew testDebugUnitTest compileReleaseKotlin --no-daemon
```
