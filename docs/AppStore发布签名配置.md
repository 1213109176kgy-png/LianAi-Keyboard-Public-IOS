# App Store 发布签名

2026-11-22 配置。发布签名与现有开发测试签名分开维护，内购未修改。

## 已签发与安装

- 公司 Team：`496P9UW276`。
- Apple Distribution：Shenzhen Bahuang Technology Co., Ltd。
- 证书 SHA-1：`963BC1CF19848D97CB6406E3A43F659C1AA04449`。
- 证书及两份描述文件到期时间：2027-11-22 09:43:17（北京时间）。
- 主 App：`com.lianai.keyboard.ios`，描述文件 `LianAi Main AppStore 20261122`。
- 键盘扩展：`com.lianai.keyboard.ios.Keyboard`，描述文件 `LianAi Keyboard AppStore 20261122`。

两份描述文件已解码验证：均为 App Store 分发配置，无设备清单，`get-task-allow = false`，绑定上述发布证书，包含 `group.com.bahuang.lianai.keyboard`，允许共享 Keychain 组 `496P9UW276.com.lianai.keyboard.shared`。

## 本机使用

```bash
bash scripts/archive_app_store.sh
```

脚本通过 `-xcconfig config/StoreSigning.xcconfig` 对本次 Release 归档应用发布配置，再使用 `config/ExportOptions-AppStore.plist` 以 `app-store-connect` 方式导出 IPA，并执行已有逐 bundle 签名校验。默认输出到 `.build-artifacts/AppStore-时间戳/`。脚本只在本机归档、导出，不上传、不提审。

日常 `LianAiKeyboard` scheme 的 Debug / Release 配置继续使用原开发签名。直接在 Xcode 点 Archive 不会自动使用这份独立发布配置；需要使用上面的脚本，或在 Organizer 分发时选择相应发布签名。请勿继续使用历史测试包里的 `method = debugging` 导出设置。

本机发布配置、证书、私钥、加密 P12 及密码文件位于被 Git 忽略的 `config/` 对应文件和 `signing-local/2026-11-22-distribution/`。私钥目录只允许当前用户访问。迁移机器时需同时导入 P12（含私钥）与两份描述文件，不能只拷贝 `.cer`。请将 P12 与密码分开保管，不要提交到源码仓库。

其他机器可复制 `config/StoreSigning.xcconfig.example`，填写自己的 Team 和描述文件名称，并提供对应 ExportOptions 配置。

## 验证状态

- Xcode 已正确解析两个 Target 的公司 Team、Apple Distribution 身份与各自的发布描述文件名称。
- 本机钥匙串已识别为有效发布签名身份。
- 正式归档与 App Store IPA 导出成功：`.build-artifacts/AppStore-20261122-b42/export/LianAiKeyboard.ipa`，版本 `1.5.9 (42)`。
- 导出 IPA 逐 bundle 签名校验通过；再次解包核对两端均为 Apple Distribution 签名、`get-task-allow = false`、App Store 描述文件及匹配的共享权限，未包含 XCTest 测试包。
- 机器可读核对结果与 SHA-256：`.build-artifacts/AppStore-20261122-b42/signing-verification.json`。
- 未执行 App Store Connect 服务端上传验证；本次未上传或提交审核。

这份记录仅覆盖签名和本机打包。App Store Connect 的应用资料、隐私申报、内购与审核仍需后续完成。

## 统一证书资料目录

发布资料已汇总到项目根目录的 `证书申请/2026-11-22-正式发布/`，与现有 `证书申请/2026-11-19/` 测试资料并列。包含加密 P12、密码、公开证书、原始私钥、CSR、两份发布描述文件、发布配置、迁移说明及 SHA-256 清单；已核对复制文件哈希和 P12 可读取性。原本机备份继续保留。

## App Store Connect 应用记录

2026-11-22 已创建应用，当前为准备提交，未上传构建或提交审核。

- 商店名称：恋爱键盘-AI聊天输入法（原名称“恋爱键盘”被占用，经用户选定替代名称）。
- 平台：iOS；主要语言：简体中文。
- 公司名称：深圳市八荒科技有限公司。
- Apple ID：`6837862000`。
- Bundle ID：`com.lianai.keyboard.ios`。
- SKU：`lianai-keyboard-ios`。
- 管理地址：https://appstoreconnect.apple.com/apps/6837862000/distribution
- `config/Build.xcconfig` 已回填 `LIANAI_APP_STORE_ID = 6837862000`。此前导出的 IPA 尚不含此次配置变更，下次打包自动生效。
- 后台自动创建的首个版本为 `1.0`，后续上传现有 `1.5.9 (42)` 构建并准备提审时，应同步后台版本号。

本次仅创建应用记录，未填报欧盟交易商状态、中国大陆 AIGC / 安全评估等合规声明，未更改内购。

## 2026-11-22 正式包上传与产品草稿

- 最终归档目录：`.build-artifacts/AppStore-20261122-AppleID-iPadFix-b42/`。
- 正式 IPA：`export/LianAiKeyboard.ipa`，版本 `1.5.9 (42)`，包含 `AppStoreID = 6837862000`。
- 苹果服务端曾拒绝原 iPad 方向声明，现已添加 iPad 专用的四方向声明，保留 iPhone 原有三方向设置；重新归档、导出及逐 bundle 签名校验通过。
- 最终上传日志确认 `Upload succeeded` / `EXPORT SUCCEEDED`。构建已在 App Store Connect 完成处理并关联至 1.5.9 草稿。
- 按当前代码仅使用系统提供的加密/HTTPS 与 CryptoKit 的情况，已填写构建加密使用说明，后台不再显示缺少出口合规证明。
- 商店名称、简体中文副标题、推广文本、产品描述、关键词、版权、主要类别“工具”、次要类别“效率”、版本及审核功能说明已保存。
- 按约会与人际关系主题及偶尔成人暗示主题填写年龄问卷，苹果计算为 18+（韩国 19+，旧系统另有分级）。
- 必填 iPhone 中等显示屏截图 2 张（1206×2622，现有真实运行截图：首页与键盘帮你回界面）；iPad 13 英寸截图 1 张（2064×2752，本次模拟器真实首页截图）已上传。6.9 英寸原始截图也已保存在 `.build-artifacts/AppStore-20261122-assets/`，未额外上传至选填槽位。
- 技术支持网址：`https://lianai.bahuang.tech/h5/contact.html`。
- 营销网址：`https://lianai.bahuang.tech/h5/`。
- 隐私政策网址：`https://lianai.bahuang.tech/h5/privacy.html`。
- 用户隐私选择网址：`https://lianai.bahuang.tech/h5/privacy.html#rights`。
- 状态仍为“准备提交”，选择手动发布，未添加以供审核、未提交审核、未发布 App。

### 仍需补充 / 后续处理

- 审核联系人与审核测试账号已由用户在后台补充；敏感值不记录在本文。
- App 隐私 9 项数据类型及用途已完成，经用户确认后发布；详见下方补充记录。
- 内容版权说明已保存；价格、销售范围及相应地区资质仍需按实际上线安排核实，未代填未知备案证明。
- 中国大陆分发页面提示的 AIGC 服务声明、备案和安全评估资料尚待真实材料。
- iOS 支付仍为原支付宝流程，未接苹果内购；iOS 账号自助永久删除接口仍未实现。本次未改业务功能。

## 2026-11-22 隐私与内容版权补充

- 内容版权已选择“包含、显示或会访问第三方内容，并拥有必要权利”，页面保存后复核。依据仓库 `THIRD_PARTY_NOTICES.md` 与随包知识库 MIT 许可，不将第三方内容声明为全部自有。
- App 隐私已完成 9 类：电话号码、电子邮件或短信、照片或视频、音频数据、其他用户内容、用户 ID、购买历史记录、产品交互、其他使用数据。
- 以上全部为“与用户身份关联”，全部不用于追踪；均用于 App 功能，用户 ID、购买历史记录、产品交互及其他使用数据还用于分析。用量依据服务器 `recordModelUsage` 账户、功能、token、时长及经营统计记录；内容类型结合现有隐私清单和 AI 输入功能披露。
- 用户在本次发布确认弹窗前明确确认准确性与守法承诺；发布成功后页面显示发布者与发布时间。隐私政策和隐私选择 URL 保持已上线地址。
- 本次未上传新构建，未添加以供审核、未提交审核。版本仍为 1.5.9 准备提交。

## 2026-12-02 后续整改

账号永久注销已在客户端和线上服务端补齐；本次未改支付。新归档版本为 1.5.9 (43)，未重新提交审核。具体测试及剩余材料见 [审核整改记录](app-store/2026-12-02-remediation.md)。上文“未实现注销”是 2026-11-22 的历史状态。
