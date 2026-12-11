# Changelog

## 1.8.0 — 安全规则扩展：对标企业红队演练检查面（2026-12-11）

对照企业红蓝对抗演练方案的红队检查面与数据泄露路径做缺口收敛：附录 API 检查点（API-01~20）与数据泄露路径（D-01~11）在静态审查侧全量覆盖，剩余空缺仅移动端整章（属客户端技术栈决策，见发布说明边界）。本版本无脚本行为变更——全部为规则文档、配置清单、契约测试与版本定稿；Security 控制目录（`CCR-NODE-*`）与离线 OWASP 基线不变。

### 安全

- **安全规则扩展第一批（对标企业红队演练检查面，Security 框架 1.2 → 1.3）**：企业级 Security 框架新增六个检查方向——① WebSocket/SSE 长连接入口（握手独立鉴权、令牌禁走 URL 查询参数、订阅/消息逐条授权、断连重连旧订阅失效、连接内身份变更生效）；② OIDC/OAuth2 联合登录（state/nonce 与会话绑定、redirect_uri 精确白名单、第三方身份绑定/换绑归属决策、隐式流程令牌暴露、id_token 验签与 issuer/aud）；③ 缓存与搜索副本越权（缓存键须含用户/租户维度、敏感响应 `Cache-Control: private/no-store`、搜索索引/读模型必须复用源库权限过滤——副本读取绕过源对象授权即是泄露路径）；④ 异步导出/导入任务（任务/文件归属校验、临时链接有效期与撤销、OOXML XXE、CSV/Excel 公式注入前缀转义）；⑤ 自研 API 签名与防重放（无密钥拼接签名不是授权证据、时间戳/nonce 服务端逐请求校验、网关校验后下游不得直信透传结果）；⑥ 跨环境配置漂移（dev/test/prod 凭证复用、非生产凭证触达生产数据）。语言实现映射同步：Java 框架 5.8 → 5.9（§5.2/5.3/5.4/5.5 六条）、前端框架 2.7 → 2.8（维度 6 缓存与订阅通道）、node-rules 新增四条（WebSocket 订阅授权/OIDC 联合登录/缓存副本/异步任务归属）、Python 框架 1.1 → 1.2（维度 6 五条）、spring-config 与 django-core 清单各补多环境配置漂移项；报告格式版本同步 5.9。同批纳入第二梯队四项：账号状态与会话联动（禁用/注销/降权后已发令牌失效、敏感操作复查账号状态）、对象存储与预签名（签名参数客户端可控、有效期过长不可撤销、直传绕过服务端校验）、RAG 删除后可见性与条目级权限（删除后索引残留仍可检索）、限流维度细化（账号/IP/对象/分页/设备/来源，仅 IP 或仅账号维度均不合格）——分别落地于框架 §3.1/§3.4/§3.6、Java §5.4/§5.5/§5.7/§5.8、node-rules 与 Python 维度 6。`test_contract_docs.sh` 新增 v1.8.0 契约断言块（框架八方向 + 三语言映射 + 双清单漂移项 + 三处版本页脚）。终审补齐四个语言映射薄点：Java 增 TLS 证书校验（trust-all TrustManager/HostnameVerifier 恒真）、GraphQL 字段级授权（逐字段鉴权/内省关闭/深度限制）与业务状态机跳转措辞，Python 增 XXE（lxml/etree 外部实体，defusedxml）。

### 文档

- **宿主中断恢复经验（实战沉淀，ccmp 大仓审查）**：宿主进程重启或崩溃会静默杀死执行中的批次子代理——无完成通知、无错误落盘，状态文件停留在 planner 初始 `pending`（子代理只在终态写状态文件）。共享 Skill 的 Maven 大仓库「恢复时」章节新增判定与恢复口径：以 `results/` 磁盘状态为准，`batch-XXX.md` 存在且状态为终态才是真实完成；无 `.md` 结果文件的批次从未完成且无半成品污染，可在同一 `RUN_DIR` 按原参数表直接重发（prompt 注明"前次因宿主中断"），无需重新规划。`SKILL.md` 批次错误处理表与 `runtime/contract.md` 失败与降级语义表同步新增对应条目。长跑审查期间提醒用户避免重启宿主。

## 1.7.3 — 对标 OpenCodeReview v1.14.x：需求文件背景、行为变更披露与位置解析统一（2026-11-27）

评估区间 v1.12.8 → v1.14.4（`cf64e70..d4f568f`，176 个提交）。上游原生模式的独立行为分析任务、re-location LLM 任务、宿主插件/CI Action/Viewer 与非核心语言扩容未吸收。

### 新增

- **需求/规格文件背景入口（对标上游 `--background-file`）**：业务背景采集 INTERACT 新增「使用需求/规格文件」选项；选了选项但未带路径时追加一次条件 INTERACT 采集路径（可改用 commit message 或跳过）。文件一律由新脚本 `scripts/core/read-review-background.sh` 读取，不靠模型目测：相对路径先按当前工作目录再按项目根解析；目录与命名管道在打开前拒绝；原始文件上限 1 MiB；规范化（剥 BOM、换行与行尾空白归一）后按码点截断到 8000 字符（行边界截断并追加截断说明）。脚本恒输出 7 行 `BACKGROUND_*` 契约；文件不存在 / 非常规文件 / 超限 / 内容为空 / 读取失败一律 fail-open——回退到既有默认背景并披露 `业务背景文件未读取（…）`，不追问、不阻断审查；读取成功披露 `业务背景来源：{文件名}（需求/规格文件）`。三个审查 agent 的「业务背景使用规则」新增需求编号对照：背景中带编号的验收条目（如 PAY-1）在相关发现中引用对照，无编号不构造。
- **增量变更行定位与旧侧对照（对标上游 comparison-side code access）**：此前 agent 被一刀切禁止 `git diff`，只拿到文件名与 +N/-M 统计，却要区分「本次引入 / 存量」。现在清单与统计仍以注入为准、不得重新推导，但允许并要求按 `review-input.json` 冻结的 `base_ref` / `head_ref` 对 `selected=true` 的变更文件做单文件只读对照，命令固定为安全形态（`--no-ext-diff --no-textconv --no-color`，禁用外部 diff 驱动与文本转换过滤，不执行仓库内配置的外部程序）。增量发现的「问题」末尾用固定措辞标注归属：「（本次变更引入）」（证据行落在变更 hunk 内）或「（存量问题）」；归属不改变定级，存量问题照常输出。
- **增量行为变更披露（对标上游 delegate 模式内联行为影响分析，不引入独立 LLM 任务）**：三个审查 agent 在非 fast 的增量审查中逐文件识别重大行为变更（删除/收窄公开接口或配置项、改默认值、改响应/事件契约、变更幂等/重试语义、改权限或数据可见范围），即使有意为之且无缺陷也必须报告。有意且无缺陷的变更写入报告「🔄 行为变更披露」小节的独立 `行为变更-N` 条目（受影响工作流 / 变更前 → 变更后 / 支撑位置 / 意图判断），不计入 P0-P3/待确认问题计数；疑似缺陷照常输出定级条目并交叉引用。无可披露内容时整节省略；fast 模式不执行（遵守「仅输出 P0」契约）。增量审查固定单 agent 执行，分批合并脚本零改动。
- **SQL 专项清单（第 12 份，对标上游 SQL review rules）**：`references/review-checklists/sql.md` 覆盖破坏性迁移、锁与在线迁移、NULL 语义、连接/过滤正确性、约束完整性、索引与 sargable、动态 SQL 与权限边界、敏感数据落库，每条带「不报」精确性边界（方言不明保持沉默）；`filetype-rule-map.json` 新增 `**/*.sql` 映射；Java collector 伴随白名单纳入 `src/main/resources`、`db/`、`sql/` 目录下的 `.sql`（Flyway/Liquibase 布局），排除 `src/test` 与剪枝目录，白名单外 `.sql` 不进清单。
- **行号无法钉准时降级文件级定位（对标上游 mispositioned findings review-only 口径）**：三个审查 agent 位置规则与自校验流程新增兜底——证据回抽不到且无法唯一外定行号时位置只写 `文件路径`，注明「行号未能钉准」，不得硬造行号；文件级条目照常进入各级别清单。

### 修复与验证

- **修复单 agent 报告位置行静默失效（我方缺陷，v1.6.6 引入）**：`mark-repeat-findings.sh` 与 `export-sarif.sh` 历史上只解析批次清单的「- 文件：」行，单 agent 报告的「**位置**：」行全部漏解析——增量上轮已报标记解析出 0 个可定位块、SARIF 导出无任何行号位置（增量审查恰恰固定单 agent 路径）。修复：位置行提取与锚解析下沉到发现内核 `Findings.pm`。`first_location` 返回位置值与种类（批次清单 = dash，单 agent 报告 = star）并做确定性清理（剥反引号、剥结尾「同类」聚合尾注，非「同类」的内容括注不剥）；`parse_location_anchor` 对 dash 行保持历史严格口径（整体 path:N / path:N-M，merge 去重、重归档、SARIF 的既有行为逐字节不变），对 star 行走宽容口径——行首锚 → 任意位置最左锚 → 路径样开头 token（兼容含空格路径、多锚、反引号包裹、自由括注、配置级「文件 + 配置键」写法），纯说明文字（如无路径的调用链）不留垃圾路径。口径设计依据 59 条冻结模型报告的位置行形态调查（仅 21 条是理想 `path:N`）。三个后处理脚本统一接入；`compare-review-reports.sh` 此前会把变体尾注（`同类仅此一处` 等）误判为新增发现，现已正确匹配为仍存在。`export-sarif.sh` 取「建议」同样只认 `- 建议：`，一并兼容 `**建议**：`，单 agent 结果的 SARIF 消息不再丢失修复建议。回归验证：12 份真实冻结报告导出 11 条结果，全部带正确的 uri 与行号（修复前为 0 条）。
- **增量预扫描中文路径显示**：`prepare-incremental.sh` 三处 git 调用加 `-c core.quotepath=false`，含中文/非 ASCII 文件名不再显示八进制转义（正式清单走 `-z` NUL 协议不受影响）。
- **测试基础设施：phase5 临时仓库隔离全局 git 配置**：部分开发机装有监听 git 事件的异步守护进程（如 trace2 集成的 git-ai），会在提交后往仓库异步写 `refs/notes/ai`，与 `test_phase5_prepare_incremental.sh` 退出时的 `rm -rf` 竞争，偶发「目录非空」清理失败。测试现在以 `GIT_CONFIG_GLOBAL=/dev/null` / `GIT_CONFIG_SYSTEM=/dev/null` 忽略全局与系统配置（git >= 2.32），临时仓库行为完全由测试内局部配置决定；串行 80 连跑零失败。同型隔离随后补齐到全部 8 个会创建临时 git 仓库的测试（phase2 / phase5×2 / phase8 / phase9 与 core 三个），后台并行负载复跑确认「目录非空」竞态根除（残留的并行期 SIGPIPE 属下述通用竞态，串行无影响）。另经排查确认：套件中既有的 `echo | grep -q` 断言写法（35 个文件 282 处）在多进程并发压测下存在 SIGPIPE 偶发（通用 bash/grep 竞态，与本仓库代码无关），串行执行不受影响，本次不改。
- **测试**：新增 `tests/core/test_core_read_review_background.sh`（9 组：用法错误、契约形状、路径解析优先级、规范化、8000/8001 截断边界、确定性、五种不可用状态、非法 UTF-8 降级、写失败）；发现内核单测新增双格式位置提取/锚解析/同轮路径三组；mark-repeat、SARIF、compare 各补单 agent「**位置**：」格式回归用例（SARIF 组覆盖点/区间/反引号/多锚/文件级五形态），compare 新增真实尾注宽容组（16→17 组契约）；filetype 守卫夹具补 `.sql` 可达性与白名单外/测试资源/剪枝目录排除正反例；`test_contract_docs.sh` 新增 v1.7.3 契约块，并显式禁止「行为变更以 P3 条目输出」的旧口径回潮。报告版本与 Java 框架版本同步 5.7 → 5.8。

### 升级与边界

- `VERSION` 与三端 manifest 同步 1.7.3，`validate-plugin-manifests.sh` 校验通过；变更后执行 `/reload-plugins`。
- 行为变更披露只覆盖静态可见的契约级变更，运行态行为（真实流量/环境差异）不在承诺范围；归属标注依据证据行是否落在变更 hunk 内，是启发式口径而非因果证明。SQL 清单只对进入清单的 `.sql` 文件生效，Java 伴随层受 200 上限约束；需求/规格文件只支持本地 `.md`/`.markdown`/`.txt`（UTF-8），不自动加载飞书文档或外部链接。
- 以上新增口径（需求编号对照、行为变更披露、归属标注）均为提示词契约，由文档契约测试守护措辞，未做模型端到端召回率验证。

## 1.7.2 — 离线 OWASP Node/BFF Security 控制与代理身份专项（2026-10-08）

### 新增

- **官方 OWASP 离线基线**：固定 ASVS 5.0.0、Top 10:2025、API Security Top 10:2023 与 Node.js Security Cheat Sheet 快照，随插件分发 manifest、SHA256SUMS 和许可证/来源 NOTICE；审查运行时零网络依赖，上游更新只走显式维护流程。
- **Node Security Control Catalog**：16 条稳定 `CCR-NODE-*` 控制，标准映射以本地快照核验；按冻结输入启用 node-api/node-bff/node-worker profile，词表未命中不提前排除 profile 内控制。攻击面索引仅作导航，不自动定漏洞或严重度。
- **代理与身份专项四控制**：HOSTROUTE 检查固定 TCP/URL 下客户端 Host/authority/SNI 改路由；PROXYCAP 检查服务端 service/Host/path/method 能力和调用者授权；JWTAUTH 检查签名、固定算法、可信密钥、iss/aud、时效与失败拒绝；PROXYTRUST 检查可信对端、真实代理拓扑与 forwarded 安全决策。新四条同时适用独立 Node API 和混合前端 BFF。
- **本地必读规则接线**：Security 前端单 Agent 与分批流程显式注入 `NODE_PROXY_AUTH_RULES_PATH`，启动前校验可读；规则包含证据链、误报边界、重构而非透传的修复方案和授权测试环境负向验证方法。
- **控制覆盖与输出门禁**：每条适用控制逐行入账，五状态和计数确定性校验；校验失败保留本地报告但阻断 SARIF/飞书输出。SARIF 使用稳定控制 ID；分批逐批台账缺口可见，恢复校验冻结 controls/surface/catalog/upstream 哈希。
- **BFF TypeScript server-root 范围**：在既有 JS server-root 基础上按服务端信号收集 TS，排除 `.d.ts`、普通根级工具和构建配置，避免漏掉 src 外的 TypeScript 服务端入口。

### 修复与验证

- 修复报告映射/对账、范围分类与跨批控制覆盖验收问题；surface 对 quoted/member/URI-userinfo 等敏感值统一脱敏，避免导航证据二次泄露。
- 修复评测比对器的本地校验路径、参数安全传递、UTF-8/问题块解析；正式确认与待确认风险分开统计。新对照用例严格校验状态，缺证据不能替代安全通过。
- 测试套件断开单项测试 stdin，避免测试消费文件清单导致套件静默截断；评测结果目录不计入夹具目录。
- 夹具总计 30 个、11 条控制有专门夹具。历史 19-case 模型报告和新增 11-case 独立 Agent 前向报告分别冻结基线并可离线回放；不同模型/不同基线结果不合并成统一召回率。新增验证不宣称完整交互端到端或生产检出率。

### 升级与边界

- `VERSION` 与 Claude Code/Codex/ZCode 版本化 manifest 同步为 1.7.2；Codex Marketplace 继续从 local source 读取版本，不新增重复版本字段。
- 更新已安装的 Marketplace 插件后重新加载或开启新会话，并确认实际加载 1.7.2；不能只重载旧缓存就声称已升级。
- 控制覆盖不代表 OWASP 认证/ASVS 全量合规。Ingress 路由、认证配置、真实代理拓扑等未知事实明确保留外部证据缺失；四个实际 BFF 的审计和业务风险关闭需另外执行。

## 1.7.1 — 前端与 BFF 安全规则补全：Node 注入负面清单与 OWASP Top 10 常规模式对齐

### 新增

- **Node 服务端注入与危险 API 负面清单（node-rules.md，OWASP Top 10:2025 A05 注入对齐）**：补齐 Node/BFF 服务端侧此前零覆盖的高危类别（调研依据：OWASP Node.js Cheat Sheet、Trail of Bits Express 安全规范与 Node 审计机构命中率统计——原型污染约每四次 Node 安全评估命中一次）。七条反模式：① 原型污染——`lodash.merge`/`deepmerge`/自写深合并消化 `req.body`、`JSON.parse` 后未过滤 `__proto__`/`constructor` 键，污染 `Object.prototype` 可改写 `isAdmin`/`role` 绕鉴权、配合模板引擎或 `child_process` 达 RCE（lodash CVE-2019-10744、minimist CVE-2020-7598 同类）；② 命令注入——`exec()`/`execSync()`/`spawn(cmd, {shell:true})` 拼接用户输入即任意命令执行，正解 `execFile()`/无 shell `spawn()` + 参数数组 + `--` 分隔 + 可执行名白名单；③ 路径穿越——`res.sendFile`/`fs` 路径来自请求且 **`path.join()` 不消除 `../`**，必须 `path.resolve()` + 根目录前缀校验 + 固定 `root`；④ SSTI——用户串/模板路径进 `res.render`/模板编译，模板名白名单、数据与模板分离；⑤ HTTP 参数污染（HPP）——express 末值 vs 下游首值语义差与 `req.query` 数组未归一造成校验绕过；⑥ NoSQL 操作符注入——`$gt`/`$ne`/`$regex`/`$where` 恒真条件，查询前键校验或 mongo-sanitize；⑦ 不安全反序列化——`node-serialize` IIFE 载荷即 RCE，不可信数据只用 `JSON.parse` + 形状校验。另在「异步、资源与稳定性」补 ReDoS（嵌套量词正则灾难性回溯冻结事件循环）与事件循环阻塞（处理器内同步 IO、无上限 `JSON.parse`、`express.json` 缺 `limit`）。
- **前端框架维度 6 安全扩写（review-framework.md，前端 2.7）**：新增 CSRF（cookie 会话的 BFF/Node 状态变更端点须 SameSite 或 CSRF token，纯 Bearer 头鉴权须给出无 cookie 会话证据才可豁免——此前 CSRF 仅存在于 security 模式框架的并列项，本次前移后四模式生效）、tabnabbing（`window.open`/`target="_blank"` 缺 `rel="noopener noreferrer"`）、mXSS 与 DOM clobbering（EOL Vue 2 模板编译器 CVE-2024-6783、过期 DOMPurify CVE-2025-26791、`id`/`name` 属性 clobber 全局使 sanitizer 判定失效——须对照 lockfile 核查版本）、Node 注入面条目（交叉引用 node-rules 新清单）、弱算法与不安全随机（OWASP 2025 A04：MD5/SHA-1/DES/3DES、`Math.random()` 生成安全相关值、`rejectUnauthorized: false`——必须给替代 SHA-256+/HMAC/WebCrypto/`crypto.randomBytes`）。fast 模式 P0 级安全定义扩至「命令注入等 RCE 类/任意文件读写路径穿越」；分级规则新增「注入与 RCE 直通定级」：证据闭合的命令注入、原型污染（可达模板引擎/child_process sink）、路径穿越越出根目录必为 P0，不得以「代码质量/健壮性问题」降级。
- **安全事件审计日志缺失（OWASP 2025 A09，维度 9 + node-rules）**：登录成功/失败、权限拒绝（401/403）、敏感数据导出/批量查询、配置与管理操作无审计日志，或日志缺主体标识（user id/租户）无法追责——补齐「缺失方向」检查（既有条目只查日志「泄露方向」的间接泄露）；无法确认日志落在哪一层（前端/BFF/网关）时归待确认并说明假设。security 模式原有 §3.7 覆盖，本次补到常规 standard/deep。
- **框架特化与交叉引用**：react-rules 安全节补 mXSS/DOM clobbering 与 tabnabbing；vue-rules（2.4）补 Vue 2 EOL 模板编译器 XSS（字符串模板 + EOL lockfile 必须给升级/迁移建议）；security 框架 §3.3 注入域交叉引用 node-rules 新清单。node-rules 保持前端 agent 无条件必读、维度 6 四模式全开——新规则对所有前端审查模式生效；不新增 filetype checklist（延续 1.7.0 口径）。至此 OWASP Top 10:2025 十类在代码可见范围内全部有常规规则落点。
- **契约钉死**：`test_contract_docs.sh` 新增 node-rules 注入清单内容断言（小节名/原型污染/child_process/execFile/路径穿越/ReDoS/NoSQL/反序列化/弱算法/审计日志）与前端框架断言（CSRF/tabnabbing/DOM clobbering/交叉引用/直通定级/弱算法/审计日志缺失）；前端框架版本页脚断言 2.5 → 2.7；修复 1.7.0 遗留的”P0 待验证”错误右引号。

### 升级方式

三端插件 manifest 已指向 1.7.1（Claude Code / Codex / ZCode），`validate-plugin-manifests.sh` 校验通过；变更后执行 `/reload-plugins` 生效。

## 1.7.0 — BFF server-root 层、collector locale 修复与中继层负面清单

### 新增

- **BFF server-root 层（前端正式范围扩展）**：老式 BFF 脚手架（express/superagent 时代）的服务端代码位于包根与一级子目录（`app.js`/`controllers/`/`common/`/`core/`/`middleware/`/`application/`），src-only 口径会静默漏掉中继/鉴权/会话等漏洞主体文件（2026-09-18 IMA 前端 BFF SSRF 事件实证：4 个 C 端项目漏洞文件全部在 src 之外）。`collect-source-files.sh` 增加信号门控发现：包级合格 = `package.json` `main`/`scripts.{start,dev}` 入口指向 src 外真实 JS（含 `./bin/www` 无扩展名回退），或包根存在强服务端信号（express/koa/fastify 依赖、`.listen(`、`createServer`、router 动词、`RequestMapping` 大小写变体——覆盖 thinkJS）；收集 = 根级 `.js/.mjs/.cjs`（排除构建/测试配置 basename，含实测补充 `*.webpack.js`/`babel*`/`archive*`）+ 一级非噪声目录全深度弱模块信号文件（排除 `*mock*`/`test*`/`*shell`/`sdk*`/`tpl*`/`static*`/`vite*`/`webpack*` 等）；`.ts` 不入 server 层（现代 TS BFF 位于 src）。上限 `CC_CODE_REVIEWER_SERVER_ROOT_LIMIT`（默认 200，0=禁用），stderr `SERVER_ROOTS_ADDED=N` 披露。**注意：含 BFF 的前端项目 `SOURCE_FILE_COUNT` 会因 server 层并入而增长，属预期口径变化。**
- **scan-project `SERVER_ROOT:formal` 声明**：server 层包根独立登记（companion 的 package.json 不误判）；`COMPONENT:` 行增补 server 一级目录与 `server-root` 聚合；`SOURCE_SCOPE:formal` 增补 server glob；纯 BFF 包根的配置进入 `FORMAL_CONFIG_FILE`。步骤 4 目录选择放宽为「存在于 `COMPONENT:` 行（含 server 目录如 `controllers`）」，`*/src/{目录名}/` 契约保留。
- **BFF 中继层负面清单**：`node-rules.md` 新增 7 条 IMA 事件实证反模式（出口头黑名单半吊子防御、白名单键名但值取自客户端头、body 参数优先于 session 成身份、session 任意字段写入、匿名端点返回 secret 派生值、XHR 头/无密钥 MD5 签名当鉴权、SSRF 缓解绕过变体——目标 host 白名单才是正解）；前端 review-framework 维度 6 SSRF 条目扩写 + 「内网可达性放大定级」（不得因「仅内网」降级）；安全框架 §4.1「不能单独证明已授权」补自定义 XHR/HTTP 请求头。node-rules 由前端 agent 无条件必读，对所有前端审查模式生效。
- **planner 风险优先级对齐**：`app.js`/`server.js`/`boot.js`/`router.js` 与 `controllers` 目录提到文件分批优先级 0（与前端 agent P0 热点清单一致）。

### 修复

- **三端 collector 的 comm locale 缺陷（阻塞级）**：frontend/java/python 三个 collector 用 `LC_ALL=C sort` 排序、裸 `comm` 比较，zh_CN.UTF-8 等非 C locale 环境下 comm 按本地 collation 误判「无序」退出 1，`set -euo pipefail` 放大为脚本终止、输出**空清单**（4 个真实项目实测全部命中，即 security 模式静默失效的直接根因）。修复为 `LC_ALL=C comm`；次级为 `prepare-review-input.sh` / `plan-file-batches.sh`（core+java）三处 `sort` 补 `LC_ALL=C`（跨环境行序与 `-u` 判等确定）。回归测试以 `name-x`/`name` 文件名对构造触发（现有套件 fixture 全 ASCII 小写对 P0 全盲），目标 locale 缺失时 SKIP。
- **测试可移植性**：Findings 测试的 BSD/GNU `stat` 探测顺序（GNU stat 对未知 `-f` 格式不报错导致回退链在 Linux 上失效）；phase11 的 `jq -e` 多文件 `select` 退出码在 jq 1.5 与 1.6+ 不一致（改 `-s` + `any` 聚合）。

### 升级方式

三端插件 manifest 已指向 1.7.0（Claude Code / Codex / ZCode），`validate-plugin-manifests.sh` 校验通过；变更后执行 `/reload-plugins` 生效。

## 1.6.9 — 敏感路径保护、证据脱敏与大 manifest 规划性能修复

### 新增

- **敏感路径强制排除（吸收 OpenCodeReview secret exclude，v1.12.3 #1262/#1279）**：`core/prepare-review-input.sh` 与上游同口径（大小写不敏感、纯路径判定、不看内容）把凭据样路径强制排除出正式审查范围——`.env` 与 `.env.*`（`.env.example` / `.env.sample` / `.env.template` 仅在未命中其他敏感路径规则时豁免）、`.ssh/**` 下任意文件、`id_rsa`/`id_dsa`/`id_ecdsa`/`id_ed25519`、`.netrc`/`_netrc`/`.npmrc`/`.pypirc`/`.dockercfg`，一律 `selected=false, exclude_reason=secret-path` 且优先级最高：source manifest 命中不可恢复（include 不可覆盖）、rename 的 old_path 同样参与判定（密钥文件改名后不得进入范围）；增量 / 全量 / 指定范围三种模式同判，密钥内容从此不再流入 agent 上下文与报告。`tests/core/test_core_prepare_review_input.sh` 新增第 7 组用例（增量逐类排除 + 根目录模板豁免 + `.ssh` 内模板仍强制排除 + 大小写组合 + rename 逃逸 + full 模式 manifest 覆盖优先级）。
- **证据脱敏契约**：三个审查 agent（Java / Frontend / Python）、`references/report-format.md` 证据规则与 Security 框架 §5 统一强制——证据代码、配置片段与建议中不得原样复制密钥/口令/令牌/私钥值（password、secret、token、api key、连接串内嵌凭据等），引用键名与位置、值以 `***` 掩码并描述值形态即可；「疑似硬编码密钥」类发现照常定级输出，不因脱敏省略或降级。报告会上传飞书等协作文档，原样搬运等于二次泄露。Java agent 原示例中明文 `password: admin123` 同步改为掩码示范。
- **git 版本预检（吸收 OpenCodeReview safe git，v1.12.1 #865）**：`core/detect-branches.sh` 预检 `git --version`，低于声明最低支持 2.41 时输出单行 stderr 警告 `WARN_GIT_VERSION=<版本> 低于最低支持版本 2.41…`（fail-open，stdout 契约与退出码不变）；README 前置条件同步「建议 ≥ 2.41」。`tests/test_phase2_git_branches.sh` 用 PATH 版本 shim（仅伪造 `--version`，其余转发真实 git）覆盖新旧两向。

### 修复

- **消除审查输入 O(N²) 热点**：`prepare-review-input.sh` 将 source manifest 建成一次性索引，Git `numstat` / raw blob identity 各只计算一次，并以单 Perl 进程批量统计选中文件换行数；800 文件 × 800 行 manifest 回归用例限制在 60 秒内完成。
- **Maven 大仓目录指标一次性预聚合**：`plan-large-batches.sh` 只扫描一次 `src/main/java`，单进程读取文件并按祖先目录累计 LOC / file_count，写入以规范化目录 SHA-256 寻址的 SDBM 索引；模块/package 查询为 O(1)，不再逐目录重扫完整 manifest 或逐文件 fork `wc`。
- **相对模块路径规范化**：POM 内 `./module` 与仍位于项目根内的 `parent/../sibling` 统一转换为稳定仓库相对物理路径，避免合法 Maven 模块 LOC 归零或错误触发 `NO_MAVEN_MODULES`；越出项目根的选择仍被拒绝。
- **SHA-1 / SHA-256 根提交兼容**：raw diff 固定使用 `--abbrev=64`（SHA-1 自动封顶 40 位），全历史增量审查通过当前仓库对象格式动态计算空 tree OID；`prepare-review-input.sh` 与 `prepare-incremental.sh` 不再硬编码 SHA-1 空树。
- **路径安全批量计数**：共享 `batch_wc_lines_nul` 使用 NUL 记录协议和单进程二进制分块读取，保持 `wc -l` 语义，并覆盖空格、中文、换行符、`total` 文件名和大于 1 MiB 读取边界。

### 升级方式

三端插件 manifest 已指向 1.6.9（`.claude-plugin/plugin.json`、`.claude-plugin/marketplace.json` 两处、`.codex-plugin/plugin.json`、`.zcode-plugin/plugin.json`，与 `VERSION` 单一真相源一致）。Claude Code / Codex / ZCode 用户重新安装或重新加载插件即可。

## 1.6.8 — 对标 OpenCodeReview v1.10.1-v1.11.6：跨轮报告对比、churn 注意力与规则引用加固

### 新增

- **跨轮报告对比（吸收 OpenCodeReview session compare，v1.10.2 #946）**：新增 `scripts/core/compare-review-reports.sh <CURR_REPORT> <PREV_REPORT> [--reviewed-from <coverage>]`。修复-复审闭环里把两份本地 Markdown 报告的发现分为四桶——新增 / 仍存在 / 已修复 / 未复审；身份键 = sha256(文件路径 ␀ 维度标签 ␀ 归一化证据行)，与跨批次去重 / SARIF 指纹同族但行号锚（点 `:N` 与区间 `:N-M`）全剥：优先级升级、标题重写、行号漂移、缩进/± 前缀重排版都不拆散「仍存在」判定（维度变化不算同一问题）；多重集语义 min(N,M)（同键 N 条上轮 × M 条本轮 → min 条仍存在，多出侧归新增/已修复）。`--reviewed-from` 提供本轮已审范围，把上轮发现所在文件不在范围内的情况判为「未复审」而非「已修复」（对照全量报告 vs 差量复审时唯一能给错的答案）：支持 run-manifest.json（coverage_sets.completed + reused，rename old_path 计入）、review-input.json（selected=true）与纯文本清单；缺失/不可读/不可解析 fail-open 降级三桶。stdout 恒 8 行（`COMPARE_REPORT_PATH=` / `COMPARE_CURR_FINDINGS=` / `COMPARE_PREV_FINDINGS=` / `COMPARE_NEW=` / `COMPARE_PERSISTING=` / `COMPARE_RESOLVED=` / `COMPARE_NOT_REVIEWED=` / `COMPARE_COVERAGE_SOURCE=`）；报告末尾幂等追加「## 📊 与上轮报告对比」小节（已存在先移除再重写，重复运行字节稳定；上轮零有效块且原本无小节时报告字节不动）；原子落盘保留权限位；用法/读入错误 exit 1。主 Skill 步骤 4 增量对照选项升级为「对照历史报告（标记 + 对比）」，单 agent 路径在 mark-repeat 之后传 `--reviewed-from "$REVIEW_INPUT_PATH"`，批次路径在合并后传 `--reviewed-from "$RUN_DIR/run-manifest.json"`，`COMPARE_PREV_FINDINGS>0` 时最终汇总追加 `📊 与上轮对比：新增 X / 仍存在 Y / 已修复 Z / 未复审 W（对照 {PREV_REPORT basename}）`；`tests/core/test_core_compare_review_reports.sh` 固化 12 组契约。
- **churn 注意力注入（吸收 OpenCodeReview churn stats，v1.11.0 #1082）**：三个审查 agent（Java / Frontend / Python）的「审查输入清单」说明扩展——清单 items 携带每文件变更规模 `insertions` / `deletions`（+N/-M churn 统计，prepare-review-input.sh 冻结输入时已按 `git diff --numstat` 采集），高 churn 文件优先安排深读（新增行数远超删除行数的文件通常是本次变更重心），证据引用优先取自变更行本身；Java 增量阶段 B 与前端/Python 的优先级排序同步逐文件 churn 口径。

### 变更

- **发现内核提取（`scripts/core/lib/`）——五脚本共享的发现块/指纹实现收敛为单一来源，sha256 回退链统一三级，行为字节级不变**：新增 `scripts/core/lib/CCR/Findings.pm`（发现内核唯一实现：块边界 / 证据归一 norm_line / 维度标签 / 同轮与跨轮两条有意不同的路径口径 / 内容指纹 finding_fingerprint / 报告 IO），`relocate-findings.sh` / `mark-repeat-findings.sh` / `merge-batch-results.sh` / `compare-review-reports.sh` / `export-sarif.sh` 的同名复制实现全部删除并改为 `-I lib -MCCR::Findings=:all` 导入；新增 `scripts/core/lib/common.sh` 统一 sha256 三级回退链（shasum -a 256 → sha256sum → perl Digest::SHA），`prepare-review-input.sh` / `validate-resume-input.sh` / `plan-file-batches.sh` / `languages/java/plan-large-batches.sh` 的本地副本删除改为 source；新增 `tests/core/test_core_lib_findings.sh` 与 `tests/core/test_core_lib_common.sh` 守护模块单元契约。
- **规则引用路径加固（对标 OpenCodeReview rule.json 任意读取修复，v1.11.1 #1100）**：`core/resolve-review-rules.sh` 的文件类型清单映射增加 slug 约束——`checklist` 必须是 `references/review-checklists/` 内的单层 slug，含路径分隔符（`/` 或 `\`）或 `..` 的取值整条忽略（fail-open 跳过该 pattern），被篡改的映射文件永远无法把解析器变成任意文件读取器；`tests/core/test_core_filetype_rule_map.sh` 新增越权 slug 用例（分组缺省、输出回到 absent 基线）。
- 同步 README / AGENTS / CLAUDE / examples / report-format 契约文档：报告格式新增「与上轮报告对比小节」后处理说明（第 7 条），README 特性段新增跨轮对比与 churn 注意力条目，AGENTS/CLAUDE 交互契约新增 Cross-round report compare 与 Churn-aware attention 两条及测试覆盖描述。

### 升级方式

三端插件 manifest 已指向 1.6.8（`.claude-plugin/plugin.json`、`.claude-plugin/marketplace.json` 两处、`.codex-plugin/plugin.json`、`.zcode-plugin/plugin.json`，与 `VERSION` 单一真相源一致）。Claude Code / Codex / ZCode 用户重新加载插件即可（`/reload-plugins` 或对应入口）。

## 1.6.7 — 企业级 Security 专项框架：统一安全契约、证据分级与授权评测

### 新增

- **企业级 Security 专项审查框架**：新增 `references/security/enterprise-security-framework.md`（框架版本 Security 1.0），作为 security 模式跨 Java / 前端 / Python 的权威审查依据。统一安全模型（入口 → 主体/身份 → 凭据/授权证据 → 动作 → 资源/标识 → 归属关系 → 授权决策点 → 防护 → 敏感效果，逐契约六问 + 主动构造反例）；企业级漏洞域以授权/越权为重点（水平越权 BOLA/IDOR、垂直越权 BFLA、跨租户、嵌套资源换绑、批量/间接入口绕过、TOCTOU），并覆盖密码学与 TLS、不受限资源消耗、日志告警与异常安全、配置依赖与 AI 集成，附 OWASP Top 10:2025 + API Security Top 10:2023 + ASVS 5.0.0 基线映射与覆盖缺口披露义务；八步静态取证流程；三态证据模型（静态已证实 / 待确认项 / 运行态已验证）；越权问题最小证据字段（十项）；非破坏性权限矩阵验证契约（未获授权不对生产系统发起攻击）。主 Skill 在 `REVIEW_MODE=security` 时解析并校验 `SECURITY_FRAMEWORK_PATH`，单 agent 与批次参数表注入「企业级 Security 框架路径」；三个审查 agent 必须读取并以其为权威依据，语言框架与语言规则只做维度与实现映射（三语言 review-framework 的 security 段落已加反向指针）；执行计划在 security 模式显示统一框架 / 覆盖重点 / 证据状态三行，模式选择选项描述同步。
- **Security 模式报告附加字段**：`references/report-format.md` 新增「Security 模式问题条目附加字段」——每条安全条目（P0/P1/P2/P3 与待确认项）必填证据状态（三态枚举）；授权/越权类条目必填「主体/资源/决策链」与「未授权路径与防护」（口径与框架越权最小证据字段一致），其余安全条目不涉及主体—资源关系时写明「不适用」、不得编造决策链；`待确认项` 必填最小、非破坏性验证方案。
- **Maven 大仓库 Security 伴随文件清单**：`languages/java/plan-large-batches.sh` 在 `REVIEW_MODE=security` 时额外冻结 `RUN_DIR/security-companion-manifest.txt`（构建描述符、`src/main/resources` 定向配置与 CI/容器白名单，即 collect-source-files 伴随层，与 `src/main/java` 主清单互斥），`plan.json` 与每个批次 json 声明 `security_companion_manifest`（非 security 模式为 null）。批次 agent 将清单内文件作为 Security 证据范围：不计入 Java 覆盖率与行数统计，但允许作为正式安全问题位置——`scan_roots` 边界的唯一例外；`tests/test_phase11_plan_large_batches.sh` 固化 plan/batch 声明一致性。
- **越权语义评测样本**：新增 `tests/evals/authorization-contracts/`——`horizontal-unbound` 漏洞样本与 `owner-bound` 对照样本除 `RecordFlow` 归属绑定外逐字节一致（两样本的 `RecordStore` 接口统一为 `find(key)`，避免 `findOwned(...)` 类命名启发式），并各含 CLI 入口装配（`eval.Main` 读取外部资源键、组装 store/sink、携带已认证主体调用流程），使入口注册与装配由仓库证据闭合、漏洞样本可静态证实。五次运行目标：漏洞样本 ≥4 次命中「静态已证实」高置信越权发现、对照样本 ≤1 次误报——模型质量目标，非确定性测试断言。

### 变更

- **fail-open 定级标准收紧**：认证/鉴权/安全开关路径上的 fail-open 由「按认证绕过定级，仓库内代码链完整即视为生产可达且证据完整（直接 P0）」收紧为「按认证绕过候选定级：代码链闭合只证明静态触发路径与缺少拒绝分支，入口注册、装配与部署/运行配置也由仓库证据闭合时才满足生产可达，否则归入待确认并显式标注 P0 待验证」；运行时触发事件（依赖异常、配置缺失等常规运维事件）仍不构成降级理由，降级仍须反向证明生产不可达。security 框架 §6、三语言 review-framework、三个 agent 的分级规则与 README P0 段落同步落地。
- `runtime/contract.md` 的 `DISPATCH_AGENT` 统一输入补记 Security 框架路径与 Security 大仓库伴随文件清单（如有）；AGENTS.md / CLAUDE.md 分批契约与测试覆盖描述同步伴随清单语义；`tests/test_contract_docs.sh` 新增安全契约断言群——框架章节与不变量（含 fail-open 候选语义、部署证据门槛、OWASP 基线）、SKILL 路径解析 / 参数表注入 / 执行计划行 / 模式选项描述、三 agent 参数名与证据字段、三语言框架反向指针、README 链接与评测样本存在性。

### 升级方式

三端插件 manifest 已指向 1.6.7（`.claude-plugin/plugin.json`、`.claude-plugin/marketplace.json` 两处、`.codex-plugin/plugin.json`、`.zcode-plugin/plugin.json`，与 `VERSION` 单一真相源一致）。Claude Code / Codex / ZCode 用户重新加载插件即可（`/reload-plugins` 或对应入口）。

## 1.6.6 — 对标 OpenCodeReview：增量重复抑制、业务背景与 SARIF 导出

### 新增

- **增量重复抑制（上轮已报标记）**：新增 `scripts/core/mark-repeat-findings.sh <NEW_REPORT> <PREV_REPORT> [iou_threshold]`。复审同一仓库时，命中「同文件路径 + 同维度标签 + 行区间 IoU > 阈值（默认 0.6，env `CC_CODE_REVIEWER_REPEAT_IOU_THRESHOLD` 可覆盖，CLI 优先）」的发现块只在标题末尾追加一次 `（上轮已报）`，不删除任何问题（fail-open）；行区间口径与 relocate-findings / merge 去重一致（`路径:起-止` 显式区间优先，点发现按行号 + 证据展开）。stdout 恒 4 行（`REPEAT_REPORT_PATH=` / `REPEAT_TOTAL_BLOCKS=` / `REPEAT_PREV_BLOCKS=` / `REPEAT_MARKED=`）；零标记运行保持报告字节不变，重复运行幂等；参数/可读性错误 exit 1。主 Skill 在步骤 4 增量分支追加一次可选单选 INTERACT（跳过（默认） / 对照历史报告标记重复，路径经 Other 提供，不存在则按跳过处理），并在单 agent 报告落盘后与批次 merge 报告 `report_title` 校验之后执行标记、展示 4 行计数、`REPEAT_MARKED>0` 时最终汇总追加 `🔁 上轮已报标记：N 条（对照 {PREV_REPORT basename}，IoU>0.6）`。
- **业务背景注入**：三个审查 agent（Java / Frontend / Python）参数表新增 `| 业务背景（可选） | {REVIEW_BACKGROUND 或 未提供} |` 行（≤8000 字符），注入章节新增 `### 业务背景使用规则` 五条（背景只辅助判断意图、不替代代码证据、冲突以代码为准等），增量提交记录处声明「未单独提供业务背景时提交记录即默认来源」，阶段 C 增加背景定向警觉原则（背景提示重点风险域但不扩大/缩小范围）。主 Skill 最终确认步骤新增 `确认执行（附业务背景）` 选项，选中后追加一次单选 INTERACT（使用所审提交的 commit message（仅增量可选） / 跳过背景，Other 可输入自定义文本）；`REVIEW_BACKGROUND` 自定义文本优先、增量未提供时默认注入已收集提交记录、全量未提供为 `未提供`，超 8000 字符截断并在最终汇总披露；单 agent 与批次 prompt 注入表各加一行、注入模板新增 `### 业务背景（可选）` 段。
- **SARIF 导出**：新增 `scripts/core/export-sarif.sh <REPORT_MD> <OUTPUT_SARIF> [--project-name <name>]`，把报告发现块确定性转换为 SARIF v2.1.0 JSON——P0→error / P1→warning / P2/P3/待确认→note；ruleId 取维度标签（缺失为 unknown-dimension）；`partialFingerprints["ccCodeReviewer/v1"]` 与 merge 跨批次去重指纹同公式（sha256(文件路径 ␀ 维度标签 ␀ 归一化证据行)）；无文件行的块 locations 为空但绝不丢发现。stdout 单行 `SARIF_EXPORTED=<abs> RESULTS=<n> RULES=<m>`；用法/IO 错误 exit 1；输出原子落盘且字节级确定。报告保存方式（多选）新增 `SARIF 文件（本地 .sarif，CI 对接）` 选项；选中时本地 Markdown 报告持久化后（批次路径在 merge 报告生成后）执行导出并向用户展示 `SARIF_EXPORTED=` 行；SARIF 仅本地导出，与飞书上传互不影响、不作为飞书上传前置条件。

### 变更

- SKILL.md 交互与注入接线：增量可选上轮对照问题、报告保存方式 SARIF 选项、最终确认背景选项及其条件 INTERACT（均为单选、每问恰好一次）、单 agent 与批次注入表/模板的业务背景行与段落、报告产出后（上轮标记 → SARIF 导出）处理顺序与最终汇总披露行；README / AGENTS.md / CLAUDE.md / report-format / examples 同步契约描述（AGENTS 与 CLAUDE 正文逐行一致）；`tests/test_contract_docs.sh` 新增守卫——SKILL 必须含两个脚本的调用行、`REVIEW_BACKGROUND` 与 8000 上限，report-format 必须含 `（上轮已报）`，README 必须含 `SARIF`，AGENTS/CLAUDE 必须含两个脚本名。

### 升级方式

三端插件 manifest 已指向 1.6.6（`.claude-plugin/plugin.json`、`.claude-plugin/marketplace.json` 两处、`.codex-plugin/plugin.json`、`.zcode-plugin/plugin.json`，与 `VERSION` 单一真相源一致）。Claude Code / Codex / ZCode 用户重新加载插件即可（`/reload-plugins` 或对应入口）。

## 1.6.5 — 对标 OpenCodeReview：定向规则清单与批次可信治理

### 新增

- **文件类型定向规则清单**：新增 `scripts/core/filetype-rule-map.json`（16 条有序 pattern，first-match-wins、大小写不敏感）与 `references/review-checklists/*.md` 共 11 份清单文档（pom、gradle 构建、mapper XML、Spring 配置、日志配置、CI workflow、Dockerfile、OpenAPI/Swagger、npm package.json、Django 核心、Python 依赖）。`core/resolve-review-rules.sh` 解析项目规则时向 review-rules.json 叠加输出 `filetype_checklists` 组——pattern / checklist / doc / files 与清单全文 `content` 内嵌，无命中时整键缺省；映射缺失或零命中一律 fail-open 整体省略。三个 collector 增加伴随文件白名单层：Java 为模块构建描述符 + `src/main/resources` 定向模式 + CI/容器文件（硬上限 200，stderr `COMPANION_FILES_ADDED=N` 披露），前端并入各 package 根 package.json，Python 并入根 requirements*/pyproject.toml，保证 pattern 始终可触达。三个审查 agent 阶段 C 叠加执行命中的清单检查：ignore 冲突以 ignore 为准，无命中不引用。
- **跨批次内容指纹去重**：`core/merge-batch-results.sh` 的 `dedupe_issue_blocks()` 升级为内容指纹口径——身份键 = sha256(文件路径 ␀ 维度标签 ␀ 归一化证据行)。证据行归一与 relocate-findings.sh 同口径（trim → 剥 +/- → trim、空行全弃），路径按原字节保留（不做相对化/小写化），行号与措辞不入键；legacy 整块折叠键仅兜底「无 `- 文件：` 行且无闭合围栏」的块，`fp\0` 与 `legacy\0` 两类键空间隔离绝不互相命中。同一缺陷跨批次的措辞漂移不再重复计数。
- **批次失败归因枚举**：状态 JSON 的 `failed` / `partial` 必填 `"failure_class"` 字段（判不准写 `unknown`，`completed` 禁带），取值为封闭五值枚举 context_exhausted / tool_budget_exhausted / output_truncated / cancelled / unknown，禁止发明其他值。merge 侧解析次序为显式值恒优先（枚举外视为未填写）→ 缺失走确定性中文关键词回退（上下文|context→context_exhausted；工具|轮次|tool→tool_budget_exhausted；中断|截断|truncat→output_truncated；取消|cancel|interrupt|ctrl→cancelled）→ 其余落 `unknown`，错误文本为空同样归 `unknown`。
- **失败归因统计与重试提示**：`summary.json` 在 finding_count 后新增 `dedup` 去重统计对象（`input_findings` / `merged_duplicates` / `output_findings`，N=0 时整对象省略）并在覆盖说明区追加「跨批次去重」披露行；failed_batches 组后新增 `"failed_by_class"` 五键含零归因对象（零失败时整体省略，计数和恒等于 failed_batches）；run-manifest 的 failed/partial 条目写入解析后的枚举值；批次状态总览错误列展示为 `[短标签] 原error`；`core/show-batch-status.sh` footer 输出「失败归因」归因行与三类重试提示（工具预算耗尽/输出中断可原样重试，上下文耗尽建议拆批缩小范围，已取消先人工确认）——归因展示只采信显式声明、不做文本猜测。
- **续跑准入门禁**：两个分批 planner 写 plan.json 时记录 `rules_snapshot_sha256`（review-rules.json 字节哈希，shasum -a 256 → sha256sum → perl Digest::SHA 回退链）；新增 `scripts/core/validate-resume-input.sh <RUN_DIR> <PROJECT_DIR> [--rules]` 恢复门禁——exit 0 输出单行 `GATE_OK=<run_id>` 放行；exit 2 INPUT_CHANGED（快照哈希不符/冻结输入缺失/review_input_path 越出 RUN_DIR/plan 缺 review_input_sha256 一律 fail-closed）、exit 3 RULES_CHANGED（仅 --rules 校验；legacy 计划缺快照字段 = 固定串 'legacy run lacks rules snapshot' 且同样 fail-closed）、exit 4 FROZEN_INPUT_MISSING、exit 1 用法错误；非零时 stderr 含机器可 grep 的 `ERROR_<REASON>` 行与中文建议行。主 Skill 恢复流程强制带 --rules 接线：非零不得列出任何可调度批次，必须由用户确认重新规划并新建 RUN_DIR。

### 变更

- 三个审查 agent（Java / Frontend / Python）阶段 C 统一接线：新增「文件类型专项清单叠加（强制）」段——清单是聚焦透镜而非替代框架，不得借清单跳过常规维度、不得套用到未命中的文件；状态写入约定加入「中断归因枚举」表。SKILL.md 批次注入表披露 `filetype_checklists` 映射与 content 内嵌，合并步骤跨批去重说明同步为指纹口径，恢复流程接线准入门禁；契约测试钉住枚举封闭性、`failed_by_class` 稳态、`rules_snapshot_sha256` 落盘、门禁脚本存在性与 `filetype_checklists` 输出。

### 升级方式

三端插件 manifest 已指向 1.6.5。Claude Code / Codex / ZCode 用户重新加载插件即可（`/reload-plugins` 或对应入口）。

## 1.6.4 — 吸收 OpenCodeReview v1.10.0 第一梯队特性

### 新增

- **跨文件重归档**：新增 `scripts/core/relocate-findings.sh`。发现声明的文件与证据代码实际所在文件不一致时，先在声明文件内校正行号漂移；声明文件内找不到证据时，在 manifest 圈定的审查范围内逐行精确匹配，唯一命中才把位置（文件+行号）整体迁移到真实文件；0 处或多处命中保持原状（fail-open，绝不猜测）。`core/merge-batch-results.sh` 在去重前对纳入批次自动挂接该脚本（fail-open），`summary.json` 新增 `relocation` 对象，合并报告覆盖说明输出跨文件重归档统计行。
- **partial 部分完成批次**：批次状态枚举扩展为 5 值（pending/running/completed/failed/partial）。批次 agent 中途无法继续但已产出至少一条正式发现时，写入结果文件并把状态记为 `partial`（含 `finding_count` 与中断原因）；零产出才记 `failed`。`partial` 批次保持可调度、可整批重跑；合并时其已产出发现纳入正式结论（标注「部分完成已纳入」），覆盖统计保守不计，报告保持 `[阶段性]`，`summary.json` 新增 `partial_batches` / `partial_batch_ids`。
- **语义分组亲和分批**：`core/plan-file-batches.sh` 支持环境变量 `CC_CODE_REVIEWER_SEMANTIC_GROUPS_FILE`（TSV `<group_key>\t<file_path>`，仓库相对或绝对路径），分组单元按组亲和装箱（组优先于普通 FFD 顺序，预算硬限制优先）；清单缺失、不可读或零命中时整体退化为未启用（fail-open）。`plan.json` 披露 `semantic_grouping_enabled` / `semantic_groups_path`，batch json 在启用时输出 `semantic_group_ids`；Java 适配层透传同一环境变量。
- **增量审查语义分组清单**：主 Skill 在增量审查输入冻结后，仅依据 review-input 元数据（路径、增删行数、模块/目录、扩展名）自动生成语义分组清单（同模块同功能、接口+实现+调用点、测试+被测、i18n/配置变体、rename 对应物），写入 `$RUN_DIR/semantic-groups.tsv`：单 agent 增量路径作为「语义分组清单（可选，仅增量审查时提供）」注入子 agent，文件级分批路径导出给分批器做组亲和。不确定就不分组，单文件或 ≤3 个变更文件跳过，分组不改变审查范围。
- **组内次要文件覆盖义务**：三个审查 agent 新增逐文件覆盖义务（强制），批次结果模板以 `## 覆盖情况` 章节披露已审文件 N/M 与逐文件跳过原因；中途按 partial 结束时也必须如实标注未完整覆盖，次要文件不再可能被静默跳过。

### 变更

- **Agent 自校验升级为三层**：发现清单自校验在行号回抽（RE_LOCATION）与证伪过滤（REVIEW_FILTER）之外新增跨文件重归档层级（SELF_REFILED_COUNT）；披露行统一为 `自校验：行号修正 N 处、跨文件重归档 K 处、证伪移除 M 条（误报清道夫）`。
- **批次恢复与调度语义**：恢复未完成 `RUN_DIR` 时 `partial` 批次与 `pending` / `failed` 一样可调度（整批重跑）；`CURRENT_RUN_BATCH_LIMIT` 的候选批次集合同步包含 `partial`；`core/show-batch-status.sh` 将 `partial` 展示为可执行状态。
- **架构总览图去版本号**：架构总览主图固定为 `docs/assets/architecture-overview.png`（内容已含跨文件重归档 / partial 状态 / 语义分组亲和），HTML 源文件随仓库维护、改源码即可重渲染，不再随版本复制带水印的副本；README 引用同步切换，契约测试锁定无版本号引用并禁止回引 `architecture-overview-v*` 历史副本（v1.6.0/v1.6.2/v1.6.3/v1.6.4 等旧图全部清理）。

### 升级方式

三端插件已指向 1.6.4。Claude Code / Codex / ZCode 用户重新加载插件即可（`/reload-plugins` 或对应入口）。

## 1.6.3 — 安全设计不变量审查

### 变更

- **安全模式识别从词表升级为语义不变量推理**：Java、前端和 Python Agent 不再通过预置类名、方法名或字段名清单定义跨文件安全风险。安全维度启用时，大模型基于代码真实行为识别受保护动作、授权证据、完整状态空间、逐状态控制流和边界传播，并主动寻找“未获得明确授权证据仍到达受保护动作”的反例路径。Java Default Deny / Fail-Closed 的 S1–S4 同步改为明确授权、状态完备、逐状态结果和编排默认行为四项设计不变量。
- **单 Agent 复用结构化 review units**：新增 `core/prepare-review-context.sh`，从不可变 `REVIEW_INPUT_PATH` 的 `selected=true` 文件生成 import/直接依赖关联单元并注入三类 Agent。脚本只组织上下文，不识别安全语义、不生成候选问题；分批路径复用相同关联数据，正式范围仍由冻结输入或批次边界决定。
- **回归门禁**：新增中性命名的结构关联测试和提示词契约，防止 Default Deny 识别重新退化为方法名词表。

## 1.6.2 — 跨文件风险信号机制（三语言）+ 分批门槛统一 1M + 大仓分支检测修复

### 变更

- **跨文件风险信号机制三语言统一 + Python 越权检查点补缺**：把上版"default-deny 专用信号"泛化为通用「跨文件风险信号」（A 关卡/判定函数、B 归属/权限语义、C 外部输入达 sink、D 序列化/字符串化边界），Java/前端/Python 三个 agent 统一落地——阶段 C 命中信号即激活安全维度（不依赖文件类型/类名），阶段 D 命中 A/B 强制跨文件追踪、C/D 追溯后定级且不得直接丢弃。修复 OWASP A01 服务端越权/IDOR/多租户在 Python 框架的**完全缺失**（补 dim6 检查点 + Phase D 越权 grep）；Java/前端/Python 多处检查点去名词化（SSRF 去客户端 API 名绑定、敏感字段去固定字段名清单、认证爆破去 URL 关键词、业务竞态去场景列举、XSS 补间接 sink、env 泄露去前缀绑定、反序列化补 shelve/jsonpickle/dill）；三语言补间接信息泄露（`toString`/`__str__`/序列化边界）。框架版本：Java 5.7、前端 2.5、Python 1.1。
- **Java default-deny 检测改为语义信号驱动（维度 5.8）**：将 default-deny / fail-open 的识别从「按类名（`*Filter`/`*Security`）识别鉴权中间件」重构为「按代码语义信号识别」。新增 S1–S4 四个与命名无关的代码信号（准入判定函数 / null→放行 / 语义重载 / 编排无兜底），命中即激活检查。修复名为 Service/Strategy/Handler 的鉴权链节点 fail-open 漏检（如 `RouteDealServiceImpl` 这类实现鉴权编排接口、却以 Service 命名的类）。`agents/cc-code-reviewer.md` 阶段 C 新增「语义信号维度升级」规则、阶段 D 新增 S3/S4 命中时强制跨文件追踪，打破「单文件内看不出问题→不追踪→永远拿不到跨文件证据」的死循环。审查框架版本 5.5 → 5.7。
- **自动分批门槛提升到 100 万估算 token**：所有存量审查仅在 `estimated_tokens > 1000000` 时开启 batch；等于 100 万仍走单 agent。Maven 多模块不再使用 `REVIEW_LINE_COUNT >= 120000` 作为独立触发条件。文件级 planner 的单批输入预算仍保持 `500000`，与自动触发阈值分离。
- **大仓分支检测 SIGPIPE 修复**：`scripts/core/detect-branches.sh` 不再用 `git for-each-ref | head -5`——大仓分支输出超过管道缓冲（64KB）时，`head` 提前关闭管道会让 git 收到 SIGPIPE(141)，在 `set -e` 下导致检测脚本异常退出（Linux 大仓复现）。改用 `--count=5` 在 git 层面限量，并对 `branch --show-current` 加 `|| true` 兜底分离头指针/老版本 git 的非 0 退出。`tests/test_phase2_git_branches.sh` 补充 >5 分支的回归测试。

### 修复

- **架构图水印修正**：v1.6.1/v1.6.2 的架构总览图此前直接复制 v1.6.0 图，图内标题水印仍为「v1.6.0」。已将 `architecture-overview-v1.6.2.png` 标题水印修正为 v1.6.2，并清理仓库中无引用的历史架构图副本（v1.4.0/v1.5.0/v1.6.1）。
- **报告版本同步**：`references/report-format.md` 报告版本同步 Java 框架版本 5.5 → 5.7，并新增契约测试锚定「报告版本必须与 Java 框架版本同步」，防止再次脱钩。
- **前端间接泄露检查点补缺**：前端框架维度 9 补显式「间接泄露」检查点（`console.log`/`console.error` 生产未剥离、Sentry `extra`/`contexts` 整对象上报、埋点 payload 携带含 token 的 URL query 或整页 state），对齐 Java 5.3 与 Python 维度 10 的既有模式，为 agent 信号 D 提供显式落点。前端框架版本 2.4 → 2.5。
- **补齐 MIT LICENSE 文件**：三端 manifest 与 README License 段均已声明 MIT，但仓库根目录缺少 LICENSE 文件，补齐标准 MIT 文本并新增契约测试锁定「LICENSE 存在且 manifest 声明 MIT」。

### 升级方式

三端插件已指向 1.6.3。Claude Code / Codex / ZCode 用户重新加载插件即可（`/reload-plugins` 或对应入口）。

## 1.6.1 — Java 外网漏洞审查补强 + 小仓跳过分批

### 新增

- **Java 安全审查维度补强（维度 5）**：针对外网应用高频漏洞新增专项检查与分级边界，确保外网可达的高危漏洞能被扫出并定级为 P0。
  - **5.8 外网暴露面与常见 Web 漏洞**：新增子维度，覆盖 8 项外网高频漏洞——XSS（服务端拼接）、CSRF、开放重定向、CORS 配置错误、HTTP 安全响应头、认证爆破与用户枚举、**Default Deny / Fail-Closed（默认拒绝）**、业务逻辑竞态（安全视角）。
  - **5.3 数据保护脱敏分层**：强化「数据保护与敏感信息」子维度，新增 FII（First-Party Identifiable Information）分层脱敏要求，覆盖存储脱敏、传输脱敏、日志脱敏、第三方外传脱敏四层，要求 DTO 序列化用统一序列化器而非逐处手写。
  - **安全问题分级边界**：新增五段式分级（P0/P1/P2/P3/待确认），明确外网可达且证据完整的 RCE（反序列化、命令注入、SSRF 打云元数据）、认证绕过、水平越权、SQL 注入、存储型 XSS = P0；内网可达或需前置条件 = P1。同步到 `agents/cc-code-reviewer.md`，对齐性能分级边界的双份模式。
  - **契约测试加固**：`tests/test_contract_docs.sh` 新增 5 条断言，保护「安全问题分级边界」及其分级条目，对称于性能分级边界的契约保护。
- **Maven 多模块小仓库跳过分批**：新增 `scripts/core/decide-batch-mode.sh`，在步骤 4 确认 `REVIEW_SCOPE` 后按当前范围重算规模。只有 `estimated_tokens > 500000` 或 `REVIEW_LINE_COUNT >= 120000` 时才进入步骤 4B 选择分批策略；几千行的小型多模块仓库直接使用单 agent，不再强制分批。
  - 交互状态机新增 `current_scope_sizing` 状态（`runtime/contract.md`），位于 `review_scope` 之后、`optional_batch_strategy` 之前。
  - `STOCK_REVIEW_STRATEGY` 默认为 `single-agent`，只有当前范围达到大仓门槛后步骤 4B 才可能设为 `module-sequential` 或 `ai-planned`。
  - 全量审查必须显示「全部模块」，不得显示「所选模块」。

### 修复

- 修正 FastAPI CORS 规则表述：`allow_origins=["*"]` + `allow_credentials=True` 会被浏览器拒绝 credentialed CORS，通常属于配置/功能错误；真正的安全风险是反射任意 Origin 或过宽 Origin 白名单同时允许 credentials。
- 架构图引用更新为 `architecture-overview-v1.6.0.png`。

### 变更

- **交互状态机顺序调整**：`model_profile` 后移至 `current_scope_sizing` 与 `optional_batch_strategy` 之后、`optional_batch_count` 之前——模型选择必须在分批判定之后，但小仓跳过 4B 时模型仍先于批次规划。
- **Java 审查框架版本**：`references/languages/java/review-framework.md` 5.4 → 5.5；`references/report-format.md` 报告版本同步 5.4 → 5.5。

### 升级方式

三端插件已指向 1.6.1。Claude Code / Codex / ZCode 用户重新加载插件即可（`/reload-plugins` 或对应入口）。

## 1.6.0 — 吸收 OpenCodeReview 精华

### 新增

- **发现清单自校验（反思两阶段）**：三个审查 agent（Java / Frontend / Python）在生成报告前，新增"第四步：发现清单自校验"，吸收阿里 OpenCodeReview 的 RE_LOCATION + REVIEW_FILTER 思想：
  - **行号回抽校验**：对带具体 `file:line` 的发现，用 Read 工具回抽 ±3 行验证证据代码真实存在；行号漂移则修正，证据缺失则降级为待确认项（不直接删除）。
  - **证伪式过滤**：对每条发现执行"只证伪、不证实"复核——只有当可见代码证据直接构成反证时才移除，凡需 diff 外信息才能判定的评论一律放行。遵循"宁可放过，不可错杀"原则。
  - **fail-open 哲学**：自校验失败的问题保留原状，自校验只会让结果变好或不变，绝不会让结果变没。
- **Maven 大仓依赖图亲和分批**：`plan-large-batches.sh` 启用此前已采集但未参与装箱的 `module_dependency_edges`。有依赖边的模块在装箱时 cost 容差放宽 15%（等价约 ×0.87 折扣），LOC 硬上限不变且 cost 始终钳制在 `HARD_MAX_BATCH_COST=325000` 内。batch.json 的 `affinity_edges` 不再写死空数组，改为输出批次内实际命中的依赖边；plan.json 新增 `affinity_enabled: true` 标记。
- **不可变审查协议**：新增 `prepare-review-input.sh` 与 `review-input.json`，冻结 Git 基准、selected/excluded 文件、变更类型、选中文件/行数统计和内容指纹；单 Agent 展示规模与正式范围使用同一冻结输入，文件级与 Maven 大仓批次也将其写入 `RUN_DIR`。合并新增 `run-manifest.json`，从计划文件和终态结果生成逐文件 completed / failed / leftover 覆盖账本，不从 Markdown 反推。
- **项目级审查规则**：新增 `.cc-code-reviewer/review-rules.yml` 与确定性解析器。规则只为路径增加检查重点，绝不等同 ignore、绝不隐藏发现或改变严重级别门槛。
- **保守关联文件单元**：文件级分批新增 `review-units.json`，只把直接相对 import、Python 同包 import、无歧义 Java class import 保持在同一批；无法可靠识别时保持单文件单元。
- **Java 单 Agent 正式源码清单**：新增 `languages/java/collect-source-files.sh`，使小仓/指定模块存量审查也能在启动前冻结 `src/main/java` 文件边界；Java / Frontend / Python 的单 Agent 路径统一注入 `REVIEW_INPUT_PATH` 和基于 selected 文件解析的 `REVIEW_RULES_RESOLVED_PATH`。
- **默认源码排除口径对齐**：Java / Frontend / Python 的正式源码清单默认排除 `__snapshots__`、`testdata`、`fixtures` 与常见生成文件；Java 规划统计与 manifest 使用同一过滤口径，避免分母和实际审查范围漂移。
- **覆盖契约增强**：`run-manifest.json` 保留兼容的逐文件 `coverage`，覆盖路径统一为仓库相对路径；`item_id` 基于规范化仓库身份、语言和相对路径生成，在不同 clone/workspace 以及等价 HTTPS/SSH remote 下保持一致，并新增 `coverage_sets`（selected/completed/reused/failed/waived/leftover）、typed failure class、`terminal_state`、输入模式和覆盖比例。

### 修复

- 修复前端 `../shared/...` 及 Python 多级相对 import 未进入同一保守审查单元的问题；解析时对真实候选文件执行规范化，不再依赖保留 `..` 的文本路径。
- 修复旧示例仍使用 100k token 阈值、模型选择晚于批次/并发选择，以及 README 前端维度仍写 11 项的文档漂移。

### 变更

- **Agent 流程重编号为连续七步制**：原"第一步→第二步→第二步之后→第三步→第三步之后→第四步"重编为"第一步→第七步"连续编号，消除"第X步之后"半正式表述。新映射：ignore（原第二步之后）→第三步，生成报告（原第三步）→第五步，持久化（原第三步之后）→第六步，最终汇总（原第四步）→第七步，反思自校验插入为第四步。
- **跨文件引用同步**：`references/report-format.md` 中"第三步（生成审查报告）"更新为"第五步"。

### 不在本轮范围

- 不新增独立反思脚本或独立 LLM 调用（反思嵌入同一 agent 同一上下文）。
- 不接入 CI/PR/MR webhook 或多 SCM 自动触发；当前仍由显式 Skill 调用启动审查。

## 1.5.0 — 三端 Agent 插件兼容

### 新增

- **三平台分发**：同一 Git 仓库现可被 Claude Code、Codex CLI/Desktop 和 ZCode 安装。新增 `.codex-plugin/plugin.json`、`.zcode-plugin/plugin.json`、`.agents/plugins/marketplace.json` 原生清单；版本由 `VERSION` 单一真相源驱动。
- **运行时适配层（`runtime/`）**：新增平台无关契约 `runtime/contract.md` 与三端适配器 `runtime/claude-code.md` / `runtime/codex.md` / `runtime/zcode.md`，定义 `PLUGIN_ROOT`、人工确认状态机、模型档位和子 Agent 调度的跨平台映射。
- **清单校验脚本**：新增 `scripts/core/validate-plugin-manifests.sh`，校验三端清单名称、版本、repository 和 code-fix 关键字一致性。
- **三端兼容契约测试套件（`tests/runtime/`）**：9 个新测试覆盖发布基线、清单契约、Skill 元数据、PLUGIN_ROOT 契约、跨平台交互、模型档位、Agent 调度、能力发现和分发门禁。

### 变更

- **插件根目录中立化**：活跃 Skill 中 `${CLAUDE_PLUGIN_ROOT}` 替换为平台无关 `${PLUGIN_ROOT}`；三端统一从根 Skill 资源位置推导并校验插件根目录。
- **Skill 元数据补齐**：三个 Skill 增加稳定 `name` 字段（`cc-code-reviewer` / `cc-code-ignore` / `cc-code-fixer`）。
- **Agent 模型去绑定**：三个共享 Agent Prompt 移除 `model: sonnet` 硬编码，改为平台无关 `MODEL_PROFILE` 档位（`inherit` / `economy` / `balanced` / `maximum`）。
- **跨平台人工确认**：三个 Skill 声明平台无关交互契约；`INTERACT` 由各 runtime adapter 映射，Codex / ZCode 执行等价逐步确认状态机。
- **Codex 官方 schema 对齐**：`.codex-plugin/plugin.json` 显式声明 `skills: "./skills/"`、完整 interface 和 default prompts；Git Marketplace 条目补齐 source、policy 与 category。
- **ZCode 原生 schema 对齐**：`.zcode-plugin/plugin.json` 使用官方优先 manifest 与 `skills: "skills"`；1.5.0 不依赖仅记录但不执行的 `agents` manifest 字段。
- **能力发现中立化**：`detect-lark-plugin.sh` 与 `detect-superpowers.sh` 的 Skill 搜索根覆盖 `.claude` / `.agents` / `.codex` / `.zcode` 四端。
- **文档更新**：README 首屏改为"三平台代码审查与修复插件"，分别提供三端安装、更新和卸载说明；AGENTS.md / CLAUDE.md 同步三端架构与执行契约。

### 已知限制

- **Codex IDE Extension**：插件安装不在 1.5.0 承诺范围，当前以 CLI/Desktop 为正式支持面。
- **ZCode 插件 Beta**：插件体系仍为 Beta，Git 自定义 Marketplace 是 1.5.0 的正式分发路径。
- 不新增 Windows 支持。

### 升级方式

- Claude Code：`claude plugin update cc-code-reviewer@cc-code-reviewer`
- Codex：重新 `codex plugin add cc-code-reviewer@cc-code-reviewer`
- ZCode：Settings → Plugins 刷新 Marketplace 并更新

---

## 1.4.3 及更早

参见 Git 历史。
