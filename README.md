<p align="center">
  <img src="AppScope/resources/base/media/background.png" width="132" alt="DeepSeek NEXT 应用图标">
</p>

<h1 align="center">DeepSeek NEXT</h1>

<p align="center">
  面向 HarmonyOS 的原生 DeepSeek 客户端。<br>
  基于 ArkTS、ArkUI 与 Stage 模型原生构建，提供简洁的鸿蒙原生聊天体验。
</p>

<p align="center">
  <img src="https://img.shields.io/badge/HarmonyOS-API%2026-1677FF?style=flat-square" alt="HarmonyOS API 26">
  <img src="https://img.shields.io/badge/ArkTS-ArkUI-0B0B0D?style=flat-square" alt="ArkTS 与 ArkUI">
  <img src="https://img.shields.io/badge/Version-1.3.1-4D6BFE?style=flat-square" alt="版本 1.3.1">
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-2EA44F?style=flat-square" alt="MIT 许可证"></a>
</p>

<p align="center">
  <a href="#功能概览">功能概览</a> ·
  <a href="#构建">构建</a> ·
  <a href="#测试">测试</a> ·
  <a href="#非官方声明">非官方声明</a> ·
  <a href="#许可证">许可证</a>
</p>

---

## 功能概览

| 功能 | 说明 |
| --- | --- |
| 原生界面 | ArkUI 页面、系统导航与符号图标，适配沉浸式窗口和安全区。 |
| 消息渲染 | 支持 Markdown、代码块、表格、引用与数学公式展示。 |
| 输入交互 | 文字编辑、系统语音输入、附件选择与本地预览。 |
| 消息操作 | 复制、全文选择、编辑回填和系统分享。 |
| 会话与草稿 | 侧栏、搜索与本地草稿恢复，保留编辑状态。 |
| 外观设置 | 浅色与深色主题，支持跟随系统外观。 |

## 环境

- DevEco Studio
- HarmonyOS SDK 26.0.0
- Node.js 18 或更高版本（运行测试）

应用包名为 `com.boxxuan.deepseeknext`，当前版本为 `1.3.1`。

## 构建

1. 使用 DevEco Studio 打开项目。
2. 首次配置时，复制 `build-profile.example.json5` 为 `build-profile.json5`。
3. 在 DevEco Studio 中配置本机签名证书和 Profile，包名须对应 `com.boxxuan.deepseeknext`。
4. 选择 HarmonyOS 设备或模拟器，执行 Debug 或 Release 构建。

`build-profile.json5` 为本地签名配置，不随仓库提交。已有本地配置时直接使用，不要用示例文件覆盖；证书、密码和本地 SDK 路径也应留在本机。

## 测试

运行渲染与交互逻辑测试：

```sh
npm test
```

测试使用 DevEco Studio 随附的 ArkTS TypeScript 编译器。如果自动探测不到，请将 `ARKTS_TYPESCRIPT` 设置为 SDK 中 `ets-loader/node_modules/typescript` 的绝对路径。

公式浏览器测试使用 Node.js 20 或更高版本：

```sh
npm install --no-save --package-lock=false playwright@1.62.1
npx --no-install playwright install chromium
npm run test:browser
```

检查图生成在 `entry/build/test-artifacts/` 中。也可以通过 `CHAT_RENDER_BROWSER_PATH` 指定已有 Chromium 浏览器可执行文件的绝对路径。

## 数据与隐私

草稿、附件临时文件和外观设置保存在应用私有目录中，应用备份恢复默认关闭。数据处理与本地存储说明见 [PRIVACY.md](PRIVACY.md)。请勿在公开讨论或测试数据中提交个人数据和敏感凭据。

## 非官方声明

DeepSeek NEXT 是非官方客户端，与 DeepSeek、其开发者或任何官方产品没有隶属、赞助或授权关系。

“DeepSeek”及相关名称、标识和服务属于其各自权利人。本项目仅用于个人学习和技术研究，不代表官方客户端，也不暗示任何官方认可。

## 许可证

本项目代码采用 [MIT License](LICENSE)。MathJax 资源使用 Apache License 2.0，详见其随附许可证文件和 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。
