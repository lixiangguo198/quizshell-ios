# 刷题助手 · iOS 套壳

把线上网页（`https://miyufeihua-quiz.surge.sh/`）套成 iOS App，用 GitHub Actions 的免费 macOS 机器云端编译，**不需要自己有 Mac**。

和安卓版是同一套 H5：题库、翻卡背题、学习记忆、顺序刷题、错题本全在这一个页面里，改动照旧热更新，不用重新打包。

---

## 一、先搞清楚「签名」这件事

CI 只能负责**编译**。iOS 和安卓不一样，编译出来的包必须有一个 Apple 认可的签名才能装到手机上。所以有两条路：

| 路线 | 谁签 | 有效期 | 花钱 | 需要什么 |
|---|---|---|---|---|
| **A. 自己签（默认）** | 你的 Apple ID，在你电脑上点一下 | 7 天，到期重签一次 | 0 元 | 一台 Windows/Mac + 数据线 |
| **B. CI 全自动签** | 付费开发者证书，跑在云端 | 1 年 | 688 元/年 | 开发者账号 + 证书丢进 Secrets |

路线 A 的 7 天限制是 Apple 给免费账号的硬规定，任何工具都绕不过。如果你只想「先装上看看」，走 A 就够；长期用、又嫌重签麻烦，再考虑 B。

> 顺便说一句：用 **Safari「添加到主屏幕」的网页版（PWA）** 体验已经和这个壳 App 差不多（全屏、独立图标、离线可用），而且永不过期、不用签名。这个仓库的意义是：有些场景需要真 App（比如要被系统当应用管理、要走 TestFlight 给朋友装）。

---

## 二、路线 A：30 分钟装上（免费）

### 1. 推到 GitHub

先在 GitHub 网页建一个**空仓库**（Public 最省事，Actions 对公开仓库完全免费；私有仓库也能跑，但会扣每月额度，macOS 消耗是 10 倍）。

```bash
cd ios-shell
git init
git add .
git commit -m "iOS 套壳：WKWebView + GitHub Actions"
git branch -M main
git remote add origin https://github.com/<你的用户名>/quizshell-ios.git
git push -u origin main
```

### 2. 让它编译

推上去后自动触发，或者去仓库的 **Actions → Build iOS → Run workflow**。

> runner 用的是 `macos-15-intel`。2026 年 11 月起 GitHub 的 macOS 14 镜像已下线，而 arm64 池（`macos-latest`）长期排队甚至 15 分钟拿不到机器就取消；Intel 池实测秒分配。

跑完（约 3~5 分钟）在本次运行的页面最下方 **Artifacts** 里下载 `QuizShell-unsigned-ipa`，解压得到 `QuizShell-unsigned.ipa`。

### 3. 自己的电脑上签名并安装

Windows 或 Mac 都行，用 **Sideloadly**（免费）：

1. 装 [Sideloadly](https://sideloadly.io/)，Windows 上还需要装一次 iTunes（提供驱动）
2. 手机连电脑，弹「信任此电脑」点信任
3. 把 `QuizShell-unsigned.ipa` 拖进 Sideloadly
4. Apple ID 那一栏填你自己的 Apple ID（免费账号就行）
5. 点 **Start**，输入密码，手机上会弹二次验证码，填进去
6. 装完去 **设置 → 通用 → VPN 与设备管理 → 开发者 App**，点你的 Apple ID 信任

**7 天后过期**，App 打不开时把手机再连一次电脑、Sideloadly 再点一次 Start 就续上了（不用重新下载包）。

> 也可以换 **SideStore / AltStore**：配置一次之后可以手机自己无线续签，但首次配置比 Sideloadly 麻烦。
> 如果你的 iPhone 是 **iOS 14.0–16.6.1 或 17.0**，还能用 **TrollStore** 直接把未签名 IPA 永久装上，不用续签 —— 版本对得上就优先用这个。

---

## 三、路线 B：CI 全自动签名（需要 688 元/年的开发者账号）

在仓库 **Settings → Secrets and variables → Actions** 里加四个 Secret：

| Secret 名 | 内容 |
|---|---|
| `P12_BASE64` | 导出开发者证书 `.p12` 后 `base64 -i cert.p12 \| pbcopy`（Mac）或 `certutil -encode` 之类，粘这一整串 |
| `P12_PASSWORD` | 导出 `.p12` 时设的密码 |
| `MOBILEPROVISION_BASE64` | 描述文件 `.mobileprovision` 的 base64 |
| `APPLE_TEAM_ID` | 开发者账号的 Team ID（10 位，Apple Developer 后台 → Membership 里看） |

配好之后再跑 workflow，会额外产出 `QuizShell-signed-ipa`，这个包可以直接装到**描述文件里登记过 UDID 的设备**上，有效期 1 年。想给朋友装，把他们的 UDID 加进描述文件重新导一次即可。

再往下一步就是 **TestFlight**：把导出的方式从 `development` 改成 `app-store`，加一个上传 App Store Connect 的步骤（需要 App Store Connect API Key 也塞进 Secrets）。这块要的话再说，我补上 workflow。

---

## 四、壳里做了什么

- `WKWebView` 全屏加载线上页面，`viewport-fit=cover` + 安全区已经适配（刘海、底部横条）
- **左缘右滑** = 页面返回：交给 H5 的 `window.__onBack()` 判断，它说没得退才走 WebView 历史
- **下拉刷新**（H5 有版本更新时手动拉一下即可，热更新本来就自动）
- **断网兜底页**：连不上时给一个「重新加载」按钮，不是白屏
- **备份导出**：拦截页面里 `<a download>` 的下载链接，读成文本交给原生存到临时目录并弹系统分享面板（可以存到「文件」App 或发微信）
- 站外链接自动跳系统浏览器，避免在壳里出不来
- 图标：从安卓版 APK 里的原图重绘，13 个尺寸齐全（iPhone / iPad / App Store）

---

## 五、想改东西

| 改什么 | 改哪里 |
|---|---|
| 线上地址 | `QuizShell/WebViewController.swift` 里的 `homeURL` |
| App 名字 | `project.yml` → `CFBundleDisplayName`（当前「刷题助手」） |
| Bundle ID | `project.yml` → `PRODUCT_BUNDLE_IDENTIFIER`（当前 `com.jinrong.tiku.ios`） |
| 版本号 | `project.yml` → `MARKETING_VERSION` / `CURRENT_PROJECT_VERSION` |
| 图标 | 替换 `QuizShell/Assets.xcassets/AppIcon.appiconset/` 里的 PNG（保持文件名和尺寸） |
| 最低系统版本 | `project.yml` → `deploymentTarget.iOS`（当前 14.0） |

改完 `project.yml` 不用手动跑 xcodegen，CI 里会自动生成 `.xcodeproj`。

---

## 六、已知限制

- **数据不互通**：壳 App 的 localStorage 和 Safari 网页版、和安卓版都是各自独立的。换设备/换入口先用「备份导出」导一份 JSON，再在新入口导入。
- **推送**：iOS 壳里没有接 APNs，学习提醒这类通知不会有。网页版 PWA 在 iOS 16.4+ 反而支持 Web Push。
- **上架 App Store 有风险**：题库内容版权、AI 生成答案解析的标注，审核可能会问。个人自用/TestFlight 没这个问题。
- **不能后台常驻**：WebView 进后台会被系统挂起，切回来会重新加载页面（数据不丢，只是要等一下）。
