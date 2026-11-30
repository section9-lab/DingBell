# Lint 与规则持续迭代

## 1. 分层

- Biome：格式化、快速粗筛、低误报的常规规则。
- ESLint：深度 AST 检查、项目语义规则、AI 可执行的修复指令。
- TypeScript：`pnpm run check:types`，负责类型系统真相。
- 测试：`pnpm test`，负责业务行为真相。

命令：

```sh
pnpm run format
pnpm run format:check
pnpm run lint
pnpm run lint:biome
pnpm run lint:eslint
pnpm run check:types
pnpm test
```

`format` 不进入 `check:release`：避免历史代码一次格式化产生巨大 diff。新代码应先格式化再提交。

## 2. ESLint 现状

当前 ESLint 使用 `@interlace/eslint-devkit` 创建项目规则，规则消息按“AI 可直接执行”的格式编写：

- `dingbell/require-tenant-scope`
  - 检查租户表的原始 SQL 写入是否带 `organization_id`。
  - 修复指令：在 `WHERE/VALUES` 中加入 `organization_id=?` 并绑定 `actor.orgId`。
- `dingbell/no-raw-business-fetch`
  - 阻止业务模块绕过 Ozon adapter 直接调用 `fetch`。
  - 修复指令：改用 `readOzonJSON/readOzonPDF` 或注入 fetcher。
- `dingbell/require-bounded-json-each`
  - 警告未显式限制输入大小的 `json_each` SQL。
  - 修复指令：在 SQL 前验证数组长度和 JSON 字节数。
- `dingbell/no-console-log`
  - 应用代码禁止 `console.log`。
  - 修复指令：改用 `logEvent(event, fields)`。
- `dingbell/no-ts-ignore`
  - 应用代码禁止 `@ts-ignore`。
  - 修复指令：修正类型或显式收窄。
- `dingbell/no-hardcoded-secret`
  - 警告字面量密钥。测试夹具豁免。
  - 修复指令：从环境变量或桌面密钥文件读取，并在边界校验。

当前策略：error 阻断提交，warning 作为 AI 迭代 backlog。

## 3. AI 规则迭代流水线

1. **审查历史 → 规则候选**
   - 用 `lint-rule-gen` 从 PR review、事故复盘和回归 bug 中提取重复问题。
   - 输出：规则候选、反例、正例、适用范围、建议严重级别。

2. **规则候选 → 规则实现**
   - 用 ESLint Rule Generator Agent 生成规则文件和测试。
   - 规则必须包含：
     - `meta.docs.description`
     - AI 可执行的 `messages`
     - 至少一个正例和多个反例
     - 明确的文件作用域

3. **规则实现 → devkit 增强**
   - 用 `@interlace/eslint-devkit` 的 `createRule` 和 AST 工具实现规则。
   - 错误消息必须告诉 AI“怎么改”，不是只说“这里错了”。
   - 能自动修复的提供 fixer；不能自动修复的写清修复步骤。

4. **文档约定 → 规则**
   - 用 `codemyrules` 把 `AGENTS.md`、`CONTRIBUTING.md`、架构文档中的稳定约定编译成规则。
   - 只在约定稳定后编译，不把一次性方案变成规则。

5. **修复知识 → 知识库**
   - 用 `lintkb` 维护团队修复知识库。
   - 每条规则链接到：为什么有这条规则、典型误报、标准修复、相关测试。
   - AI 修复失败时先查知识库，而不是凭猜测改代码。

## 4. 规则生命周期

`审查发现 → 候选规则 → 单测 → warn 试运行 → 清理存量 → error 阻断 → 文档与知识库`

规则升级为 error 前必须满足：

- 现有代码 0 error。
- 对目标文件集无误报。
- 有测试覆盖正例和反例。
- 错误消息可被 AI 直接执行。

## 5. 写入新规则的最小清单

- `eslint.config.js` 注册规则。
- `tools/eslint-rules/` 或同目录测试覆盖正例/反例。
- 更新本文档的规则列表。
- 若规则来自文档约定，同步更新 `codemyrules` 源。
- 若修复方式非显然，写入 `lintkb`。

## 6. 不做什么

- 不用 ESLint 做格式化；交给 Biome。
- 不把业务偏好写成规则；规则必须能减少真实缺陷。
- 不在 CI 中一次开启大量新 error；先 warn，再清理，再阻断。
- 不用规则替代类型系统、测试或代码评审。
