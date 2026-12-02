# iOS v1.6.14 同步：Mac 开发、验证与打包 TODO

交接日期：2026-12-02。接手目标：在同事已有 iOS 架构上完成 Android v1.6.13 遗留与 v1.6.14 累计行为同步，修复本分支问题，完成 Xcode 编译、iPhone 实测及签名包安装验收。

## 先读与代码状态

- 同步分支：`sync/android-v1.6.14`，初始实现提交：`a371115`。
- 基于同事 main 提交 `6726eb9`，未改写 main 历史。接手时检查最新 main，保留同事的新提交和本地未提交内容，不执行强制覆盖。
- **这是待编译、待真机验证的实现分支，不是已验收版本。** Windows 上只做了差异检查、修改文件的 Swift 语法解析、知识库正文比对及 USB 设备状态检查；没有执行 Swift 类型检查、XCTest、Xcode 构建、签名或新版安装。
- 完整功能矩阵：[逐项同步验收记录](docs/iOS同步验收-v1.6.14.md)；机器可读检查：[Windows 检查记录](docs/ios-v1.6.14-windows-checks.json)。
- 累计需求以 Android [RELEASE-v1.6.14-iOS.md](https://github.com/1213109176kgy-png/LianAi-Keyboard/blob/main/docs/RELEASE-v1.6.14-iOS.md) 为准，包含 v1.6.13，不能只验本轮新增项。遇到文档歧义再对照 Android 对应实现。
- 主 App 使用 SwiftUI，键盘扩展使用 UIKit/Rime；继续沿用原输入、权限、文档身份与请求取消架构，不将网页预览当真实键盘验收。

## 1. 获取分支与准备环境

- [ ] 先 `git status`；已有改动先另存提交或在独立 worktree 接手，避免丢失本地修改。
- [ ] 获取分支；已有 checkout 不必重新 clone。

```bash
git clone https://github.com/1213109176kgy-png/LianAi-Keyboard-Public-IOS.git
cd LianAi-Keyboard-Public-IOS
git fetch origin
git switch --track origin/sync/android-v1.6.14
git log -3 --oneline
git status --short
bash scripts/ensure_rime_vendor.sh fetch
xcodebuild -version
xcrun swift --version
xcrun simctl list devices available
```

已有本地同名分支时使用 `git switch sync/android-v1.6.14`，确认分支差异后再更新。main 若有新提交，应正常合并并处理冲突，禁止 force push 覆盖同事工作。

- [ ] 按 [README](README.md) 核对 Mac、Xcode、最低 iOS 版本和 arm64 模拟器限制；Windows 上读取到的手机系统是 iOS 27.2.1，接手时重新确认 Xcode 是否支持目标设备。
- [ ] 工程已经提交，只有增删源文件或确有需要时运行 `python3 scripts/generate_project.py`；检查生成差异，避免把无关工程变动混入。

## 2. 先编译、补测试，再修正实现

本分支主要修改 `Keyboard/KeyboardViewController.swift`、`SharedUI/AIResultPanel.swift`、`SharedUI/InputLexicon.swift`、核心 API/Models、`App/MainScreens.swift` 与 `RoutingTests.swift`。

- [ ] 执行核心测试，保存完整结果；新增两条 RoutingTests 必须真正执行通过，不能用语法解析代替。

```bash
swift test --package-path Packages/LianAiCore
xcodebuild -project LianAiKeyboard.xcodeproj -scheme LianAiKeyboard \
  -configuration Debug -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath .build-artifacts/DerivedData CODE_SIGNING_ALLOWED=NO build
```

- [ ] 在独立 iPhone 模拟器启动后执行 UI/集成测试。将下方 UUID 替换为实际已启动设备；脚本会向模拟器相册导入测试素材。

```bash
bash scripts/test_ios.sh BOOTED_IPHONE_SIMULATOR_UUID
```

- [ ] 修复所有编译和测试错误，重点检查 Swift 6 严格并发与默认 MainActor 下的 Vision OCR、Task.detached、UIKit UIAction 闭包隔离。
- [ ] 为新增行为补适当的 UI/输入回归测试，更新因数字行、符号入口、对象选择器变化而失效的旧测试定位；不删除有效断言来“跑绿”。
- [ ] 审查 26 键拼音多音字读音筛选是否准确。`InputLexicon.reading` 新增字母/数字匹配，需同时回归九宫格，避免既有 T9 候选退化。
- [ ] 审查推荐卡片展开：箭头只展开/收起，滚动不触发填入，正文点击才填入；检查 VoiceOver 是否能真正激活正文，必要时补 accessibility action。
- [ ] 检查布局高度与缓存刷新：英文新增数字行、两种 Tab 的选择条、结果页追加控件在竖屏/横屏/深浅色下都不应溢出或重叠；对象/风格确认后回显不能被前缀缓存吞掉。
- [ ] 截图流程新加入本地 OCR，再调用视觉分析和最终文字生成；验证识别准确、角色归属、取消和错误路径。最终请求使用所选风格/参考资料，不把初步回复误当对方原话；若重复模型请求影响时延或费用，应在满足累计需求的前提下优化并记录。

## 3. iPhone 逐项功能验收

使用独立测试账号、合成聊天文字和测试截图。每项记录设备/系统、提交号、操作、期望、实际、截图或测试结果路径；失败项修复后重测。不要上传真实聊天、token、API Key、密码或签名私钥。

以下清单必须在中文设为 **26 键、九宫格** 两种配置下，分别走 **键盘／帮你回／超会说**；不适用项明确填写原因。

- [ ] 普通输入：按 1–0、拼音 `ni`、读音筛选、全部、选字、空格、删除、换行；核对两个输入 Tab 共用 26 键规格。
- [ ] 中→英→中：分别恢复用户设置的 26 键或九宫格；空格品牌及拼/EN、切换标签正确。
- [ ] 九宫格八个字母键的两两组合、同键重复、逆序抬手；有效点击按触摸开始顺序上屏。省略号状态点重输，仅清当前组合，已上屏文字不丢。
- [ ] 符号：拼音、英文、九宫格数字入口各进入符号页，翻页/填入/返回；Tab 高亮与原语言/数字页保留，超会说草稿保持可见。
- [ ] 草稿：英文直接写入、双击 Shift 大写锁定、换行、空格、符号、光标编辑；宿主先留测试文字，删空草稿后继续删除，宿主不得被删。
- [ ] 普通联想：选词后关闭联想、再切 Tab；普通/搜索/发送/密码框分别核对宿主行为，不把系统安全键盘替换误报为扩展失败。
- [ ] 帮你回：首次生成前改风格及知识库；粘贴与截图都真正生成，选择不使用知识库时风格仍生效；截图首次权限、取消、空 OCR、模型失败均可恢复。
- [ ] 超会说：默认心动对象/幽默；对象与风格网格单选，确认生效、取消不变。请求同时包含草稿、对象、风格及相关参考片段。
- [ ] 结果：长回复默认单行，箭头展开/滚动/收起，正文填入；换风格可重生成，取消选择页不发请求且保留原结果。切宿主/账号/知识库时不得使用过期结果。
- [ ] 知识库：精简正文已与 Android 比对一致；手机完整阅读第 11 节 16 条话术。升级前主动停用系统知识库、新建用户资料、选择不使用知识库，升级后均应保留。
- [ ] 账号：订阅入口先于账号设置；修改密码校验与成功路径；退出需确认；官方 AI 覆盖未登录、残留 token、缺失用户资料、正常登录；自配模型继续按原规则访问。
- [ ] 无完全访问/离线：基础输入仍可用，AI 权限与错误提示符合 iOS 原体验；普通按键不触发 AI 网络请求。

## 4. 签名、打包和安装验证

- [ ] 按 [公司签名配置](docs/公司团队签名配置.md) 和 [IPA 签名校验](docs/IPA签名校验.md) 核对当前证书与描述文件。旧文档的设备注册/有效期结论需要重新确认。
- [ ] 主 App `com.lianai.keyboard.ios` 与扩展 `com.lianai.keyboard.ios.Keyboard` 使用同一团队，App Group `group.com.bahuang.lianai.keyboard`、共享 Keychain 与描述文件匹配。新设备需注册到所用开发/Ad Hoc profile。
- [ ] 版本号和 build 按 iOS 发布约定确定，并同步生成器与工程中实际使用的设置。Android versionCode 54 不照搬为 iOS 构建号。
- [ ] 在本地忽略的 `config/Signing.xcconfig` 配置签名；先完成签名真机构建，再按目标分发方式 archive/export。Development、Ad Hoc、App Store 的导出选项不同，不能直接复用一份不匹配的配置。

```bash
xcodebuild -project LianAiKeyboard.xcodeproj -scheme LianAiKeyboard \
  -configuration Release -destination 'generic/platform=iOS' \
  -archivePath .build-artifacts/LianAiKeyboard.xcarchive archive

# 在本机准备与分发方式一致的 ExportOptions.plist（不提交私密签名信息）
xcodebuild -exportArchive \
  -archivePath .build-artifacts/LianAiKeyboard.xcarchive \
  -exportPath .build-artifacts/export \
  -exportOptionsPlist /absolute/path/to/ExportOptions.plist

python3 scripts/verify_ios_package.py /absolute/path/to/exported.ipa
shasum -a 256 /absolute/path/to/exported.ipa
```

- [ ] 实际安装导出的包，不能只验 Xcode 直接运行的 Debug 产物。确认主 App 能打开，系统能添加恋爱键盘、设置能同步到扩展、完全访问及 AI 工作正常。不得通过删除键盘扩展规避签名错误。
- [ ] 验证保留旧数据的覆盖升级，并在独立测试设备/可恢复测试数据上补新装路径；不要为测试直接卸载用户正在使用的 App。
- [ ] 导出包中不得夹带私人 API Key、测试账号、私钥或本地日志。交付版本/build、提交号、分发方式、适用设备、SHA-256 与签名校验结果；二进制通过约定的制品渠道交付，不直接提交到源码 Git。

## 5. 回写与完成标准

- [ ] 将实际执行结果补到 `docs/iOS同步验收-v1.6.14.md`，区分通过、失败、未测与平台差异，不将 Windows 静态检查记为 iPhone 通过。
- [ ] 回写 Mac/Xcode、模拟器与真机版本、最终代码提交、测试命令及结果、安装包签名与安装结果、剩余问题。
- [ ] 正常提交并推送同步分支，供评审；全部累计功能通过或有明确认可的平台差异后，再评审合并 main。

完成条件：主 App/键盘扩展编译与适用测试通过；两种布局下三个 Tab 的累计清单有逐项证据；签名导出包校验并安装成功；已知差异和未完成项明确列出。仅“编译成功”或“API 返回成功”不算输入法验收完成。
