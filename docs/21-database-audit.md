# DingBell 数据库审计与业务图

审计日期：2026-11-28

## 1. 结论先行

2026-11-28 已执行第一轮 SQL 清理：

- 删除 `ai_budget`、`ai_budget_audit`、`budget_reconciliation_state`、`ai_knowledge_evidence`。
- 删除 `ai_execution.budget_id` 及对应外键、触发器。
- 新增商品资料补全、公司活动、发送统计 4 个索引。
- 修正 Drizzle 配置，并生成 `0087_snapshot.json`。
- 删除 FBS/FBO/FBP 观察表中永远为 NULL 的 `source_updated_at`。
- 合并 FBS/FBO/FBP 包裹、观察历史和同步窗口为统一 `posting` 模型。
- 删除商品与商品快照的永空 source timestamp 字段。
- 给 `posting` 增加真实 `order_at / order_time_source`。
- 商品增加 `offer_id / sku / name / price / currency / archived / listed_at / primary_image / has_fbo_stocks / has_fbs_stocks` 真实列与索引。
- 合并 `product_sku + product_name_map` 为 `product_alias`。
- 新增 `product_sync_state`；商品同步读写已改用它，旧字段保留为镜像，下一步删除。
- 当前 Drizzle 84 张表与 D1 最终业务表逐列对齐。

当前数据库不是“表设计完全失控”，核心租户隔离、不可变快照、会话控制投影和游标分页都有明确约束。真正需要优先处理的是：

1. **89 个历史迁移仍需 squash；当前 schema 已对齐，但迁移历史仍包含大量重建和兼容层。**
2. **商品和订单把大量筛选字段放在 JSON 中，数据增长后会出现店铺级扫描与临时排序。**
3. **消息、事件、AI 运行和审计表没有统一保留策略，会无限增长。**
4. **FBS/FBO/FBP 三套包裹表高度重复，适合未发布阶段合并。**
5. **分页方式和删除级联策略仍需统一。**

项目尚未发布，适合直接做一次 baseline squash，而不是继续叠加 `ALTER TABLE` 和兼容触发器。

## 2. 审计方法与当前规模

本次不是只看 `schema.ts`，而是：

- 在隔离的本地 D1 中顺序执行全部迁移。
- 读取最终 `sqlite_master`，还原表、索引、触发器、视图和外键。
- 用当前 Drizzle schema 重新生成一份初始 schema，与 D1 最终结构对比。
- 检查商品、订单、会话、AI、知识、核算等查询模块。
- 用 `EXPLAIN QUERY PLAN` 验证高频查询的实际扫描方式。

当前规模：

- SQL 迁移：89 个，编号 `0000` 到 `0091`，中间有历史缺号。
- 普通业务/认证表：78 张。
- 兼容视图：9 张旧 FBS/FBO/FBP 表名视图；供历史夹具和迁移过渡使用。
- FTS5 虚表：1 张，`knowledge_text_search`。
- D1 内部表：2 张，`_cf_METADATA`、`d1_migrations`。
- 显式索引：109 个。
- 触发器：110 个。
- 视图：10 个，含 `commerce_posting` 与 9 张兼容视图。
- 空库 `PRAGMA integrity_check`：`ok`。
- 空库 `PRAGMA foreign_key_check`：无错误。

历史迁移累计做过 140 次 `CREATE TABLE`、58 次 `ALTER TABLE`、52 次 `DROP TABLE`、180 次 `CREATE TRIGGER`。这些数字说明当前结构经历了多轮重建，不适合继续把迁移历史当最终设计文档。

## 3. 数据库业务图

完整 SVG 业务图：[`database-business-map.svg`](./database-business-map.svg)

SQL 清理决策图：[`sql-cleanup-map.svg`](./sql-cleanup-map.svg)

核心 ER 图：[`database-erd.png`](./database-erd.png) / [`database-erd.svg`](./database-erd.svg)

完整表、用途、字段与外键清单：[`database-tables.md`](./database-tables.md)

主要业务链：

- 用户 → 公司成员 → 店铺权限 → 店铺。
- 店铺 → 商品/订单/聊天同步 → 商品、包裹、会话、消息。
- 消息 → 入站事件 → 会话控制 → AI 运行或人工回复。
- AI 运行 → 证据快照 → 回复意图 → 发送尝试。
- 商品/订单 → 成本与核算依据。
- 会话/回复 → 导出任务与审计。

## 4. 当前表清单

### 4.1 身份与组织

- `user`：用户。
- `session`：登录会话。
- `account`：认证账号。
- `verification`：邮箱验证与重置令牌。
- `organization`：公司。
- `member`：公司成员与角色。
- `invitation`：邀请。
- `invitation_flow`：邀请流程状态。
- `identity_audit_event`：身份审计。
- `rate_limit`：持久限流。

### 4.2 公司与 AI 模型

- `company_settings`：公司设置，例如时区。
- `company_settings_audit_event`：公司设置审计。
- `company_ai_model_revision`：模型配置版本。
- `company_ai_model_credential`：模型凭证密文。
- `company_ai_model_auth_session`：OAuth 设备授权会话。
- `company_ai_model_test`：模型连通性测试。
- `company_ai_model_audit`：模型配置审计。
- `company_ai_reception_default`：公司级 AI 接待默认开关。

### 4.3 店铺与权限

- `store`：店铺、状态、凭证版本、能力与外发开关。
- `store_grant`：成员到店铺的细粒度授权。
- `store_audit_event`：店铺操作审计。
- `store_change_revision`：店铺变更版本。
- `store_push_endpoint`：Ozon Push 端点配置。

### 4.4 同步与 Ozon Push

- `store_coordinator`：店铺级同步协调与租约。
- `store_sync_source`：聊天、商品、FBS、FBO、FBP 同步源。
- `sync_cursor`：聊天 discovery/backfill/incremental 游标。
- `product_sync_cursor`：商品目录与详情游标。
- `fbs_sync_window`、`fbo_sync_window`、`fbp_sync_window`：包裹同步窗口。
- `posting_history_sync`：包裹历史补录任务。
- `sync_bootstrap`：启动全量引导标记。
- `ozon_push_event`：Push 事件与处理状态。
- `ozon_push_live_message`：Push 实时消息关联。
- `ozon_push_chat_head`：会话最新 Push 消息屏障。

### 4.5 会话与消息

- `conversation`：平台会话目录。
- `message`：规范化消息。
- `message_append`：消息追加顺序。
- `ingest_event`：入站事件、投递状态与 AI 入队边界。

### 4.6 会话控制与回复

- `conversation_control`：会话控制投影。
- `conversation_control_event`：控制事件流。
- `handoff_follow_up_review`：转人工跟进复核。
- `handoff_follow_up_item_event`：跟进项证据事件。
- `send_intent`：回复意图。
- `send_attempt`：平台发送尝试与结果。

### 4.7 AI 运行与证据

- `ai_execution`：AI 运行冻结输入、配置、回执与关闭证据。
- `ai_generation`：每次模型调用与用量。
- `ai_dispatch`：AI 派发任务。
- `ai_loop_snapshot`：Agent 循环展示快照。
- `ai_document_evidence`：文档检索证据。
- `ai_fact_evidence`：商品/订单事实证据。
- `ai_loop_snapshot`：Agent 循环展示快照。

### 4.8 知识库

- `knowledge_document`：知识文档与当前发布指针。
- `knowledge_revision`：不可变知识修订。
- `knowledge_chunk`：知识分块。
- `knowledge_product_source`：商品快照到知识修订的来源关联。
- `knowledge_audit_event`：知识操作审计。
- `knowledge_text_search`：FTS5 trigram 派生索引。

### 4.9 商品

- `product`：商品当前投影与 JSON 原始事实。
- `product_source_snapshot`：不可变商品详情快照。
- `product_sku`：SKU 到商品的别名。
- `product_stock`：分来源库存观察值。
- `product_service_profile`：客服用商品描述与属性。
- `product_sourcing`：商家维护的供货渠道与采购价。
- `product_costing`：按有效期划分的成本版本。
- `product_name_map`：offerId 别名映射。
- `product_category_attribute`：类目属性名称缓存。
- `posting_cost_snapshot`：包裹使用的商品成本快照。

### 4.10 订单与核算

- `posting`：三种履约方式的包裹统一表。
- `posting_observation`：包裹列表/详情观察历史。
- `posting_sync_window`：按 source 区分的包裹同步窗口。
- `commerce_posting`：统一包裹查询视图，继续处理 FBS/FBP 去重。
- `accounting_rule`：核算规则版本。
- `accounting_expense`：费用。
- `accounting_posting_basis`：冻结的包裹核算依据。

### 4.11 导出与运行配置

- `export_job`：导出任务与租约。
- `export_row`：导出行投影。
- `conversation_export_audit`：导出审计。
- `bootstrap_installation`：首次安装状态。
- `runtime_agent_binding`：Agent 运行绑定。
- `runtime_platform_setting`：平台运行设置。

### 4.12 回复策略

- `reply_policy`：策略当前版本与发布指针。
- `policy_version`：不可变策略版本。
- `reply_policy_audit_event`：策略审计。

## 5. 问题清单

### P0-1：迁移、Drizzle schema、实际 D1 不一致

状态：已修复表/列层面的漂移；历史迁移 squash 仍待执行。

证据：

- 最新 SQL 是 `migrations/0091_product_sync_state.sql`。
- 最新 Drizzle snapshot 已更新为 `migrations/meta/0091_snapshot.json`。
- `drizzle.config.ts` 已移除两个不存在的 schema 路径。
- 当前 Drizzle schema 能生成 78 张表，与 D1 最终 78 张普通业务表一致。
- 已补齐 `ai_fact_evidence`、`ai_loop_snapshot`、`company_ai_reception_default`、`sync_bootstrap`。
- `product_sourcing.purchase_url` 和 `ai_document_evidence.run_id` 外键已补齐。

`pnpm run db:check` 当前通过，表示 snapshot 链与当前 schema 一致。

影响：以后运行 `drizzle-kit generate` 可能生成重复表、漏字段或错误迁移。

建议：未发布直接 squash 为一个 baseline，并从同一份 schema 生成迁移与 snapshot。

### P0-2：预算功能已移除，但兼容层仍完整存在

状态：已完成清理。

`0085_remove_legacy_ai_budget.sql` 删除预算表、核对表、旧知识证据表和 `ai_execution.budget_id`。`0086_drop_unused_observation_timestamps.sql` 删除三种包裹观察表的永空来源时间字段。`0087_merge_posting_tables.sql` 合并三套包裹结构为 `posting / posting_observation / posting_sync_window`，保留旧表名兼容视图。`0088_product_posting_fields.sql` 删除商品与快照的永空来源时间字段，增加 `posting.order_at / order_time_source` 及其索引。

### P1-1：商品资料补全任务缺少索引

状态：已新增 `product_profile_attributes_due_idx` 和 `product_profile_description_due_idx`。

查询位置：`src/modules/products/storage.ts:49-56`

原执行计划：

- `SEARCH product_service_profile USING INDEX sqlite_autoindex_product_service_profile_1 (store_id=?)`
- `USE TEMP B-TREE FOR ORDER BY`

建议 SQL：

```sql
CREATE INDEX product_profile_attributes_due_idx
ON product_service_profile(store_id, organization_id, attributes_due_at, product_id)
WHERE attributes_state='pending';

CREATE INDEX product_profile_description_due_idx
ON product_service_profile(store_id, organization_id, description_due_at, product_id)
WHERE description_state='pending';
```

验证后执行计划变为 `SEARCH ... USING COVERING INDEX`，不再临时排序。

### P1-2：公司会话活动缺少组织时间索引

状态：已新增 `conversation_activity_org_time_idx`。

查询位置：`src/modules/conversations/company-activity.ts:25-31`

原执行计划：

- `SEARCH event USING INTEGER PRIMARY KEY (rowid<?)`
- `USE TEMP B-TREE FOR ORDER BY`

建议 SQL：

```sql
CREATE INDEX conversation_activity_org_time_idx
ON conversation_control_event(organization_id, projected_at, controller_id, sequence);
```

验证后执行计划变为 `SEARCH event USING COVERING INDEX (organization_id=?)`。

### P1-3：发送尝试统计缺少索引

状态：已新增 `send_attempt_metrics_idx`。

查询位置：`src/modules/analytics/storage.ts:11-24`

原执行计划：

- `SCAN send_attempt`

建议 SQL：

```sql
CREATE INDEX send_attempt_metrics_idx
ON send_attempt(organization_id, store_id, state, finished_at, started_at, conversation_id);
```

验证后执行计划变为 `SEARCH send_attempt USING INDEX ... (organization_id=? AND store_id=? AND state=? AND finished_at>? AND finished_at<?)`。

### P1-4：商品筛选与排序依赖 JSON 表达式

证据：`src/modules/commerce/storage.ts:485-534`

名称、offerId、SKU 使用 `LIKE '%关键词%'`，价格和上架时间直接过滤 `json_extract(product.facts, ...)`。

当前执行计划能使用 `(store_id, organization_id)` 索引，但仍会扫描该店铺全部商品，再逐行计算 JSON 表达式。

建议未发布阶段直接规范化热点字段：

- `product.name`
- `product.offer_id`
- `product.sku`
- `product.price`
- `product.archived`
- `product.listed_at`

原始 `listing`/`facts` JSON 继续保留作证据与扩展字段。名称搜索如果仍需要包含匹配，使用 FTS5，不要依赖 B-tree `LIKE '%...%'`。

### P1-5：订单时间筛选与排序依赖 JSON 和 UNION 视图

证据：

- 旧 `migrations/0058_fbp_orders.sql` 曾定义三表 `UNION ALL`；`0087` 已改为统一 `posting` 表上的视图。
- `src/modules/commerce/storage.ts:751-833` 在视图上按 JSON 推导时间排序。
- `src/modules/accounting/storage.ts:25-47` 也在视图上做时间范围与核算查询。

建议：

- 已合并为 `posting`，使用 `fulfillment_type IN ('fbs','fbo','fbp')`。
- 已合并 `posting_observation` 与 `posting_sync_window`。
- 下一步将 `order_at` 作为真实列并建 `(organization_id, store_id, order_at, posting_number, fulfillment_type)` 索引。
- FBP 去重逻辑改为写入时的明确身份规则，不在读取视图中每次做 `NOT EXISTS`。

### P1-6：缺少统一的数据保留策略

以下表长期追加，但没有统一清理任务：

- `message`
- `message_append`
- `ingest_event`
- `conversation_control_event`
- `send_attempt`
- `ai_execution`
- `ai_generation`
- `ozon_push_event`
- 各审计表
- `session`、`verification`、`rate_limit`

目前只有导出任务有明确过期清理。

建议发布前确定：

- 消息和事件保留多久。
- AI 运行与证据保留多久。
- 审计保留多久。
- 清理是按时间分区、归档表还是异步任务。
- 删除后哪些外键需要从 `CASCADE` 改为显式归档。

### P2-1：FBS/FBO/FBP 结构重复

当前每种履约方式都有：

- `*_posting`
- `*_posting_observation`
- `*_sync_window`

旧结构加上 `posting_history_sync` 和 `commerce_posting`，同一概念被拆成多套表；`0087` 已完成合并。

未发布时建议统一成：

- `posting`
- `posting_observation`
- `posting_sync_source` 或保留统一 `store_sync_source`
- `posting_history_sync`

### P2-2：分页方式不统一

- 商品、订单、会话、活动使用绑定租户和过滤条件的 cursor。
- 店铺、店铺授权、转移成员使用 `OFFSET`。

小管理列表可以接受 offset，但应明确范围；对外业务列表统一 cursor，避免翻页期间数据移动造成重复或遗漏。

### P2-3：级联删除与 AI 历史约束冲突

业务表大多 `ON DELETE CASCADE`，但 `ai_execution.conversation_id` 是 `RESTRICT`。将来若提供删除店铺/公司功能， cascade 到 conversation 时会被 AI 历史阻止。

当前没有正式删除入口，问题尚未触发，但需要在发布前决定：

- 不允许删除有 AI 历史的公司/店铺。
- 或先归档 AI 运行，再删除业务数据。

## 6. 已经做得好的部分

- 大量业务表使用 `(organization_id, store_id, ...)` 复合外键，租户隔离有数据库约束。
- 商品快照、包裹观察、知识修订、消息不可变边界使用触发器保护。
- 会话控制采用 Durable Object 权威 + D1 投影，查询层不把投影当唯一权威。
- 商品、订单、会话 cursor 绑定公司、店铺、查看者和过滤条件。
- FTS5 是可重建派生索引，没有把搜索索引当主数据。
- 导出任务有范围冻结、哈希、租约和 R2 对象校验。
- 写入路径普遍在最终 SQL 中重新检查 session/role/store grant，而不是只依赖 HTTP 前置检查。

## 7. 推荐的未发布清理顺序

1. 将 89 个迁移 squash 为一个 `0000_baseline.sql`。
2. 规范化商品与订单热点字段。
4. 明确消息、事件、AI、审计的保留策略。
5. 从同一份 Drizzle schema 重新生成 snapshot。
6. 把依赖历史迁移编号的测试改为“最终 schema 不变量 + 业务行为”测试。
7. 在全新空库上验证迁移、外键、触发器、FTS 和完整测试。

## 8. Squash 注意事项

当前有 52 个测试文件引用迁移夹具或历史迁移编号，直接删除旧迁移会让测试失败。 squash 不是简单地把 89 个文件拼起来，而是要：

- 只保留最终表和最终触发器。
- 去掉中间 `__new_*` 重建表。
- 去掉历史数据搬迁 `INSERT/UPDATE`。
- 去掉已删除表的 DDL。
- 重写迁移原子性测试为 baseline schema 测试。
- 保留真正属于最终业务的不变量，例如不可变快照、发布门禁、租约与级联约束。
