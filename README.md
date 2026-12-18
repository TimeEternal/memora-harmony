# memora-harmony

拾忆（Memora）原生鸿蒙（HarmonyOS NEXT / ArkTS）客户端独立仓库，配套 AWS Serverless 后端仓库 `memora-server`。

## 核心架构
- **三路零摩擦收集**：首页 24 小时新截图收件箱 + 系统分享半模态浮层（2 秒端侧语音补一句）+ 应用内批量选图。
- **双层组织关系**：个人/共享空间（`owner/editor/viewer`）+ 记忆串与关联边（`supersedes / supplement / same_topic`）。
- **认证与密钥安全**：`Account Kit` 华为账号一键登录（后端换码验签）+ 手机验证码登录兜底；Token 与用户自带 API Key 统一存入 `AssetStoreKit` 硬件级安全存储。
- **AI 策略（零垫资）**：
  - 默认：端侧 `Core Vision Kit` 离线 OCR；
  - 增强主路线：**BYOK 用户自带 API Key 端侧直连**（支持 OpenRouter / OpenAI 兼容协议，敏感私密图自动拦截禁止外发）；
  - 原型可选：调用 `memora-server` 的免费模型文本结构化通道（`~z-ai/glm-latest:free`，仅传 OCR 文本与备注）。

## CI 与发版（GitHub Actions + git-cliff）
- 推 `main` 自动构建鸿蒙安装包并更新滚动 `latest` Release；
- 打 `v*` 语义标签（如 `git tag v0.1.0 && git push origin v0.1.0`）自动生成 `git-cliff` 中文分类更新日志并发布正式 Release；
- 在 GitHub 仓库 Secrets 中配置 `OHOS_SIGNING_BUNDLE_B64` 即可自动产出已签名的 `.app` 与 `.hap`。
