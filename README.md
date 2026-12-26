# GBFTool for iOS

SwiftUI + WKWebView 构建的非官方[碧蓝幻想日版](https://game.granbluefantasy.jp/)浏览器。为常去的游戏页面设置单字书签，在设备上复用符合条件的图片和音频，减少重复下载。

**[下载当前源码](https://github.com/MagicGunner/GBFTool/archive/refs/heads/main.zip)** · [历史发布](https://github.com/MagicGunner/GBFTool/releases) · [更新记录](CHANGELOG.md) · [许可证](LICENSE) · [参考项目与致谢](NOTICE.md)

<p align="center">
  <img src="docs/home.png" width="29%" alt="起始页与单字快捷书签">
  <img src="docs/bookmarks.png" width="29%" alt="书签管理与固定按钮">
  <img src="docs/cache.png" width="29%" alt="资源缓存统计">
</p>

> 本项目与 Cygames 及各登录平台无隶属或合作关系。第三方浏览器可能遇到兼容性、登录或账号限制，无法保证账号零风险。使用前请自行确认游戏与平台规则。项目不提供自动战斗、自动点击、游戏脚本注入或数据修改功能。

## 快速开始

| 项目 | 要求 |
| --- | --- |
| 运行系统 | iOS / iPadOS 17.0 或更高版本 |
| 缓存功能 | 17.0–18.3 使用 WebKit 原生缓存。18.4 起可额外启用独立素材缓存 |
| 开发环境 | Mac、Xcode 16.3 或更新版本，建议使用 Xcode 26 系列。按实际设备系统版本选择兼容的 Xcode 和 SDK |
| 依赖 | 使用系统框架，无需 CocoaPods、第三方 Swift 包、本地代理或根证书 |
| 发布形式 | 源码和 Xcode 工程。真机安装需要自己的签名，不提供通用签名 IPA |

### 1. 获取源码

下载并解压上方的当前源码 ZIP，或在终端执行以下命令。

```sh
git clone https://github.com/MagicGunner/GBFTool.git
cd GBFTool
open GBFTool.xcodeproj
```

### 2. 运行或安装

**模拟器**　选择 `GBFTool` Scheme 和已安装的 iPhone 模拟器，按 **⌘R**。起始页在本地显示，点「进入游戏」或书签后才会加载游戏网站。

**真机**

1. 在 Xcode 的 Settings → Accounts 中添加自己的 Apple 账号。
2. 选中工程的 **GBFTool** 应用 Target，打开 **Signing & Capabilities**。启用自动签名，选择自己的 Team。
3. 将 Bundle Identifier 改成自己可用的唯一标识，例如 `com.yourname.GBFTool`。更新已有安装时请保持原来的 Team 和 Bundle Identifier。更换标识会创建独立的应用数据目录。
4. 连接并解锁设备，按系统提示信任 Mac、启用开发者模式。选择这台设备作为运行目标，按 **⌘R**。
5. 如系统提示签名或信任问题，请核对所用开发者身份和描述文件。项目无需安装网络代理或自签根证书。

### 3. 第一次使用

1. 点「进入游戏」，需要核对当前域名时打开「…」，在菜单顶部查看。账号验证由游戏站和登录平台网页完成。
2. 需要查看缓存时，点游戏页 **「…」→「资源缓存」**，查看「当前网页」状态。下拉可刷新统计。
3. 需要返回起始页时，点 **「…」→「返回起始页」→「关闭网页」**。关闭网页不会主动退出游戏账号。

## 菜单栏与书签

游戏菜单栏默认靠右。点 **「…」→「菜单栏位置」**，选择顶部、底部、左侧或右侧。也可以在起始页右下角打开书签管理，预先选择位置。设置保存在本机，重新打开后仍生效。起始页的快捷栏保持在底部。

| 操作 | 方法 |
| --- | --- |
| 移动整条菜单栏 | 未铺满时，长按「…」再沿当前边缘拖动，松手定位。四条边各自记住相对位置。铺满时菜单栏不移动，书签可滚动 |
| 调整宽度或高度 | 轻点「…」或打开书签管理，拖动「菜单栏宽度」或「菜单栏高度」滑块，点回转箭头恢复 48 点。竖排宽度和横排高度分开保存，范围 44–80 点 |
| 直接调整书签顺序 | 在游戏菜单栏长按一个字，显示全名后拖到目标位置并松手。排序会同步到起始页及管理列表，未固定书签在列表中的位置保持不变 |
| 打开常用页 | 「主」为个人主页，「救」为多人救援，「奖」为未领取奖励。实际页面取决于登录状态和网站 |
| 添加书签 | 在游戏里先打开目标页，点 **「…」→「管理书签」→「收藏当前页」**，输入 1–48 个字后保存。新书签默认固定到菜单栏 |
| 找不到收藏按钮 | 起始页没有当前游戏地址。已收藏时显示「已收藏，编辑名称」。排序期间请先点「结束排序」。登录弹窗、登录或支付地址、含敏感凭据的链接和外站无法收藏 |
| 识别与切换 | 自定义书签显示名称的首个字符。长按查看完整名称，左右侧栏上下滑动，顶部和底部横向滑动。页面地址匹配书签时高亮 |
| 整理菜单栏 | 点管理列表中的图钉显示或隐藏，点铅笔改名，点「排序」后拖动，左滑删除。旧版已保存的默认「编队」可重新固定 |
| 下拉刷新 | 在游戏主站网页顶部向下拉，出现刷新指示后松手。加载期间不会重复刷新。登录弹窗和第三方站点不启用该手势，仍可使用菜单操作 |
| 浏览网页 | 「…」还提供后退、前进、刷新或停止、资源缓存和返回起始页。弹窗打开时隐藏快捷书签，可在菜单中关闭弹窗 |

书签仅保存到本机。游戏站内的普通路径、新栏目、锚点和常规查询参数都会保留，例如 `#raid/12345` 和 `#event/list?tab=2`。页面是否仍能打开取决于活动期限、登录状态和游戏服务器。应用按域名和网址特征过滤敏感地址，无法识别所有网页内容或同址弹窗。请勿收藏含私人凭据的地址。具体规则见 [BookmarkStore.swift](GBFTool/Bookmarks/BookmarkStore.swift)。目前没有手动输入任意 URL 的入口。

## 本地缓存如何工作

iOS 18.4 及以上默认开启「本地素材加速」。开关在下一次进入游戏时生效。规则加载失败或关闭开关时，页面使用 WebKit 原生缓存。浏览器不要求配置 VPN，也不改变游戏服务器的响应时间。

1. [声明式规则](GBFTool/Acceleration/CDNRules.bundle/assets.json)只匹配指定 CDN 的图片和媒体 GET 请求。资源主机为 `prd-game-a-granbluefantasy.akamaized.net` 和 `a1` 至 `a5` 对应的五个主机。目录限于 `/assets/`、`/assets_en/`、`/assets_jp/`。
2. WebKit 将匹配的请求转到应用内部的 `gbfcdn` 方案。[AssetHandler](GBFTool/Acceleration/AssetHandler.swift) 和 [AssetRoute](GBFTool/Acceleration/AssetRoute.swift) 校验当前游戏主站、HTTPS 目标、路径和扩展名。支持 PNG、JPG、JPEG、GIF、WebP、MP3、M4A、OGG 和 WAV。
3. [AssetCache](GBFTool/Cache/AssetCache.swift) 按完整 URL（含查询串）查找缓存，并合并相同 URL 的并发请求。独立下载使用临时 URLSession，不转发浏览器 Cookie、登录凭据，不跟随 CDN 重定向，保留系统 TLS 校验。
4. 写入前检查 HTTP 状态、内容类型、长度和文件头。内存容量设为 32 MiB，磁盘容量设为 512 MiB。大于 16 MiB 的单个响应不写入独立缓存。单段 Range 请求可以从完整文件切片返回，首次播放可能需要先下载整个文件。
5. 新鲜度使用 `max-age` 或 `Expires`，过期后可用 ETag 或 Last-Modified 做条件请求。仅对标记为 public、带至少 8 位纯数字版本目录且缺少有效期的资源使用 24 小时启发式期限。含 no-store、private、no-cache 或 Set-Cookie 等限制的响应不写入独立缓存。

### 怎么确认缓存生效

| 指标 | 读法 |
| --- | --- |
| 缓存命中 | 独立缓存直接返回仍在有效期内的文件 |
| 回源请求 | 发起网络请求的次数，含条件验证和失败请求 |
| 合并请求 | 请求复用了相同 URL 正在执行的下载 |
| WebKit 缓存站点 | WebKit 报告的站点名称，不代表缓存文件数量或大小 |

计数从启动或清理后开始，不包含 WebKit 自身的缓存命中。早期匿名验证在 iPhone 17 Pro 模拟器、iOS 26.5 上访问公开首页，[首次打开](docs/cold.png)为 0 次命中、8 次回源，[重启后再打开](docs/cache.png)为 4 次命中、4 次回源。网页素材会轮换，这组样本无法推算整页提速比例或战斗延迟。

## 隐私与故障排查

- **登录和支付**　网页使用 WebKit 的持久化网站数据。应用不提供代登录、抓取密码或导出 Cookie 功能。业务 API、脚本、登录和支付请求由 WebKit 处理，不进入独立素材缓存。网页本身仍可能加载第三方资源。
- **Mobage 跳转受阻**　检查「…」菜单顶部显示的域名。[导航规则](GBFTool/Browser/NavigationPolicy.swift)只允许指定 HTTPS 站点和登录域名在应用内打开。外部链接需用户主动点击并确认，未知自动跳转可能被阻止。无法完成登录时可使用官方支持的浏览器。不要在 Issue 中粘贴完整登录链接。
- **图片缺失、声音异常**　打开「资源缓存」，关闭「本地素材加速」，返回起始页再进入。必要时清除缓存后重试。CDN 域名、文件格式或站点规则变化都可能影响效果。
- **清理和退出**　「清除网页缓存」清除独立素材缓存及 WebKit 内存、磁盘 HTTP 缓存，保留书签、Cookie 和网站存储。退出账号请使用游戏网站的退出功能。
- **与 UU 等网络加速器配合**　GBFTool 没有接入第三方加速器，不能确认其他 App 的加速规则是否覆盖本应用。独立缓存的命中次数只反映本机资源复用。

## 开发与验证

| 路径 | 内容 |
| --- | --- |
| [GBFTool/UI](GBFTool/UI) 与 [GBFTool/Browser](GBFTool/Browser) | 起始页、游戏容器、菜单、导航和弹窗 |
| [GBFTool/Bookmarks](GBFTool/Bookmarks) | 书签校验、本地持久化和快捷栏 |
| [GBFTool/Acceleration](GBFTool/Acceleration) 与 [GBFTool/Cache](GBFTool/Cache) | 资源规则、响应校验、缓存和清理 |
| [GBFToolTests](GBFToolTests) 与 [GBFToolUITests](GBFToolUITests) | 缓存、导航、书签与本地界面测试 |

在 Xcode 选择模拟器后按 **⌘U**。命令行可先运行 `xcrun simctl list devices available`，把下方设备名改成已安装的模拟器名称。

```sh
xcodebuild -project GBFTool.xcodeproj -scheme GBFTool \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -parallel-testing-enabled NO test
```

v0.2.7 在 Xcode 26.6、iOS 26.5 模拟器上通过 31 项单元测试和 1 项本地界面测试。默认测试无需登录游戏，未覆盖所有真实账号、支付或网络环境。iOS 26 的系统玻璃效果需要相应编译器和运行环境，较早版本使用系统材质。

欢迎通过 [Issues](https://github.com/MagicGunner/GBFTool/issues) 提交复现步骤、机型、系统版本、应用版本及缓存开关状态。请先去除账号、设备标识、请求参数、Cookie、验证码和签名信息。修改缓存规则时，请同步核对声明式规则、Swift 校验和对应测试。

## 开源协议与致谢

本项目采用 [GNU AGPL v3.0 only](LICENSE)（`AGPL-3.0-only`）。感谢 Sagisawa 与贡献者的 [GBF-Accelerator](https://github.com/Sagisawa/GBF-Accelerator) 和 [GBF-Accelerator-Browser](https://github.com/Sagisawa/GBF-Accelerator-Browser)。本项目参考其缓存和浏览器设计，在 iOS 上用 Swift 实现。详见 [来源、授权范围与再分发说明](NOTICE.md)。

游戏内容、商标及运行时下载的资源归各自权利人所有。仓库不附带游戏资源包、用户登录数据或个人签名。
