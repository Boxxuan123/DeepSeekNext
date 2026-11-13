# DeepSeek NEXT

面向 HarmonyOS 的原生 DeepSeek 客户端。

使用 ArkTS、ArkUI 与 Stage 模型原生构建，以原生页面和组件呈现聊天、会话管理与消息交互。支持 Markdown 与数学公式渲染、浅色与深色主题，并结合系统语音、附件选择和分享能力，提供简洁的鸿蒙原生聊天体验。

本项目为非官方客户端，与 DeepSeek、其开发者或任何官方产品没有隶属、赞助或授权关系。

这个公开仓库聚焦于可复用的原生界面、状态管理、Markdown 与数学公式渲染、附件选择器、语音输入界面和离线预览。它不提供官方网页协议适配器，也不包含网页接口分析、账号 Cookie/Token 桥接、PoW、官方私有接口调用或相关线上测试。仓库不提供任何托管代理或后端服务。

## 环境

- DevEco Studio
- HarmonyOS SDK 26.0.0
- Node.js 18 或更高版本（运行离线测试）

应用包名为 `com.boxxuan.deepseeknext`，当前版本为 `1.3.1`。

## 构建

1. 使用 DevEco Studio 打开仓库。
2. 复制 `build-profile.example.json5` 为本地 `build-profile.json5`。
3. 在本机配置自己的 HarmonyOS 签名证书、Profile 和密码。
4. 通过 DevEco Studio 执行 Debug 或 Release 构建。

签名文件、密码、本地 SDK 路径和构建产物不得提交到仓库。`build-profile.json5`、`signing/`、`local.properties` 和构建目录已加入忽略规则。

## 测试

基础测试不发送网络请求，也不包含任何官方网页协议或线上接口测试：

```sh
npm test
```

测试需要 DevEco Studio 随附的 ArkTS TypeScript 编译器；如果自动探测不到，请将 `ARKTS_TYPESCRIPT` 设置为 SDK 中 `ets-loader/node_modules/typescript` 的绝对路径。

可选的公式浏览器测试使用 Node.js 20 或更高版本。先安装固定版本的测试工具和 Chromium，再运行测试：

```sh
npm install --no-save --package-lock=false playwright@1.62.1
npx --no-install playwright install chromium
npm run test:browser
```

依赖和浏览器的安装需要联网；测试本身只打开仓库中的本地公式页面，并阻止 HTTP/HTTPS 请求。检查图生成在被忽略的 `entry/build/test-artifacts/` 中。也可以通过 `CHAT_RENDER_BROWSER_PATH` 指定已有 Chromium 浏览器可执行文件的绝对路径。

HarmonyOS 设备测试需要 DevEco Studio、对应 SDK 和已配置的设备或模拟器；`entry/src/test/` 与 `entry/src/ohosTest/` 目前保留的是工程模板测试，不代表功能验收。

## 数据与隐私

公开版本不包含官方网页账号登录或私有接口传输。草稿、附件临时文件和本地外观设置可能写入应用私有目录；应用备份恢复默认关闭。完整说明见 [PRIVACY.md](PRIVACY.md)。

如果你在自己的分支中接入其他模型服务，应单独说明服务地址、认证方式、输入和附件的数据流，并取得相应服务的授权。不要把账号 Token、Cookie、个人聊天记录或真实附件提交到 Issues、Pull Request 或测试 fixture。

## 非官方声明

“DeepSeek”及相关名称、标识和服务属于其各自权利人。本项目仅用于个人学习和技术研究，不代表官方客户端，也不暗示任何官方认可。使用者需要自行遵守适用的服务条款、法律法规和第三方服务规则。

## 许可证

本项目代码采用 MIT License。MathJax 资源使用 Apache License 2.0，详见其随附许可证文件和 `THIRD_PARTY_NOTICES.md`。
