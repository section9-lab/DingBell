# 商品与订单字段性能调查

日期：2026-11-29

## 1. 调查口径

- 数据库：当前桌面端真实 SQLite 副本，已应用到 `0087_merge_posting_tables.sql`。
- 规模：927 个商品、900 条商品详情快照、900 条客服资料、1827 条 SKU 别名。
- 当前本地没有包裹数据，订单查询计划用当前统一 `posting` 结构与真实索引验证。
- 只记录执行计划和字段使用证据，不修改业务数据。

## 2. 结论

1. 商品基础分页不慢：走 `product_scope_unique` 覆盖索引。
2. 商品筛选慢点在 JSON 表达式：名称、货号、价格、上架时间筛选都只能限定店铺后逐行计算 JSON。
3. 商品表字段多，但其中：
   - `list_source_updated_at`、`facts_source_updated_at` 确认永远为 NULL。
   - `product_source_snapshot.source_updated_at` 确认永远为 NULL。
   - `product_name_map`、`product_category_attribute` 当前无数据，业务仍有潜在用途但应延后处理。
   - 同步状态字段混在商品主表里，导致主表宽。
4. 订单统一表已经合并成功，但订单时间仍从 JSON 计算；这是订单列表排序和区间筛选的主要成本。
5. 最优方向不是把所有 JSON 字段机械展开，而是：
   - 真实化高频筛选/排序字段；
   - 原始证据保留在快照；
   - 同步状态拆到独立表；
   - 低频可选资料保留 1:1 子表。

## 3. 实测执行计划

### 商品基础分页

SQL 形态：

```sql
SELECT product.id
FROM product JOIN store ON ...
WHERE product.organization_id=? AND product.store_id=? AND product.id>?
ORDER BY product.id LIMIT ?
```

执行计划：

```text
SEARCH store USING COVERING INDEX store_id_organization_unique
SEARCH product USING COVERING INDEX product_scope_unique
```

结论：基础 cursor 分页正常。

### 商品名称/货号/价格/上架时间筛选

执行计划均为：

```text
SEARCH store USING COVERING INDEX store_id_organization_unique
SEARCH product USING INDEX product_scope_unique
```

没有出现 FTS 或字段索引，说明 JSON 条件在扫描每一行后计算。

涉及代码：

- `src/modules/commerce/storage.ts:485` 名称 `json_extract(product.facts,'$.name')`
- `src/modules/commerce/storage.ts:489` 货号 `COALESCE(json_extract(...))`
- `src/modules/commerce/storage.ts:494` SKU
- `src/modules/commerce/storage.ts:497-503` 价格
- `src/modules/commerce/storage.ts:533` 上架时间 `julianday(json_extract(product.facts,'$.createdAt'))`

### 商品列表总数

`listCommerceProducts` 每次还会执行一次带相同 JSON 条件的 `COUNT(*)`。筛选越复杂，扫描成本越接近两倍。

### 订单时间筛选

当前订单业务时间来自：

```sql
COALESCE(
  json_extract(... '$.orderDate'),
  FBO json_extract(... '$.createdAt'),
  json_extract(... '$.inProcessAt')
)
```

执行计划显示：

```text
SEARCH p USING INDEX posting_order_idx (organization_id=? AND store_id=?)
CORRELATED SCALAR SUBQUERY 3
USE TEMP B-TREE FOR ORDER BY
```

结论：店铺过滤使用了索引，但时间比较和排序仍无法使用索引。

## 4. 当前真实字段使用统计

```json
{
  "products": 927,
  "productFacts": 900,
  "list_source_updated_at_not_null": 0,
  "facts_source_updated_at_not_null": 0,
  "snapshots": 900,
  "snapshot_source_updated_at_not_null": 0,
  "profiles": 900,
  "sourcing": 0,
  "costing": 0,
  "skus": 1827,
  "nameMaps": 0,
  "categoryAttributes": 0
}
```

可以直接删除的字段：

- `product.list_source_updated_at`
- `product.facts_source_updated_at`
- `product_source_snapshot.source_updated_at`

## 5. 业务上必须保留的能力

商品页面和接口需要：

- 列表筛选：名称、商家货号、SKU、价格、归档状态、FBO/FBS 库存、货源是否填写、成本是否填写、上架时间。
- 列表展示：主图、名称、ID、货号、SKU、价格、详情状态、库存。
- 详情展示：名称、货号、SKU、上架时间、价格快照、主图、图片、来源 SKU、型号变体、库存。
- AI 工具：名称、价格、币种、归档状态、主图、图片、上架时间、型号、货号。
- 知识导入：货号、名称、归档状态、观察时间、详情状态。
- 核算：商品 ID、货号、名称、成本版本。

订单需要：

- 订单号、包裹号、履约方式、状态、商品行、价格快照。
- 按业务时间排序与区间筛选：优先 `orderDate`，FBO 可用 `createdAt`，否则 `inProcessAt`。
- 未知时间排在最后，不能伪造时间。

## 6. 推荐的目标模型

### product：当前业务字段，保持窄表

建议字段：

- `id`
- `store_id`
- `organization_id`
- `offer_id`
- `sku`
- `name`
- `price`
- `currency`
- `archived`
- `listed_at`
- `primary_image`
- `has_fbo_stocks`
- `has_fbs_stocks`
- `model_id`
- `stock_has_stock`
- `stock_observed_at`
- `current_snapshot_id`

共 17 个字段。

删除：

- `listing`
- `facts`
- `list_source_updated_at`
- `facts_source_updated_at`
- `detail_epoch/generation/revision/state/attempt/due_at/error`
- `facts_observed_at/list_observed_at`

### product_snapshot：原始证据

保留不可变快照，并补齐列表原始 JSON：

- `id`
- `organization_id`
- `store_id`
- `product_id`
- `listing_json`
- `facts_json`
- `observed_at`

`product.current_snapshot_id` 指向当前快照，避免 `MAX(observed_at)` 查询。

### product_sync_state：同步状态

- `store_id`
- `product_id`
- `epoch`
- `generation`
- `revision`
- `state`
- `attempt`
- `due_at`
- `error`
- `list_observed_at`
- `facts_observed_at`

这样商品主表不再承担同步队列职责。

### 保留的 1:1/1:N 子表

- `product_stock`：分来源库存，1:N。
- `product_service_profile`：客服描述、属性、尺寸重量，低频更新。
- `product_sourcing`：商家维护的货源，含采购页。
- `product_costing`：核算成本版本，1:N 时间窗口。
- `product_alias`：统一 SKU 和 offerId 别名，后续替代 `product_sku + product_name_map`。

### posting：补一个真实时间字段

新增：

- `order_at`：由同步层根据平台事实计算出的业务时间，单位毫秒。
- `order_time_source`：`order_date | created_at | in_process_at | unknown`。

索引：

- `(organization_id, store_id, fulfillment_type, order_at, posting_number)`
- 保留现有 `(organization_id, store_id, fulfillment_type, order_number, order_id, posting_number)`

订单列表不再在查询里重复展开 JSON 时间公式。

## 7. 索引策略

商品只建立必要高频索引：

- `(organization_id, store_id, offer_id)`
- `(organization_id, store_id, sku)`
- `(organization_id, store_id, listed_at)`
- `(organization_id, store_id, archived, id)`

名称包含匹配不要建 B-tree 索引。当前 927 条可以扫描；如果增长到数万条，再做 FTS5 商品名称索引。

## 8. 不建议做的优化

- 不把所有原始 JSON 字段全部展开；低价值字段会重新把主表变宽。
- 不在 JSON 表达式上建大量索引；维护成本高且容易与同步写入冲突。
- 不删除 `product_source_snapshot`；它是详情证据和知识来源绑定的基础。
- 不把 `product_sourcing` 和 `product_costing` 混成一个表；一个是参考货源，一个是核算版本，生命周期不同。

## 9. 实施状态

已完成：

1. 删除 `product.list_source_updated_at`、`product.facts_source_updated_at`、`product_source_snapshot.source_updated_at`。
2. `posting` 增加 `order_at / order_time_source`，订单列表、核算与 Push 导入写入真实时间；索引 `posting_order_at_idx` 已建立。

3. 商品增加高频真实列和索引，列表筛选、DTO、AI、知识、核算已改读真实列；JSON 仍保留作证据过渡。

4. `product_sku + product_name_map` 已合并为 `product_alias`，旧 `product_sku` 保留兼容视图。

5. `product_sync_state` 已建立，商品同步读写已切到独立状态表；旧同步字段暂留作镜像。

待执行：删除商品表旧同步字段、JSON 移至快照。

## 10. 原实施顺序

1. 删除三类确认永空的 source timestamp 字段。
2. 给 `posting` 增加 `order_at / order_time_source`，订单查询改用真实列。
3. 商品表增加高频真实列并同步写入，JSON 保留过渡。
4. 列表筛选、DTO、AI、知识、核算全部改读真实列。
5. 原始 `listing/facts` 移入快照，商品主表删除 JSON。
6. 拆分 `product_sync_state`。
7. 合并别名表。
8. Squash 迁移并更新所有文档。

每一步都要跑：全新 D1 迁移、真实本地数据副本迁移、完整测试、构建、桌面重启。
