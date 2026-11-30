# 25. 迁移基线压缩（2026-11-30）

## 结论

历史 89 个 SQL 迁移已压缩为最终 schema 基线，文件位于 `migrations/`：

- `0000_baseline_01.sql`
- `0000_baseline_02.sql`
- `0000_baseline_03.sql`
- `0000_baseline_04.sql`
- `migrations/meta/0000_snapshot.json`
- `migrations/meta/_journal.json`

拆成 4 个文件的原因：单个完整 baseline 约 150 KB，D1 会返回 `SQLITE_TOOBIG`；每块约 27–43 KB，可由 `wrangler d1 migrations apply` 逐文件应用。

最终 schema 包含：

- 79 张业务表（含 FTS5 虚拟表 `knowledge_text_search`）
- 11 个兼容/业务视图
- 115 个索引
- 117 个触发器
- FTS5 的 `knowledge_text_search_insert` / `knowledge_text_search_delete` 触发器

## 为什么没有丢失业务能力

压缩只替换“历史 DDL 演进过程”，不替换最终 schema。生成方式是：在临时数据库中按原顺序执行全部历史迁移，再从 `sqlite_master` 导出最终对象并按依赖顺序重建。

最终对象对比结果：

- 旧库最终对象：320
- 新 baseline 应用后对象：320
- 缺失：0
- 多出：0
- SQL 文本差异：0

对比时排除了 D1/Wrangler 自己的 `d1_migrations`、`_cf_METADATA`、`_cf_ALARM` 以及 FTS5 shadow/index 对象。

## 本地桌面数据库升级

桌面端使用 `src/platform/node/database.ts` 的 `migrateSqlite()`，账本表为 `dingbell_migrations`。

已有本地安装升级时的行为：

1. 若账本已有旧迁移记录，但没有任何 `0000_baseline_*` 记录，说明数据库来自压缩前版本。
2. 程序只向账本写入 4 个 baseline 文件的 SHA-256，不重放 DDL。
3. 已有表、索引、触发器和业务行保持原样。
4. 之后遇到同名 baseline 时按哈希校验，防止应用后被修改的迁移文件。

这条路径由 `tests/desktop-provision.test.ts` 的回归测试覆盖。

真实本地数据副本验证：

- 升级前账本：89 条（到 `0091_product_sync_state.sql`）
- 升级后账本：93 条（新增 4 条 baseline）
- `product` 行数：927（升级前后不变）
- `foreign_key_check`：0 条违规

升级前备份保存在：

`~/Library/Application Support/DingBell/data-backups/20261130-012718`

## 验证命令

```bash
pnpm run db:check
pnpm test
pnpm run check:platforms
pnpm run check:release
pnpm run build
pnpm run build:node
pnpm run desktop:build:mac
```

结果：

- `pnpm test`：1020/1020 通过
- `pnpm run db:check`：`Everything's fine 🐶🔥`
- 类型检查、release check、Cloudflare 构建与 Node 构建通过
- 桌面版已重新构建并安装到 `/Applications/DingBell.app`
- 新桌面进程日志：`DingBell HTTP server ready.`

## 对历史测试的处理

历史迁移的“旧版本升级到新版本”测试已删除，因为压缩后仓库不再保留中间 DDL，无法也不应重建旧版本数据库来重复验证已经归档的历史演进。

保留了当前 schema 上的业务、权限、FTS5、桌面 provisioning 和 baseline 账本回归测试。`test:upgrade-local` 已改为指向仍存在的测试：

```bash
node --test --test-concurrency=1 \
  tests/desktop-provision.test.ts \
  tests/stores-credentials.test.ts \
  tests/ai-send-contracts.test.ts \
  tests/knowledge-search.test.ts
```
