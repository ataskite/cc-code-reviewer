# Scan Examples

本文件只展示当前有效的交互顺序和关键输出契约。每次 `INTERACT` 都必须单独调用并等待用户响应。

## Codex 原生选项交互

下文的方括号表示逻辑选项，不是在 Codex 中打印文本菜单。主 Skill 按 `runtime/codex.md` 调用原生工具：优先使用可用的异步工具，否则使用当前模式和用途允许的同步工具。

- 单选入口：调用工具展示“增量审查 / 全量审查 / 指定模块”。异步调用返回后让出当前轮次；用户实际选择“全量审查”后才进入范围处理。
- 多选报告：对每个可选目标依次展示“选择 / 不选择”，包括 SARIF 等当前流程中的全部目标；累积用户选择后回显完整集合。不得用几个常见组合替代任意组合能力。
- 选项超限：例如工具最多支持 3 项时，先展示“standard（推荐）/ fast（仅输出 P0）/ 更多模式”，选择“更多模式”后再展示“deep / security / 返回”。
- 最终确认：回显执行计划，再使用当前用途允许的原生工具单独确认。预选“确认执行”不等于用户同意；无回答不启动审查。
- 工具不可用：说明受限步骤与宿主/模式并暂停，禁止文本降级；不得要求用户回复数字替代选项工具。

## Java 单模块全量审查

```text
用户：帮我审查 /workspace/order-service

我：🔍 预扫描完成

📂 项目：order-service
- 类型：Maven 单模块
- Java 文件：42
- 生产代码行数：3,850

🧩 技术栈扫描
| 技术栈 | 识别证据 | 建议维度 | 专项规则 |
|--------|----------|----------|----------|
| Spring Boot | spring-boot-starter-web | 3,5,8 | 配置安全、运行时暴露 |
| Validation | spring-boot-starter-validation | 1,3,5,15 | 输入边界、参数校验 |

🔌 lark-cli：✅ 可用
🧩 项目 ignore：✅ 已启用（已忽略 2 个问题）

→ INTERACT：请选择审查模式
  [fast（仅输出 P0） | standard（推荐） | deep | security]
→ 用户：fast（仅输出 P0）

→ INTERACT：请选择审查报告的保存方式
  [本地 Markdown 报告 | 飞书云文档 | 飞书多维表格]（多选）
→ 用户：飞书云文档、飞书多维表格

→ INTERACT：请选择本次审查入口
  [增量审查 | 全量审查 | 指定模块]
→ 用户：全量审查

我：全量审查自动使用「全量代码」。
→ INTERACT：请选择审查使用的模型档位
  [继承当前会话（推荐） | 经济档 | 平衡档 | 最高能力档]
→ 用户：继承当前会话（推荐）

我：📋 执行计划
- 审查类型：存量审查
- 审查范围：全量代码
- 审查模式：fast
- 输出级别：仅 P0
- 审查模型：inherit
- 报告保存方式：飞书云文档、飞书多维表格

→ INTERACT：确认执行计划
  [确认执行 | 取消]
→ 用户：确认执行

我：🚀 启动单 Agent 审查
- 注入 REVIEW_INPUT_PATH（selected=true 是唯一正式范围）
- 注入 REVIEW_UNITS_PATH（只按结构关联组织阅读顺序，不预判安全问题）
- 注入 REVIEW_RULES_RESOLVED_PATH
- Agent 只落盘 Markdown，主 Skill 负责后续飞书保存

我：✅ 代码审查已完成
- 项目 ignore 命中 2 条规则，过滤 5 个同类问题
- 报告已保存到：/workspace/order-service/code-review-report-order-service-20260810-120000.md
```

## 增量审查

```text
用户：审查 /workspace/payment-service 最近的改动

我：完成预扫描后逐步确认审查模式、报告保存方式和审查入口。
→ 用户选择：增量审查

我：📜 最近提交概览
1. a1b2c3d validate payment callback
2. d4e5f6a add retry policy
3. 0123abc refactor payment client

→ INTERACT：审查最近几次提交的变更？
  [最近 1 次 | 最近 3 次 | 最近 5 次（推荐） | 最近 10 次]
→ 用户：最近 3 次

→ INTERACT：是否对照历史报告标记「上轮已报」并生成跨轮对比？
  [跳过（默认） | 对照历史报告（标记 + 对比）（在 Other 中提供上一份报告的本地 Markdown 路径）]
→ 用户：跳过（默认）
（提供路径时，报告落盘后先执行 mark-repeat-findings.sh 标记、再执行 compare-review-reports.sh 生成「📊 与上轮报告对比」四桶小节；路径不存在则提示一次并按跳过处理，不阻塞审查）

→ INTERACT：请选择审查使用的模型档位
→ 用户：平衡档

我：📋 执行计划
- 审查类型：增量审查
- 审查范围：最近 3 次提交
- 审查模型：balanced
- 正式输入：prepare-review-input.sh 冻结的 selected 文件
- 项目规则：只解析 selected 文件，不把范围外文件带入规则结果

→ INTERACT：确认执行计划
  [确认执行 | 确认执行（附业务背景） | 取消]
→ 用户：确认执行（附业务背景）

→ INTERACT：请提供业务背景
  [使用所审提交的 commit message（仅增量可选） | 使用需求/规格文件 | 跳过背景]
→ 用户：使用需求/规格文件（未附路径）
→ INTERACT：请提供需求/规格文件路径（.md / .markdown / .txt）
  [改用所审提交的 commit message（仅增量可选） | 跳过背景]
→ 用户（Other）：docs/requirements/checkout.md
→ 我：（执行 core/read-review-background.sh → BACKGROUND_FILE_STATUS=OK；文件全文作为 REVIEW_BACKGROUND，最终汇总披露 `业务背景来源：checkout.md（需求/规格文件）`）

【同一位置的另一种走向：路径不存在】
→ 用户（Other）：docs/requirements/checkout-old.md
→ 我：（BACKGROUND_FILE_STATUS=NOT_FOUND → 不追问，回退到本次增量已收集的提交记录文本作为背景，最终汇总披露 `业务背景文件未读取（文件不存在）：checkout-old.md`）

（目录、命名管道、超过 1 MiB、内容为空同样 fail-open 回退；超过 8000 字符时脚本在行边界截断并追加截断说明，最终汇总另披露 `业务背景已截断至 8000 字符`；选择「使用所审提交的 commit message」时注入本次已收集的提交记录文本；用户全程未提背景时，增量审查同样默认注入；带编号的需求条目（如 PAY-1）会在相关发现中引用对照）
```

增量报告的「行为变更披露」小节示例（有意为之、无缺陷的行为变更也独立披露；无内容时整节省略；fast 模式不输出）：

```markdown
## 🔄 行为变更披露（仅增量审查，有内容时输出）

### 行为变更-1 | 支付接口不再信任客户端传价

**受影响工作流**：H5 收银台旧版本直接调用 `/api/pay/create` 并传 `totalAmount`
**变更前 → 变更后**：服务端采用请求体 `totalAmount` 结算 → 忽略该字段、一律按订单服务价格结算；仍传价的老客户端金额不再生效
**支撑位置**：src/main/java/com/example/pay/PayController.java:88
**意图判断**：有意变更（commit「支付金额服务端化」；验收标准 PAY-2）
```

## Security 专项与越权证据边界

```text
→ 用户选择：security
我：📋 执行计划
- 审查模式：security
- 统一框架：references/security/enterprise-security-framework.md
- 覆盖重点：身份、授权/越权、注入、文件与外部资源、敏感数据、业务安全、配置依赖、AI 集成
- 证据状态：静态已证实 / 待确认项 / 运行态已验证

我：安全专项只基于静态代码、配置、依赖和可见调用链形成结论。
无法闭合的网关、策略中心、运行配置或真实数据条件，输出最小权限矩阵验证方案；未获授权时不对生产系统发起攻击。

我：逐文件读取完成后，还会执行授权面二次扫描：
- 按“入口 × 受保护动作”建立台账
- 验证同角色异对象、低权限高功能、跨租户、对象属性、批量/嵌套资源、替代入口
- 报告披露：已绑定 / 未绑定 / 外部证据缺失 / 不适用
- 文件覆盖率不等于授权面覆盖率；未闭合的外部授权统一进入待确认项

（前端项目另注入离线 Node Security Control Catalog：）
- 本轮适用安全控制：{security-controls.json 绝对路径}（frontend 才有；其余语言显示“未启用”）
- Node 攻击面索引：{security-surface.json 绝对路径；启用 Node profile 才生成，只是导航候选}
- Node 代理与身份专项：{node-proxy-auth-rules.md 绝对路径；security+frontend 必须读取}

Node API/BFF 的控制台账包含 HOSTROUTE（固定网络目标但 Host 可改路由）、PROXYCAP（服务端 service/Host/path/method 能力与主体授权）、JWTAUTH（完整 JWT 接受链）和 PROXYTRUST（真实代理拓扑与 forwarded 来源）。调用者可选受授权 capability 不等于漏洞；未知 Ingress/认证网关/拓扑明确列缺证据，不能宣称完整攻击链已复现或风险关闭。
- 报告输出「🛡️ Security 控制覆盖」台账（封闭五状态 + 对账 N = A + B + C + D）
- 落盘后校验台账；校验失败不上传飞书、不导出 SARIF，保留本地报告并说明结构无效原因
```

## Maven 大仓库可恢复分批审查

Maven 多模块存量审查先按当前已确认范围重算规模。只有
`estimated_tokens > 1000000` 时才展示步骤 4B，选择分批策略后使用
`plan-large-batches.sh`；小于或等于 100 万估算 token 的多模块仓库跳过 4B，
直接使用单 agent。其他文件级存量审查也只在 `estimated_tokens > 1000000` 时进入文件分批；
所有模型统一按 1M 上下文规划。

```text
用户：帮我审查 /workspace/large-enterprise-app

我：完成预扫描后逐步确认：
1. 审查模式：standard
2. 报告保存方式：本地 Markdown 报告
3. 审查入口：全量审查
4. 当前全量范围达到大仓门槛，存量审查方式：AI 智能规划分批
5. 审查模型：最高能力档

注意：模型必须在分批判定和批次选择之前确认。

我：📦 大仓库审查任务
- Run ID：20260810-120000-main-standard
- 语义增强：jdtls-lsp
- 批次数：8
- 生产 Java 文件：1,250
- 生产 Java 行数：185,000

| 批次 | 状态 | 行数 | 文件数 | 模块 |
|------|------|------:|------:|------|
| batch-001 | 待执行 | 28,400 | 310 | order-api,order-service |
| batch-002 | 待执行 | 27,900 | 295 | payment-service |
| batch-003 | 待执行 | 26,800 | 276 | inventory-service |

→ INTERACT：请选择本轮执行批次
  [执行 3 批 | 执行 5 批（推荐） | 执行全部 8 批]
→ 用户：执行 5 批（推荐）

→ INTERACT：请选择并发扫描策略
  [串行执行（默认） | 2 路并发 | 3 路并发]
→ 用户：2 路并发

我：📋 执行计划
- 审查模型：maximum
- 本轮批次：5 / 8
- 并发数：2
- 亲和性 cost 放宽只作用于软预算，批次成本不得超过 HARD_MAX_BATCH_COST=325000
- 每批完成后写入 BATCH_RESULT_PATH（对应 results/batch-XXX.md）和状态文件
- 批次中断但已产出至少一条正式发现时写 partial（部分完成待重跑）：已产出发现照常落盘，后续可整批重跑
- 合并前对纳入批次自动执行跨文件重归档（fail-open）：证据代码唯一命中审查范围内另一文件时迁移位置，多命中保持原状

→ INTERACT：确认执行计划
→ 用户：确认执行

我：完成本轮后生成阶段性报告；未纳入本轮的批次保持 leftover，不进入正式结论。partial 批次的已产出发现会在合并时纳入（标注"部分完成已纳入"），但覆盖统计保守不计，报告保持阶段性。

我：✅ 本轮审查完成
- P0-1：高置信已证实：生产订单请求参数直达未参数化 SQL，无有效校验或绑定防护，可破坏关键订单数据，必须阻断发布
- P0-2：高置信已证实：生产支付链路发生部分提交，无回滚或补偿防护，可造成资金错误，必须阻断发布
- run-manifest.json 使用仓库相对路径，并为跨 clone/workspace 生成稳定 item_id

我：批次失败归因示例——假设本轮 batch-004 因上下文耗尽失败且零产出，状态 JSON 按「中断归因枚举」（封闭五值）写入必填的 failure_class：

{ "batch_id": "batch-004", "status": "failed", "finding_count": 0, "result_path": null, "failure_class": "context_exhausted", "error": "上下文耗尽，需要整批重跑" }

失败与 partial 批次的 failure_class 会反映到失败归因统计：批次状态总览的错误列随之显示 [短标签] 原error（如 [上下文耗尽] 前缀），summary.json 的 failed_by_class 按解析后枚举计数，show-batch-status.sh 追加一行失败归因统计：
失败归因: 上下文耗尽 ×1

我：恢复前必须过 validate-resume-input 门禁（--rules）。用户次日要求复用未完成的 RUN_DIR，展示可调度批次之前主 skill 必须先执行：
bash scripts/core/validate-resume-input.sh "$RUN_DIR" "$PROJECT_DIR" --rules
→ 本次门禁 exit 2 输出单行 INPUT_CHANGED=review-input.json sha256 mismatch recorded=… actual=…，stderr 另有 ERROR_INPUT_CHANGED 行与中文处置建议。

门禁退出码非 0（INPUT_CHANGED / RULES_CHANGED / FROZEN_INPUT_MISSING / 用法错误）：不得列出任何可调度批次，向用户转述门禁输出的单行原因与建议行，经用户确认整体重新规划并创建新的 RUN_DIR；legacy 计划缺 rules_snapshot_sha256 在 --rules 下同样 fail-closed（RULES_CHANGED=legacy run lacks rules snapshot）。仅当输出 GATE_OK=<run_id> 时才放行进入既有 pending/partial/failed 调度流程。
```

## lark-cli 不可用时

```text
🔌 lark-cli：⚠️ 飞书保存不可用：lark-cli 命令未安装

我：报告保存方式自动设为本地 Markdown 报告，不再询问飞书输出；其他 INTERACT 步骤保持不变。

审查完成后：
📄 报告已保存到：/workspace/demo/code-review-report-demo-20260810-123000.md
```

## Vue 3 与 React 信号共存

```text
用户：帮我审查 /workspace/admin-dashboard

我：🔍 预扫描完成
- 类型：frontend-vue3
- 证据：.vue SFC、vue@3、@vitejs/plugin-vue、pinia
- 额外检测到 React 依赖，但按 Vue 优先策略路由到 Vue 3
- 正式范围：受支持 package-local src 下的生产源码（含 BFF server 层时另附 `SERVER_ROOT:formal` 包根声明）

后续仍按同一顺序逐步确认：审查模式 → 报告保存方式 → 审查入口 →
可选目录范围 → 审查模型 → 可选批次/并发 → 最终执行计划。
```
