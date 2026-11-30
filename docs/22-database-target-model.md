# DingBell 数据库精简目标模型

日期：2026-11-29

## 1. 核心原则

1. 业务中心是 `store`，不是 `organization`。
2. `organization` 改称工作区/租户，只负责账号、成员、权限和数据隔离。
3. 子表不再重复保存 `organization_id + store_id`，通过父表推导租户。
4. 同一生命周期、同一查询方式的表才合并。
5. 不可变快照、加密凭证、认证会话、审计历史仍保持独立。
6. 当前 `listing/facts` JSON 保留作原始证据；常用业务字段必须变成真实列。
7. 项目未发布，不保留双写和字段兼容层，直接做干净切换。

## 2. 推荐的目标业务模型

### 2.1 技术租户与账号

- `workspace`：当前 `organization`，只保存 `id/name/created_at`。
- `user/session/account/verification`：Better Auth 标准表，保留。
- `member`：`id/workspace_id/user_id/role/created_at`。
- `invitation`：`id/workspace_id/email/role/status/expires_at/inviter_id`。
- `store`：`id/workspace_id/name/platform_store_id/status/revision/outbound_enabled/credential_*`。
- `store_grant`：`store_id/member_id`。

删除重复字段：

- 店铺下属表不再保存 `organization_id`。
- `store_grant` 不再保存 `organization_id`，通过 `member/store` 校验归属。

### 2.2 商品

目标表：

- `product`：商品当前业务投影。
- `product_snapshot`：不可变平台详情证据。
- `product_stock`：分来源库存。
- `product_profile`：客服用描述、属性、尺寸重量，可为空。
- `product_commercial`：货源、采购页、采购价和核算成本版本。
- `product_alias`：SKU、offerId 等别名。

`product` 最小字段：

- `id`
- `store_id`
- `offer_id`
- `sku`
- `name`
- `price`
- `currency`
- `archived`
- `listed_at`
- `primary_image`
- `model_id`
- `synced_at`
- `detail_state`

删除：

- `list_source_updated_at`
- `facts_source_updated_at`
- `product_source_snapshot.source_updated_at`
- `product_sourcing` 与 `product_costing` 的重复采购价结构
- `product_sku` 与 `product_name_map` 的重复别名结构

保留但简化：

- `listing/facts` 只作为原始快照 JSON，不再承担列表筛选、排序和业务 DTO。
- `detail_epoch/generation/revision/due_at/error` 如果同步层可以改为任务表，就从商品表移走。

### 2.3 订单与包裹

三套表合并：

- `fbs_posting + fbo_posting + fbp_posting` → `posting`
- `fbs_posting_observation + fbo_posting_observation + fbp_posting_observation` → `posting_observation`
- `fbs_sync_window + fbo_sync_window + fbp_sync_window + posting_history_sync` → `posting_sync_state`

`posting` 增加 `fulfillment_type`，取值 `fbs/fbo/fbp`。

主键建议：

- `posting(store_id, posting_number)`
- 如果 FBS/FBP 同一 posting_number 会冲突，则使用 `(store_id, fulfillment_type, posting_number)`。

`commerce_posting` 视图可以删除，查询直接走统一表。

### 2.4 会话、消息与回复

目标表：

- `conversation`：`id/store_id/platform_thread_id/type/status/created_at/last_message_at`。
- `message`：`id/conversation_id/platform_message_id/sender_type/direction/content/event_at/received_at`。
- `conversation_state`：`conversation_id/controller_id/lifecycle/reception/work_status/assignee_id/version/updated_at`。
- `conversation_event`：`conversation_id/sequence/action/actor_id/payload/created_at`。
- `reply`：`id/conversation_id/origin/body/state/created_at/sent_at/error`。

简化：

- `message` 不再复制 `organization_id/store_id`。
- `reply` 合并 `send_intent + send_attempt` 的当前状态；发送历史若需要，保留 `reply_attempt`。
- `schema_version` 删除，用 `origin='human'|'ai'` 表达来源。
- `handoff_follow_up_review` 并入 `conversation_event` 或 `handoff_item`，不单独保存当前复核表。

### 2.5 AI

目标表：

- `ai_run`：`id/conversation_id/status/input/config/output/created_at/closed_at`。
- `ai_evidence`：`id/run_id/kind/ref/snapshot_hash/payload/created_at`，`kind='document'|'product'|'order'`。
- `ai_usage`：`run_id/sequence/input_tokens/output_tokens/cache_tokens/cost_micros/settled_at`。

合并：

- `ai_document_evidence + ai_fact_evidence` → `ai_evidence`。
- `ai_execution + ai_generation` 的名称和职责拆清，但不要再加预算表。
- `ai_dispatch` 可并入 `ai_run.status/due_at`，除非确实需要独立租约。

### 2.6 知识库

目标表：

- `knowledge_document`：`id/store_id/product_id/title/language/current_revision/status/updated_at`。
- `knowledge_revision`：`document_id/revision/content/source_refs/status/published_at`。
- `knowledge_chunk`：`document_id/revision/chunk_no/content/hash`。
- `knowledge_text_search`：FTS5 派生索引，保留。

简化：

- `knowledge_product_source` 改为 `knowledge_revision.source_refs` JSON 或通用 `knowledge_source`。
- 知识审计并入通用 `audit_event`。

### 2.7 同步与推送

目标表：

- `sync_source`：`store_id/source/enabled/epoch/due_at/last_success_at/last_error`。
- `sync_checkpoint`：`store_id/source/stream/key/cursor/recent_cursors/revision/due_at/state`。
- `push_event`：`id/store_id/type/dedupe_key/state/payload/received_at`。
- `push_message`：`event_id/message_id/conversation_id`。

合并：

- `sync_cursor + product_sync_cursor + *_sync_window + posting_history_sync` → `sync_checkpoint`。
- `ozon_push_live_message + ozon_push_chat_head` → `push_message`，是否当前 head 由查询决定。

### 2.8 核算、导出与审计

保留：

- `accounting_rule`
- `accounting_expense`
- `accounting_basis`
- `export_job`
- `audit_event`

简化：

- 各类 `*_audit_event` 合并为 `audit_event(subject_type,subject_id,action,actor_id,payload,created_at)`。
- `export_row` 如果导出是流式生成，可删除；否则保留为临时任务数据。
- `conversation_export_audit` 并入 `audit_event`。

## 3. 当前表到目标表的映射

- `organization` → `workspace`：改业务语义，技术表可保留原名。
- `product` → `product`：提炼真实字段，删除永空时间字段。
- `product_sourcing + product_costing` → `product_commercial`：合并为一个版本化商业资料表。
- `product_sku + product_name_map` → `product_alias`：统一别名。
- `fbs/fbo/fbp_posting` → `posting`：三表合一。
- `fbs/fbo/fbp_posting_observation` → `posting_observation`：三表合一。
- `fbs/fbo/fbp_sync_window` → `posting_sync_state`：三表合一。
- `sync_cursor + product_sync_cursor` → `sync_checkpoint`：统一游标。
- `send_intent + send_attempt` → `reply + reply_attempt`：当前状态与历史尝试拆分。
- `ai_document_evidence + ai_fact_evidence` → `ai_evidence`：按 kind 合并。
- 多张审计表 → `audit_event`：通用审计。
- `export_row` → 可删除：改为流式导出。

## 4. 推荐实施顺序

### 第一阶段：低风险清理

- 删除永远为 NULL 的 source timestamp 字段。
- 删除预算兼容层和旧证据表。
- 补齐查询索引。
- 修正文档与 Drizzle snapshot。

### 第二阶段：订单三表合并

状态：已完成。

- 三套 posting / observation / sync window 合并为统一表。
- 旧表名保留为兼容视图和 INSTEAD OF 触发器，供历史夹具过渡。
- `commerce_posting` 保留为展示视图，继续处理 FBS/FBP 去重。

### 第三阶段：商品字段规范化

- 增加真实列 `offer_id/sku/name/price/currency/archived/listed_at/primary_image`。
- 同步写入时同时更新真实列和原始 JSON。
- 列表筛选、排序、DTO 改为真实列。
- 合并 sourcing/costing 与 alias 表。

### 第四阶段：会话与 AI 收敛

- 子表去掉重复租户字段。
- 合并回复意图与当前发送状态。
- 合并 AI 证据表。
- 删除 `schema_version` 兼容分支。

### 第五阶段：同步、审计与迁移 squash

- 统一 sync checkpoint。
- 合并通用审计。
- 将 89 个迁移 squash 为一个 baseline。
- 从最终 Drizzle schema 重新生成 snapshot。

## 5. 不建议合并的表

以下表职责不同，不能为了减少表数量而合并：

- `user/session/account/verification`：认证生命周期不同。
- `store` 与 `store_grant`：店铺与授权是多对多关系。
- `product` 与 `product_snapshot`：当前投影与不可变证据不同。
- `posting` 与 `posting_observation`：当前状态与观察历史不同。
- `conversation_state` 与 `conversation_event`：当前快照与事件流不同。
- `ai_run` 与 `ai_evidence`：运行状态与冻结证据不同。
- `knowledge_document` 与 `knowledge_revision`：当前指针与版本历史不同。
- 加密凭证表与普通配置表：安全边界不同。

## 6. 验收标准

- 新空库只需一个 baseline 迁移。
- 业务表数量明显下降，但每张表职责单一。
- 商品、订单、会话列表不再依赖 JSON 表达式筛选和排序。
- 子表不重复保存租户字段，权限通过父表 joins 校验。
- 所有写操作仍有租户外键、权限检查和幂等约束。
- `pnpm test`、类型检查、Lint、`db:check`、全新 D1 迁移全部通过。
