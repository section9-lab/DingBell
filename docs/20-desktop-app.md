# 桌面版（Electron）

DingBell 桌面版把同一个独立 Node 构建装进 Electron 外壳，数据保存在本机，不需要部署、邮箱服务或公网地址。

## 结构

外壳不做业务：它只负责生成安装密钥、创建第一个本机账号、启动本地 Node 服务，然后把窗口指向 `127.0.0.1`。

- 主进程：`desktop/main.mjs`（窗口、单实例、启动/回收服务、首次设置 IPC）
- 首次设置页：`desktop/setup.html` + `desktop/setup.css` + `desktop/setup.js`（本地文件，不加载远程内容；仅当默认账号创建失败时作为回退）
- 预加载脚本：`desktop/preload.cjs`（只暴露 `provision`）
- 账号与密钥初始化：`src/platform/node/desktop.ts`（打包为 `dist/node/server/desktop.mjs`）
- 打包配置：`electron-builder.yml`

窗口是普通浏览器页面，`nodeIntegration` 关闭、`contextIsolation` 打开、渲染进程沙箱开启。服务进程用 Electron 自带 Node 24 以 `ELECTRON_RUN_AS_NODE=1` 单独运行，AI 任务不会卡住界面。

## 本地 SQLite

桌面端业务库使用 Node 24 内置的 `node:sqlite`，不依赖 `better-sqlite3` 等原生模块。Drizzle 的业务 schema 与手写 SQL 通过 `src/platform/node/database.ts` 的适配器直接运行在 SQLite 上；Cloudflare D1 只是同一接口的另一种宿主。

- 数据库文件：`data/business.sqlite`
- 日志模式：WAL
- 同步策略：`synchronous=FULL`
- 外键：启动时开启，迁移后执行 `PRAGMA foreign_key_check`
- 迁移记录：`dingbell_migrations`，已应用 SQL 的哈希变化会拒绝启动
- 单写进程：`data/writer.sqlite` 生命周期锁

macOS 默认路径：`~/Library/Application Support/DingBell/data/business.sqlite`。Windows 默认路径是 `%APPDATA%\DingBell\data\business.sqlite`；Linux 使用 Electron 的 `app.getPath('userData')`，不需要单独配置数据库连接。

## Windows 支持

Windows 与 macOS 共用同一套 `dist/node` 运行时，只换 Electron 外壳：进程内 `node:sqlite`、`DINGBELL_LOCAL_MODE=1` 主动轮询和无 Push 的同步路径完全一致。

- 安装包：NSIS，只发布一个 `DingBell-<版本>-x64-win.exe`，面向 Windows 10 及以上的 64 位 x86 系统
- Windows on ARM 直接用这个 x64 包，由系统自带的 x64 仿真运行，更新器也就只有一条路径
- 安装位置：默认当前用户目录（`%LOCALAPPDATA%\Programs\DingBell`），不需要管理员权限
- 数据位置：`%APPDATA%\DingBell\`，与 macOS 的目录结构相同（`data/`、`desktop-secrets.json`、`account.txt`、`server.log`）
- 窗口：Windows 保留系统原生标题栏与最小化/最大化/关闭按钮；macOS 仍使用隐藏标题栏
- 菜单：Windows 顶部菜单包含「帮助 → 检查更新…」与「GitHub 发布页」

**不支持 32 位 Windows（x86 / ia32）**：Electron 从 44.0.0 起不再发布 `win32-ia32` 构建，本项目锁定 Electron 45.5.0。实测 `electron-v45.5.0` 的 release 资产只有 `win32-x64` 与 `win32-arm64`（v43.0.0 仍有 ia32，v44.0.0 起消失）。要回到 32 位只能把 Electron 降级到 43 或更早，这会引入未修复的 Chromium 漏洞，所以明确只做 64 位。

**最低系统版本是 Windows 10**：Electron 23 起已不再支持 Windows 7/8，Electron 45 在其上无法启动。

Windows 安装包未做 Authenticode 签名，SmartScreen 会提示「未知发布者」，需要点击「更多信息 → 仍要运行」。正式分发应配置 `WIN_CSC_LINK`/`WIN_CSC_KEY_PASSWORD`。

## 构建与运行

```sh
pnpm install --frozen-lockfile
pnpm install                      # 首次需要下载 Electron 二进制
pnpm run build:node                # 生成 dist/node/{server,client}
pnpm run desktop:dev               # 构建后直接启动桌面版（开发）
pnpm run desktop:build:mac         # 生成 .dmg 与 .zip 到 desktop-release/
pnpm run desktop:build:win         # NSIS 安装包
pnpm run desktop:build:linux       # AppImage
```

`electron-builder` 不再收集 `node_modules`：`desktop/before-build.cjs` 明确返回 `false`，因为 `dist/node` 已是自包含产物。运行产物只要 `runtime/{server,client}` 与 `migrations`，两者作为 `extraResources` 打进安装包。

未签名构建只能本机运行；对外分发需要 Apple Developer ID 证书与公证（`CSC_LINK`/`CSC_KEY_PASSWORD`，或 `notarize` 配置），Windows 同理需要代码签名。当前发布流水线使用 ad-hoc 临时签名，所有人都能校验包完整性，但其他 Mac 首次打开仍会触发 Gatekeeper，需要右键打开或执行 `xattr -cr`。

## GitHub Release 发布

`.github/workflows/release.yml` 在推送 `v*` 标签时运行，分三个作业：

1. `macos`（`macos-15-intel`，Apple Silicon 池排队很久）：校验标签、类型检查、完整测试、release 检查、构建 universal app bundle、ad-hoc 签名，产出 `DingBell-<版本>-universal.dmg` 与 `DingBell-<版本>-universal-mac.zip`。
2. `windows`（`windows-latest`）：只构建 `--x64` 的 NSIS 安装包，文件名由 `artifactName` 固定为 `DingBell-<版本>-x64-win.exe`。
3. `publish`：汇总两个作业的产物，生成 `SHA256SUMS.txt`，删除上一次尝试残留的同名资产，再上传并生成 Release Notes。

Windows 架构必须来自命令行（`--x64`）；在 `electron-builder.yml` 里配置多个 arch 会额外产出一个 250 MB 的合并安装包，更新器不会选它。

发布命令：

```sh
git tag v0.1.0
git push origin v0.1.0
```

不要在 GitHub 上先手动创建同名 Release；工作流会用 `--verify-tag` 创建它。重复推送同一标签会重新构建并覆盖资产（publish 步骤会清理残留）。

## 应用内更新

桌面主进程新增原生“帮助”菜单，不向普通网页暴露额外 IPC：

- 启动 10 秒后静默检查 GitHub Release，之后每 6 小时检查一次。
- 菜单“帮助 → 检查更新…”可立即检查。
- 检查逻辑在 `desktop/updater.mjs`，只接受高于当前语义版本的 `v*` 标签。
- 更新包按平台选择：macOS 用 `DingBell-<版本>-universal-mac.zip`，Windows 用 `DingBell-<版本>-x64-win.exe`，两者都校验 `SHA256SUMS.txt` 中的 SHA-256。
- macOS 点击“立即安装”后，后台脚本等待当前进程退出，把旧 `.app` 移到 `update/backup-<版本>`，复制新版，清理备份并重新打开。
- Windows 点击“立即安装”后，后台 `cmd` 脚本等待 PID 退出，静默运行 NSIS 安装包（`/S`，`runAfterFinish=false`），然后重新启动 `DingBell.exe`；安装位置、数据目录和账号都不变。
- 数据目录、`desktop-secrets.json` 和账号不会被动；安装失败时脚本恢复旧 `.app`。

macOS 的 Squirrel.Mac 原生自动更新要求新旧包有相同 Apple Team ID；当前 ad-hoc 包没有 Team ID，所以这里使用“校验哈希 + 用户确认 + 自动替换”的自更新路径，而不是 `electron-updater` 的静默 Squirrel 安装。将来换成 Developer ID 签名时，发布资产和校验流程不需要改变。

## 本机文件位置

macOS 默认目录：`~/Library/Application Support/DingBell/`。

- `data/business.sqlite`、`data/objects/`、`data/agents/`：业务库、对象存储与 Pi 运行时
- `desktop-secrets.json`：`BETTER_AUTH_SECRET` 与店铺凭证加密密钥环（`0600`，只创建一次）
- `account.txt`：首次启动自动创建的账号说明（邮箱、密码、工作区，`0600`）
- `server.log`：本地服务进程日志（超过 5 MB 时下次启动轮转成 `server.log.1`）

`DINGBELL_DESKTOP_USER_DATA` 可以把上述目录整体改到别处，便于测试或多份隔离安装。备份必须复制整个目录并另外保存 `desktop-secrets.json`；丢失后者会让登录会话失效、已保存的店铺凭证无法解密。

## 首次启动

首次启动不需要表单：主进程自动创建本机 owner、一个工作区和三条预置回复策略，然后自动登录进入工作区，首页主卡片就是「添加店铺」。

默认账号（可用环境变量在**首次启动前**覆盖）：

- 邮箱：`admin@dingbell.local`，变量 `DINGBELL_DESKTOP_EMAIL`
- 密码：`DingBell-Local-2026`，变量 `DINGBELL_DESKTOP_PASSWORD`（8—128 字符）
- 称呼：`管理员`，变量 `DINGBELL_DESKTOP_NAME`
- 工作区：`我的工作区`，变量 `DINGBELL_DESKTOP_WORKSPACE`

创建成功后账号信息写到 `account.txt`（`0600`）。如果覆盖值不合法，启动会回退到手动设置窗口，不会卡住。已经创建过账号的安装不会重建或覆盖密码；忘记密码只能备份并移走 `data` 目录后重新启动。

桌面安装不发验证邮件，也不写 `bootstrap_installation`；账号在本机创建并标记为已验证。登录页只提供密码登录（未配置 Resend 时验证码登录自动隐藏）。

## 成员与权限（没有管理员角色）

DingBell 内部没有“所有者 / 管理员 / 部署管理员”这种分级：**每个已验证的公司成员权限完全相同**。

- 邀请：任何成员都可以用邮箱邀请同事，邀请不再携带角色；对方验证邮箱并确认后直接成为成员。
- 移除：任何成员都可以移除其他成员；不能移除自己。
- 公司级配置（时区、模型、回复策略、知识库、店铺、订单历史、导出、账务、推送）对所有成员开放。
- `member.role` 列仍然存在（better-auth 的适配器要求），但应用只写入 `member`；迁移 `0092_flatten_company_roles` 会删除旧的“至少一名所有者”触发器，把遗留的 owner/admin 行改写成 member，并在改写前把这些行原本隐含的“可访问全部店铺”落成真实 `store_grant` 记录，避免升级后看不到会话。
- 店铺访问仍然按 `store_grant` 判定：成员只能看到被明确授权的店铺，消息中心、回复、转交和导出都遵循同一份授权。创建店铺的人会自动获得该店铺授权；其他成员由任一成员在「店铺访问权限」里显式授权，随时可以逐店回收。
- better-auth 的组织接口也会校验角色，因此 `src/modules/identity/config.ts` 给 owner / admin / member 三个内置角色配置了**同一套权限**，避免邀请被 SDK 自己拦下。

对应测试：`tests/membership-*.test.ts`、`tests/invitations-http.test.ts`、`tests/roles.test.ts`、`tests/e2e/membership.spec.ts`。

## 组织与工作区

单工作区账号（桌面版固定如此）登录后不再出现「选择公司」：`/api/workspace-bootstrap` 在账号只有一个公司时直接把它当作活动工作区，多公司账号仍保留原来的选择页。会话里的 `active_organization_id` 不因此被改写，接口授权仍按 URL 中的 `companyId` 复核成员关系。

## 数据同步与消息触发（无 Push）

桌面版不使用 Ozon Push WebHook：本机没有公网 HTTPS 回调地址，也没有外部事件入口。启动服务时写入 `DINGBELL_LOCAL_MODE=1`，所有数据都从本机主动读取 Ozon Seller API：

```
应用启动 → 引导对齐（每个已验证店铺一次）→ 协调器按到期时间逐页读取
  → 会话列表（60 秒）→ 每个会话的增量消息 / 历史回填（活跃 60 秒、空闲 15 分钟）
  → 商品目录与详情、FBS / FBO / FBP 包裹（按各自窗口续跑）
  → 本地事务提交（游标 + 资料 + ingest outbox 同批写入）
  → 新入站消息唤醒投递 → 会话控制器 → AI 调度 → 人工/AI 回复
```

- `src/platform/local.ts` 是本地模式单一标志；`src/modules/sync/runner.ts` 的 `pollingEnabled()` / `discoveryInterval()` 在本地模式强制开启 60 秒扫描，托管部署仍保持「默认不轮询、显式配置才开」。
- 消息触发不再依赖 Push 事件：只有增量读取中「游标之后的入站新消息」会在同一事务里写成 `ingest_event.pending` 并立刻唤醒投递；引导回填和历史消息仍然只入库、不触发 AI（`src/modules/sync/runner.ts:162`）。
- 本地模式启动时 `/api/setup` 与 `/api/workspace-bootstrap` 返回 `setup.local=true`；店铺详情页隐藏 Push 面板，改为显示本机同步说明。各来源的启用/停止、能力检查、错误重试沿用原有机制。
- 应用关闭时不读 Ozon；再次启动后从持久化游标继续，不重复导入、不补发旧消息。

## 自定义模型网关（桌面版）

模型 Base URL 不是任意填的：`src/modules/company-model/security.ts` 的 `modelBaseUrl()` 只接受
HTTPS、默认端口、无查询串/片段的地址，且主机名必须在信任列表里。内置的 Pi 供应商目录和一批常见
供应商主机默认放行；其余主机需要在 `AI_MODEL_ALLOWED_HOSTS` 里显式允许。

桌面版没有独立的管理角色，所以同一条白名单改成读 `~/Library/Application Support/DingBell/desktop-settings.json`
（Windows 为 `%APPDATA%\DingBell\desktop-settings.json`），启动时注入到 Node 服务的环境变量里：

```json
{
  "aiModelAllowedHosts": ["amr-link.open-design.ai"]
}
```

- 只写主机名，不要写 `https://`、端口、路径，也不要写通配符。
- 必须是公网可解析域名；`localhost`、`*.internal`、`*.local`、IP 字面量都会被忽略。
- 文件不存在是正常的；JSON 损坏或字段类型不对时不会放宽白名单，只在 `server.log` 里记一条警告。
- 修改后需要重启应用（服务进程只在启动时读取）。
- 进程环境里已有的 `AI_MODEL_ALLOWED_HOSTS` 会与该文件合并，两者都会被校验。

对应测试：`tests/desktop-settings.test.ts`。

## 已知限制

- **没有邮件通道**：邀请成员、找回密码、验证码登录都依赖 Resend，桌面版默认不配置。需要这些能力时可在启动环境里提供 `RESEND_API_KEY` 与 `MAIL_FROM`。
- **模型与预算**：AI 接待默认关闭，需要在「公司设置」里自行填写模型连接并完成测试。
- **只有一个本机实例**：单实例锁 + SQLite 进程锁，同一数据目录不能同时跑两个进程。
