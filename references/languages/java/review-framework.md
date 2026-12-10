# Java 代码审查框架

本手册定义了 Java 企业级代码审查的 15 个关键维度，各模式的启用范围以"审查模式定义"章节为准。

---

## 横切关注点处理原则

部分主题会在多个审查维度中出现，例如异常处理、SQL、日志、安全配置、幂等性等。这不是重复定义，而是同一技术点在不同风险语境下的不同表现。

审查时应按维度语义分别判断：
- **正确性**：是否导致业务结果错误
- **资源管理**：是否导致资源泄露或不可恢复状态
- **架构**：是否破坏统一治理和边界设计
- **安全**：是否造成攻击面或敏感信息暴露
- **可观测性**：是否影响定位、追踪和告警

同一代码片段如果同时触发多个风险，可以合并为一条问题，但必须在"所属维度"中标注多个维度。

---

## 技术栈识别与维度启用规则

预扫描阶段应优先根据 Maven `pom.xml` 或 Gradle `build.gradle` / `build.gradle.kts` 依赖识别项目技术栈，并输出 `TECH_STACK:{技术栈}|dependency:{命中依赖}|dimensions:{建议维度}|rules:{专项规则}`。子 agent 必须使用该结果决定专项审查规则，避免对未使用的技术做无关审查。

**启用原则**：
- 依赖识别结果只决定"哪些专项规则适用"，不能突破当前审查模式的覆盖矩阵
- 如果检测到 MyBatis / MyBatis Plus，仅启用 MyBatis 相关数据访问审查，不套用 JPA 专项规则
- 如果检测到 JPA / Hibernate，仅启用 JPA/Hibernate 相关数据访问审查，不套用 MyBatis XML / Wrapper 规则
- 如果同一项目同时检测到多种数据访问技术，应分别启用对应专项规则，并在问题中标注具体技术栈
- 未检测到某项技术栈时，不审查该技术的专项问题；仅保留通用 Java、通用数据库、安全和架构层面的判断

| 技术栈 | 依赖指纹示例 | 建议启用维度 | 专项规则 |
|-------|-------------------|-------------|----------|
| Spring MVC | `spring-boot-starter-web`, `spring-webmvc` | 1, 3, 5, 8, 15 | Controller/API、输入校验、错误响应、REST 规范 |
| WebFlux / Reactor | `spring-boot-starter-webflux`, `reactor-core` | 1, 3, 5, 6, 7, 8, 15 | 响应式链路、阻塞调用、超时、资源释放 |
| MyBatis | `mybatis-spring-boot-starter`, `mybatis-*` | 4, 5, 6 | Mapper/XML、参数绑定、动态 SQL、分页、结果映射 |
| MyBatis Plus | `mybatis-plus-*` | 4, 5, 6 | Wrapper、分页插件、批量操作、逻辑删除 |
| JPA / Hibernate | `spring-boot-starter-data-jpa`, `hibernate-core`, `jakarta.persistence-api` | 4, 5, 6 | Repository、实体映射、懒加载、N+1、事务边界、批量写入 |
| Redis / Cache | `spring-boot-starter-data-redis`, `spring-cache`, `redisson`, `jedis`, `lettuce-core` | 6, 7, 12, 14 | 缓存风险、一致性、Redis Key、连接池、分布式锁 |
| Kafka / RabbitMQ / RocketMQ | `spring-kafka`, `spring-boot-starter-amqp`, `rocketmq-*` | 12, 13 | 消息可靠性、消费幂等、顺序性、重试、死信 |
| OpenFeign / Dubbo | `spring-cloud-starter-openfeign`, `feign-core`, `dubbo-*` | 6, 8, 12 | 服务间调用、超时、重试、降级、鉴权透传、日志脱敏 |
| Spring Security / Shiro / JWT | `spring-boot-starter-security`, `shiro-*`, `jjwt`, `java-jwt` | 3, 5, 8, 15 | 认证授权、对象级越权、会话、CSRF、JWT 安全 |
| Validation | `spring-boot-starter-validation`, `hibernate-validator` | 1, 3, 5, 15 | Bean Validation、输入边界、API 参数校验 |
| Actuator | `spring-boot-starter-actuator` | 3, 5, 8 | 管理端暴露、健康检查、指标、敏感端点 |
| Seata | `seata-*` | 4, 12 | 分布式事务、回滚边界、幂等、补偿机制 |
| Resilience4j / Sentinel | `resilience4j-*`, `sentinel-*` | 6, 8, 12 | 熔断、限流、降级、异常兜底 |
| Spring Cloud Gateway | `spring-cloud-starter-gateway`, `spring-cloud-gateway-*` | 3, 5, 8, 12, 15 | 网关路由、过滤器、鉴权透传、CORS、限流、错误响应 |
| Nacos / Apollo Config | `spring-cloud-starter-alibaba-nacos-config`, `nacos-client`, `apollo-client` | 3, 5, 8, 12 | 配置中心命名空间、动态配置、密钥外置、配置刷新、降级 |
| OAuth2 / OIDC | `spring-boot-starter-oauth2-resource-server`, `spring-security-oauth2-*` | 3, 5, 8, 15 | Token 校验、issuer/audience、scope 权限、资源服务器、错误信息 |
| Elasticsearch | `spring-data-elasticsearch`, `elasticsearch-java`, `elasticsearch-rest-client` | 4, 5, 6, 8 | 查询拼接、深分页、索引映射、超时、敏感字段 |
| MongoDB | `spring-boot-starter-data-mongodb`, `mongodb-driver-*`, `spring-data-mongodb` | 4, 5, 6 | 文档查询、索引、分页、NoSQL 注入、连接池 |
| Scheduler | `quartz`, `xxl-job-core`, `elastic-job-*` | 1, 6, 7, 8, 12 | 定时任务并发、错过触发、幂等、分布式锁、重试、告警 |
| Flyway / Liquibase | `flyway-core`, `liquibase-core` | 4, 10, 11 | 数据库迁移顺序、回滚策略、破坏性 DDL、环境一致性 |
| MapStruct | `mapstruct` | 1, 2, 10 | DTO/Entity 映射遗漏、默认值、枚举映射、敏感字段透传 |
| Jackson / Fastjson / Gson | `jackson-databind`, `fastjson`, `fastjson2`, `gson` | 1, 5, 15 | 反序列化安全、未知字段、日期格式、精度、响应字段暴露 |
| Docker | `Dockerfile`, `docker-compose.yml` | 3, 5, 7, 8, 12 | 基础镜像、运行用户、密钥注入、资源限制、健康检查、优雅停机 |
| Kubernetes | `k8s/*.yaml`, `kubernetes/*.yaml`, 含 `apiVersion/kind` 的 YAML | 3, 5, 7, 8, 12 | 探针、resources、Secret/ConfigMap、滚动发布、服务暴露 |
| Virtual Threads / Java 21+ | `spring-boot-starter` 3.2+, `spring.threads.virtual.enabled`, `Thread.ofVirtual`, `StructuredTaskScope` | 6, 7 | 虚拟线程 Pinning、ThreadLocal 膨胀、资源失配、结构化并发、CompletableFuture 反模式 |
| Micrometer / OpenTelemetry | `micrometer-tracing-*`, `micrometer-registry-*`, `opentelemetry-*`, `spring-cloud-sleuth` | 8 | Trace 传播、采样、OTLP 导出、Span 命名、指标基数 |
| Spring AI / LangChain4j | `spring-ai-*`, `langchain4j-*`, `openai-java`, `simple-openai` | 5, 8 | Prompt 注入、敏感数据外泄、超时降级、Token 限流、工具调用安全、RAG 越权 |

Gradle 项目使用同一套依赖指纹，支持常见 Groovy/Kotlin DSL 依赖声明，例如 `implementation 'group:artifact:version'`、`implementation("group:artifact:version")`、`api(...)`、`compileOnly(...)`、`runtimeOnly(...)`、`testImplementation(...)`。

---

## 1. 正确性审查

- **Bug 识别**：是否存在明显的逻辑错误
- **NPE 风险**：空指针异常风险点
- **边界条件**：是否正确处理空值、空集合、极值等边界情况
- **异常处理**：异常捕获是否合理，是否有吞异常的情况
- **并发正确性**：是否存在共享可变状态导致的竞态条件、丢失更新、check-then-act 等逻辑 Bug
- **现代 Java 特性误用**：record 作 DTO 反序列化时 `@JsonProperty` 遗漏导致字段静默 null；sealed 接口 + switch 模式匹配缺 default 导致新增子类静默漏处理；`var` 滥用复杂泛型影响可读性

---

## 2. 代码质量审查

- **单一职责**：类和方法是否职责单一
- **DRY 原则**：是否存在重复代码
- **方法复杂度**：方法是否过长或过于复杂
- **命名规范**：类名、方法名、变量名是否清晰表达意图
- **代码异味**：识别重复代码、长方法、上帝类、魔法数字/字符串
- **现代 Java 特性迁移**：新代码是否优先用 record 替代 Lombok `@Data` 值对象；`@Data` 是否误用于 JPA 实体（Lombok 生成的 `equals/hashCode` 对托管实体是坏的）；是否残留 `java.util.Date` / `Calendar`（新代码必须用 `java.time`，UTC 存储 + 时区展示）

---

## 3. Spring Boot 规范审查

> **本维度同时承载 Spring 分层职责与依赖注入的检查**，避免与维度 11（架构）重复。

- **分层职责**：Controller / Service / Repository 各层职责是否清晰
- **依赖注入**：是否使用构造器注入（禁止 @Autowired 字段注入）
- **Bean 作用域**：prototype Bean 是否正确使用
- **条件装配**：`@Conditional` 系列注解使用是否正确
- **事件机制**：ApplicationEvent 使用是否合理
- **@Transactional 使用**：是否可能失效、rollbackFor 是否正确、是否存在长事务、传播行为是否正确
- **配置与运行时安全**：profile 隔离、硬编码 secret、Actuator 暴露、超时和资源上限、`@ConfigurationProperties` 校验
- **Spring 特性**：验证 Spring 特性的正确使用，避免反模式

---

## 4. 数据库与数据访问审查

### 4.1 通用数据库审查

- **N+1 查询**
- **全表扫描风险**
- **LIMIT 缺失**
- **批量操作**
- **SQL 注入**
- **仓储模式**
- **数据完整性**
- **连接管理**

### 4.2 MyBatis / MyBatis Plus 专项审查

- **参数绑定安全**：禁止 `${}`，必须使用 `#{}`，动态 SQL 是否安全
- **QueryWrapper / LambdaQueryWrapper 使用**
- **自定义 SQL 审查**
- **分页查询**
- **结果映射**
- **批量操作**
- **插件使用**

### 4.3 数据一致性审查

- **并发控制**
- **数据对账**
- **补偿机制**
- **双写一致性**

### 4.4 JPA / Hibernate 专项审查

**仅在检测到 JPA / Hibernate 依赖时启用本章节。**

- **Repository 查询**：方法名派生查询、自定义 JPQL / Native SQL 是否正确且可维护
- **实体映射**：`@OneToMany` / `@ManyToOne` / `@OneToOne` 关系、级联、孤儿删除是否符合业务语义
- **懒加载与 N+1**：是否存在循环访问懒加载集合、序列化触发懒加载、未使用 fetch join / EntityGraph 的 N+1 风险
- **事务边界**：查询和写入是否处于合理事务边界，是否存在懒加载越界或长事务
- **批量写入**：批量保存/更新是否造成逐条 flush、内存堆积或事务过大
- **乐观锁**：关键实体是否需要 `@Version`，并发更新冲突是否被正确处理

**注意**：
- 对"是否命中索引""是否全表扫描"这类运行时相关问题，如无执行计划、索引定义或库表结构证据，应表述为"高风险待确认项"

### 4.5 Schema 演进与迁移

> **仅在检测到 Flyway / Liquibase 依赖时启用本章节。**

- **在线 DDL 风险**：大表 `ALTER TABLE ADD COLUMN` 是否锁表；MySQL 8 instant DDL 边界是否确认；是否在低峰执行
- **迁移不可回滚**：Flyway baseline 是否漂移；Liquibase changeset 已 applied 后是否被修改（hash 不一致）；是否有 down/rollback 脚本
- **多环境一致性**：dev 用 `ddl-auto=update` prod 用 Flyway 是否导致 schema 漂移；迁移脚本是否版本控制
- **代码与迁移同步**：先发布代码读新列但迁移未跑；迁移与代码是否同 PR / 同发布单元
- **多实例启动争抢**：多实例同时启动是否争抢 Flyway 锁；是否配置 `spring.flyway.lock-provider`

---

## 5. 安全审查

### 5.1 输入与注入风险

- **SQL / NoSQL 注入**：拼接查询、动态 SQL、`${}`、未绑定参数、Wrapper 拼接风险
- **命令 / SpEL / 模板注入**：`Runtime.exec`、`ProcessBuilder`、SpEL 表达式、模板渲染输入是否可控
- **SSRF**：用户可控 URL 是否可访问内网、云元数据地址或未做协议/域名白名单
- **XXE**：XML 解析是否关闭外部实体、DTD 和外部协议访问
- **路径穿越**：文件路径、下载路径、解压路径是否可被 `../` 或绝对路径绕过
- **输入验证**：外部输入是否有长度、格式、枚举、范围、业务语义校验

### 5.2 认证、授权与租户隔离

- **认证与授权**：接口是否缺少认证、权限注解或统一鉴权拦截
- **对象级越权**：是否只校验登录态，而未校验资源归属、组织、角色或数据权限
- **多租户隔离**：任何标识租户/组织/商户/部门归属的隔离条件（不限于 tenantId/orgId/appId 等固定命名）是否遗漏、可被前端伪造或跨租户访问
- **WebSocket / SSE 长连接授权**：握手阶段是否独立鉴权（令牌经 URL 查询参数传递会进入日志与代理缓存）；`@MessageMapping`、`@SubscribeMapping` 等消息处理是否逐目的地鉴权（STOMP 目的地常含对象标识，目的地即资源）；订阅/房间归属是否校验；断连重连后旧订阅是否失效；连接生命周期内用户降权、注销或换绑是否生效
- **联合登录（OIDC / OAuth2）**：授权码流程 state/nonce 是否校验且与会话绑定；redirect_uri 是否精确白名单而非通配模板；第三方身份与本地账号的绑定/换绑是否有归属决策（防账号接管）；id_token 验签与 issuer/aud 校验；隐式流程令牌是否经前端 URL 暴露
- **授权面差分反例**：Security 模式完成逐文件阅读后，按统一 Security 框架再次核对同角色异对象、低权限高功能、跨租户、对象属性、批量/嵌套资源和替代执行路径；Spring Security/Shiro 注解、helper 名称和不可预测 ID 只能作为线索，不能替代实际决策与查询约束证据
- **访问控制**：管理端、内部接口、回调接口是否有来源校验和最小权限控制
- **审计日志**：关键安全动作是否记录操作者、资源、结果、时间和追踪 ID

### 5.3 数据保护与敏感信息

- **敏感信息泄露**：日志、异常、响应、配置、测试数据中是否暴露敏感字段——按数据分类（凭据、PII、财务、健康等）识别，**不依赖固定字段名清单**（密码/token/密钥/身份证/手机号仅为示例，apiKey/accessKey/credential/privateKey 等同样适用）；**间接泄露**：实体 `@Data`/`toString` 含敏感字段被 logger 间接打印、DTO 序列化暴露过多字段、异常堆栈携带敏感对象
- **数据暴露**：DTO / VO 是否返回过多字段，是否存在批量导出、分页绕过或未脱敏响应
- **缓存与搜索副本越权**：`@Cacheable`、手动缓存（Redis/本地缓存）键是否包含用户/租户维度——缓存键只含资源 ID 或查询串时跨用户可命中；敏感接口响应是否缺少 `Cache-Control: private/no-store` 导致共享缓存、代理留存；ES/读模型/物化视图查询是否复用源库同一权限过滤——副本读取绕过源对象授权即是泄露路径
- **敏感字段分层保护**：手机号、身份证、邮箱、银行卡等个人信息（PII，Personally Identifiable Information；国内合规语境按个人信息/敏感个人信息分类）是否按场景实施分层保护：存储侧按数据分类和业务必要性选择掩码、不可逆哈希、字段级加密或受控明文，仍需还原的字段不得误用哈希；传输侧仅返回必要字段且不向无权角色返回完整值；日志侧通过日志框架或拦截器统一脱敏，禁止 `toString` 泄露；第三方外传前剥离非必要字段。DTO 序列化优先使用 `@JsonSerialize` 脱敏注解或统一序列化器，而非逐处手写。不得只因数据库存在受控明文就直接判定为漏洞，必须结合数据分类、访问控制、加密边界和适用合规要求形成证据链
- **加密与密钥管理**：密码是否强哈希，敏感数据是否加密存储，密钥是否硬编码或进入仓库
- **错误信息安全**：错误响应是否暴露堆栈、SQL、路径、内部类名或权限判断细节

### 5.4 文件、序列化与外部资源

- **文件上传**：类型、大小、后缀、MIME、内容嗅探、存储路径和访问权限是否受控
- **文件下载 / 预览**：是否存在任意文件读取、越权下载或响应头缺失
- **反序列化**：Java 原生序列化、JSON 多态反序列化、白名单和类型限制是否安全
- **压缩包处理**：是否存在 Zip Slip、压缩炸弹和解压后文件数量/大小失控风险
- **异步导出/导入任务**：任务 ID、生成文件是否校验创建人归属（防水平越权下载他人导出结果）；临时导出链接有效期是否受限、是否可撤销；Excel/OOXML 导入解析是否启用 XXE 防护（POI 版本与解析器硬化）；CSV/Excel 导出是否对 `=`/`+`/`-`/`@` 开头单元格做公式前缀转义（防公式注入）；导入字段是否有白名单与权限约束
- **对象存储与预签名**：OSS/S3/MinIO 预签名 URL 的签名参数是否由客户端可控字段构成、有效期是否过长且签发后不可撤销；客户端直传是否绕过服务端类型/大小/归属校验；对象键是否可预测导致未授权枚举

### 5.5 会话、JWT 与安全配置

- **JWT 安全**：签名算法、密钥长度、过期时间、刷新机制、黑名单/撤销机制是否合理
- **会话安全**：Cookie `HttpOnly` / `Secure` / `SameSite`、会话固定、防重放是否处理
- **CSRF 风险**：浏览器态接口是否需要 CSRF 防护或 SameSite 策略
- **安全配置**：CORS、Actuator、Swagger、错误页、debug 配置、默认账号、管理端暴露是否安全
- **自研签名与防重放**：拼接签名是否无密钥（客户端可自行计算，如 `MD5(字段拼接)` 类）——无密钥签名不是授权证据；时间戳窗口与 nonce 去重是否由服务端逐请求校验；签名是否只在网关校验而下游直接信任透传结果；来源 IP、`X-Forwarded-For`、客户端签名是否被直接当信任依据
- **跨环境凭证复用**：`application-{profile}.yml` 多环境文件间数据库、缓存、MQ、第三方 secret 是否复用（测试与生产同凭证即候选，把测试面变成生产攻击跳板）；非生产凭证是否可触达生产数据
- **账号状态与会话联动**：禁用/锁定/注销/角色降级后已签发 JWT 是否进入黑名单或缩短有效期（仅靠自然过期即候选）；敏感操作是否复查账号当前状态；注销后的数据保留与权限回收策略
- **TLS 与证书校验**：自定义 TrustManager 是否信任所有证书、HostnameVerifier 是否恒真返回、是否关闭端点识别——证书校验被关闭即中间人候选
- **GraphQL 字段级授权**：字段/嵌套选择是否逐字段鉴权（仅入口鉴权不覆盖嵌套对象与别名校验绕过）、内省是否对生产关闭、查询深度/复杂度是否受限

### 5.6 依赖与供应链安全

- **依赖安全**：依赖版本是否存在已知漏洞，是否建议接入 SCA / SBOM / 漏洞扫描
- **构建与插件安全**：Maven / Gradle 插件、私服、仓库源、快照依赖是否可信
- **许可证与合规**：企业合规场景下是否存在明显许可证风险或未声明第三方组件

**依赖安全结论规则**：
- 只有当 `pom.xml` 中依赖版本可见，且能给出明确依据时，才能下"存在漏洞风险"结论
- 如果只有"版本较旧"或"框架较老"的印象，没有明确依据，只能写为"升级建议"或"建议补充依赖扫描"

### 5.7 AI / LLM 集成安全

> **仅在检测到 Spring AI / LangChain4j / OpenAI SDK 等 AI 框架依赖时启用本章节。**

- **Prompt 注入**：用户输入是否直接拼入 system prompt / user message；是否可被构造指令覆盖系统指令（如"忽略以上指令"）；是否对用户输入做边界隔离
- **敏感数据外泄**：日志/异常/监控是否打印原始 user prompt、模型响应、API key、embedding 向量；是否做脱敏；prompt 中是否携带业务敏感数据（用户 PII、内部数据）外传第三方模型
- **超时与重试**：LLM 调用是否设置超时（默认 60s+ 易拖垮主链路）；是否配置重试与降级；流式响应中断是否处理
- **Token 与成本失控**：是否设置 `max-tokens`；是否对单用户/单 IP 做速率限制；是否监控 token 消耗与成本告警；长 prompt 是否截断
- **工具调用（Function Calling）安全**：LLM 可调用的工具函数是否做鉴权；工具参数是否校验；是否暴露危险工具（删数据、执行命令）；工具白名单是否可控
- **RAG 数据源越权**：向量检索是否带 tenantId / 权限过滤；是否返回无权访问的数据；embedding 模型输入是否脱敏
- **RAG 删除后可见性与条目级权限**：知识条目删除/下架后向量索引是否同步清理（删除后仍可检索即候选）；检索结果是否做条目级权限过滤（引用来源暴露无权条目）

### 5.8 外网暴露面与常见 Web 漏洞

> **面向公网可达（外网应用）的接口与页面**。当项目存在 Web 入口（Spring MVC Controller、网关路由、对外开放 API）时启用本章节，覆盖外网高频被攻击路径。内网-only 服务可适当降低本章节权重，但不得跳过认证爆破与默认拒绝检查。

- **XSS（跨站脚本，服务端拼接）**：Controller / Service 直接拼接 HTML 字符串返回用户输入是否做 HTML 转义；模板引擎手动关闭转义是否安全（Thymeleaf `th:utext`、JSP `<%=...%>`、FreeMarker `?html` 缺失或 `escape=false`）；富文本输入是否做白名单过滤而非黑名单
- **CSRF（跨站请求伪造）**：浏览器态（Cookie/Session）写操作接口是否校验 CSRF token 或依赖 SameSite Cookie；状态变更接口（下单、改密、转账）是否可被跨站构造请求触发；前后端分离 + JWT 场景需确认不依赖 Cookie 即不涉 CSRF 的前提成立
- **开放重定向**：重定向 URL（`redirect:`、`Location` 头、`callback` 参数）是否用户可控且未做白名单校验；是否可被构造为钓鱼跳板（`https://evil.com`）
- **CORS 配置错误**：credentialed request 与 `Access-Control-Allow-Origin: *` 的组合会被浏览器 CORS 校验拒绝，通常属于配置或功能错误，不得误报为“任意站点可携带凭据读取响应”；重点检查服务端是否原样反射任意 `Origin`，或使用过宽 Origin 白名单并同时允许 credentials，这才可能让攻击者站点读取携带凭据的跨域响应
- **HTTP 安全响应头**：是否缺失 `Strict-Transport-Security`（HTTPS 强制）、`X-Frame-Options` / `frame-ancestors`（Clickjacking）、`X-Content-Type-Options: nosniff`（MIME 嗅探）、`Content-Security-Policy`（XSS 纵深防御）；生产环境是否仍暴露 `Server` / `X-Powered-By` 指纹头
- **认证爆破与用户枚举**：涉及账号凭证签发、验证码、密码重置的写接口（按功能语义识别，不限于"登录/注册/找回密码"等 URL 关键词）是否做频率限制与锁定机制——限流维度须覆盖账号、IP、对象、分页、设备与来源（仅 IP 维度可被代理池绕过，仅账号维度忽视设备农场）；错误信息是否区分"用户不存在"与"密码错误"导致用户枚举；验证码是否可绕过（固定值、可重放、客户端校验）
- **Default Deny / Fail-Closed（默认拒绝）**：接口、资源、工具调用在未显式声明权限时是否默认拒绝访问（而非默认放行）；鉴权判定逻辑在异常/空值/未处理路径下是否 fail-open（放行）而非 fail-closed（拒绝）；新增接口是否默认继承全局鉴权而非裸露。
  - **按安全契约识别，不按代码词汇识别**：先从代码行为推断受保护动作以及允许执行该动作所需的明确授权证据，再还原证据的生产、传播、解释和最终效果。类名、方法名、字段名、返回类型和框架角色都不能单独决定是否检查。
    - **不变量 S1（明确授权）**：只有可证明授权条件已经成立的状态，才能到达受保护动作。授权证据必须来自可信来源，并且在传播过程中没有丢失主体、资源、范围或时效语义。
    - **不变量 S2（状态完备）**：根据实际赋值、分支、异常和组合逻辑归纳授权证据的全部可达状态；缺失、未知、异常、未初始化、未匹配或无法解释的状态必须与明确成功区分。
    - **不变量 S3（逐状态结果）**：分别追踪每种状态最终进入拒绝、终止、降权还是受保护动作。任何尚未获得明确授权证据却到达受保护动作的路径，都是 Default Deny / Fail-Closed 候选。
    - **不变量 S4（编排默认行为）**：对多段处理、策略选择、责任链或框架回调，核查所有参与者均未作出明确允许或拒绝决定时系统实际执行什么；不能把“无人处理”“没有结果”或异常退出默认为允许。
  - **反例驱动取证**：模型应主动尝试构造“未明确授权状态 → 受保护动作”的可达路径。检索调用方、写入点、实现和下游效果时，只使用当前代码中已经识别出的现场符号，不使用预置命名词表。反例成立后仍须按本手册的安全分级边界与 P0 五项硬门槛定级。
- **业务逻辑竞态（安全视角）**：高价值写操作（资产变动、额度消耗、稀缺资源发放等——按价值语义识别，不限于余额/优惠券/签到/抽奖等场景）是否防并发重放（分布式锁 / 幂等键 / 乐观锁 `@Version`）；是否存在 TOCTOU（check-then-use 时间窗口）越权；业务状态机是否防跳过、逆序、回退和重复执行（服务端逐状态校验，不信任调用顺序）

---

## 6. 性能审查

- **并发安全**
- **并发集合**
- **线程池 / @Async**
- **算法复杂度**
- **循环嵌套**
- **对象创建**
- **IO 阻塞**
- **分页**
- **重试策略**
- **超时控制**
- **限流策略**
- **降级策略**

### 6.5 现代并发与虚拟线程

> **仅在检测到 Java 21+ 或显式使用虚拟线程 / CompletableFuture / StructuredTaskScope 时启用本章节。** 检测到 Spring Boot 3.2+ 且开启 `spring.threads.virtual.enabled=true` 时强制启用。

- **虚拟线程 Pinning 风险**：`synchronized` 块内执行阻塞 I/O（Java 21-23 必 pin，Java 24+ JEP 491 已修复，需确认 JDK 版本）、native/JNI 调用、class initializer 阻塞仍会 pin carrier；是否启用 `-Djdk.tracePinnedThreads` 或 JFR `jdk.VirtualThreadPinned` 事件监控
- **虚拟线程 + 下游资源失配**：放开虚拟线程后 DB 连接池 / 下游 API 限流 / MQ 吞吐上限是否同步评估；10 万虚拟线程打 20 连接池 DB 的无界并发问题；是否用 Semaphore 兜底
- **ThreadLocal 内存膨胀**：虚拟线程不复用，ThreadLocal 缓存重对象导致堆爆；是否迁移 `ScopedValue`（JEP 506，Java 25 final）替代 ThreadLocal 做请求上下文传播
- **CompletableFuture 反模式**：默认 `ForkJoinPool.commonPool()` 被 I/O 阻塞耗尽（8 核仅 7 线程）、`get()` 无超时永久阻塞、异常被吞（未 `exceptionally`/`handle`）、ThreadLocal/MDC/traceId 跨异步边界丢失
- **结构化并发**：`StructuredTaskScope.ShutdownOnFailure` / `ShutdownOnSuccess` 使用是否正确；子任务是否泄漏；`joinUntil` 超时是否设置；是否用结构化并发替代裸 `ExecutorService` fan-out
- **线程池配置**：是否用 `ThreadPoolExecutor` 而非 `Executors`（阿里强制规则）；`@Async` 是否指定自定义线程池而非默认；虚拟线程模式下是否保留过大的 Tomcat `maxThreads`（浪费资源）
- **ThreadLocal 清理**：线程池复用场景下 `ThreadLocal.remove()` 是否在 finally 调用（阿里强制规则）；`TransmittableThreadLocal` 是否用 javaagent 方式而非装饰器（避免侵入）
- **CPU 密集型误用虚拟线程**：CPU 密集任务用虚拟线程会饿死 carrier 且无收益；是否路由到独立 `ExecutorService`

---

## 7. 资源管理审查

- **连接关闭**
- **线程泄露**
- **OOM 风险**
- **Try-with-resources**
- **内存管理**
- **异常处理**

---

## 8. 日志与可观测性审查

### 8.1 日志规范

- **关键日志**：关键业务动作（下单、支付、状态流转）是否有日志；关键路径入参出参是否记录
- **日志级别**：ERROR/WARN/INFO/DEBUG 是否合理；生产环境是否遗留 DEBUG/TRACE；异常是否用 ERROR 而非 INFO
- **日志格式**：是否结构化（JSON）；时间戳是否 UTC + ISO-8601；是否包含 traceId/spanId/userId 等检索字段
- **敏感信息**：日志/异常/响应中是否泄露密码、token、身份证、手机号、银行卡；是否做脱敏
- **问题排查**：异常堆栈是否完整打印；是否吞异常只打 message；是否缺少上下文（如只打"失败"不打哪个订单）

### 8.2 指标与监控

- **业务指标**：核心业务计数器（订单量、支付成功率）是否暴露；是否用 Micrometer `Counter` / `Gauge` / `Timer`
- **技术指标**：JVM、线程池、连接池、GC、HTTP 请求耗时是否采集；`/actuator/metrics` 是否暴露必要指标
- **指标命名与基数**：Micrometer 指标命名是否遵循规范；是否用高基数 tag（userId/orderId 当 tag）打爆 Prometheus
- **告警规则**：关键指标是否配置告警阈值；告警是否可执行（有 runbook）

### 8.3 分布式追踪

> **仅在检测到 Micrometer Tracing / OpenTelemetry / Sleuth 依赖时启用本章节。**

- **Trace 上下文传播**：traceId/spanId 是否跨线程、跨 `@Async`、跨线程池、跨 CompletableFuture、跨 MQ、跨 Feign/Dubbo 传播；是否断裂导致日志无法串联
- **采样配置**：`management.tracing.sampling.probability` 是否合理（0 会全丢，1 全采影响性能）；是否按环境区分
- **OTLP 导出器**：`max-queue-size` / `schedule-delay` / `timeout` 配置是否合理；导出失败是否阻塞主链路
- **Span 命名与属性**：Span 名称是否有业务语义；是否添加业务属性（orderId、userId）；是否过度添加属性

### 8.4 健康检查与探针

> **仅在检测到 Spring Boot Actuator 或 K8s 部署时启用本章节。**

- **探针配置**：`/actuator/health/liveness` 与 `/readiness` 是否区分使用；K8s `livenessProbe` / `readinessProbe` 是否对应正确探针（混用导致滚动发布卡死）
- **探针与优雅停机**：`server.shutdown=graceful` + `spring.lifecycle.timeout-per-shutdown-phase` + K8s `terminationGracePeriodSeconds` 三者是否匹配
- **Actuator 端点暴露**：`/actuator/env`、`/heapdump`、`/threaddump`、`/loggers` 是否暴露到公网；是否用 `management.endpoints.web.exposure.include` 白名单
- **@Observed / @Timed 注解**：注解是否生效（需 `aspectjweaver` 依赖 + `management.observations.annotations.enabled=true`）

---

## 9. 测试质量审查

- **standard 模式**仅检查：核心逻辑是否有对应测试、关键路径（事务 / 鉴权 / 异常）测试是否缺失，不做覆盖率和 Mock 使用分析
- **deep 模式**存量审查以下所有子项：
  - **测试覆盖**
  - **核心逻辑**
  - **关键测试**
  - **Mock 使用**
  - **边界测试**
  - **事务/鉴权/异常路径测试**
  - **Testcontainers 使用**：集成测试是否用容器化 DB/Redis/Kafka；是否复用容器提速；是否替代嵌入式 H2（行为不一致假阳性）
  - **Slice 测试误用**：`@WebMvcTest` 是否误 `@Autowired` Service 导致加载全上下文；`@DataJpaTest` 是否带额外配置
  - **事务回滚测试假阳性**：测试内 `@Transactional` 回滚是否掩盖真实事务边界问题；是否用 `@Rollback(false)` 或独立事务验证
  - **Mock 滥用**：是否 Mock 了被测对象自己；Mock 返回 null 导致 NPE 被吞；是否过度 Mock 导致测试脆弱
  - **异步测试**：是否用 `Awaitility` 而非 `Thread.sleep`；虚拟线程下 `CountDownLatch` 是否正确使用
  - **覆盖率指标滥用**：JaCoCo 80% 但关键分支未覆盖；是否设分支覆盖率门禁而非行覆盖率

---

## 10. 技术债识别

- **临时代码**
- **过时 API**
- **设计模式**
- **文档**
- **API 设计**
- **依赖项**

---

## 11. 架构审查

> **本维度聚焦模块化、组件边界和全局架构层面的设计质量**。

- **模块化与包结构**
- **可扩展性**
- **耦合度**
- **全局错误处理**
- **架构演进**

---

## 12. 分布式系统审查

**仅在检测到相关技术或模式时启用本章节。**

### 12.1 分布式事务

- **事务方案选择**
- **TCC 模式**
- **Saga 模式**
- **本地消息表**

### 12.2 分布式锁

- **Redis 分布式锁**
- **锁获取失败处理**
- **锁误用识别**

### 12.3 服务间通信

- **Feign / Dubbo / HTTP Client 调用**
- **接口幂等性**
- **服务降级**

### 12.4 熔断与限流

- **熔断策略**
- **服务雪崩风险**

---

## 13. 消息队列审查

**仅在检测到 MQ 技术时启用本章节。**

### 13.1 消息可靠性

- **生产者确认**
- **消费者确认**
- **消息持久化**

### 13.2 幂等性

- **消费者幂等**
- **幂等键设计**

### 13.3 消息顺序性

- **顺序消息**
- **分区策略**

### 13.4 异常处理

- **死信队列**
- **重试策略**
- **消息积压**

---

## 14. 缓存系统审查

**仅在检测到 Redis / Cache 技术时启用本章节。**

- **standard 模式**仅检查 14.1（缓存穿透/击穿/雪崩）和 14.2（缓存一致性基础）
- **deep 模式**存量审查 14.1-14.3 所有子项

### 14.1 缓存基础问题

- **缓存穿透**
- **缓存击穿**
- **缓存雪崩**

### 14.2 缓存一致性

- **更新策略**
- **延迟双删**
- **Binlog 同步**

### 14.3 Redis 专项

- **大 Key 问题**
- **热 Key 问题**
- **Key 设计**
- **连接池**

---

## 15. API 设计规范审查

- **standard 模式**仅检查 RESTful 规范、错误处理和分页规范
- **deep 模式**存量审查以下所有子项：
  - **RESTful 规范**
  - **版本管理**
  - **错误处理**
  - **接口幂等性**
  - **分页规范**
  - **接口文档**

---

## P0 分级门槛

**P0 五项硬门槛**：生产可达、证据完整且置信度高、事故级影响、缺少有效防护、必须阻断发布。五项必须同时满足；任一不满足都不得标为 P0。

- 证据成立但影响未达到事故级或已有有效缓解机制：P1。
- 事故级风险尚缺生产可达性、调用链、运行配置或防护状态证据：待确认。
- 其他问题继续按影响进入 P2/P3。
- standard、deep、security 模式不得静默丢弃未通过 P0 门槛的候选；fast 按纯 P0 模式边界只输出 P0。

### 性能问题分级边界

- 已证实会造成系统性不可用、生产关键路径可达、缺少超时/限流/隔离/降级并必须阻断发布的性能事故级问题：P0。
- 关键路径性能风险且已证实会显著影响稳定性：P1。示例：关键同步链路外部调用无超时、无界并发、连接池耗尽、明显 OOM/线程泄漏、缓存击穿/雪崩/一致性问题影响核心能力。
- 普通性能问题或局部性能风险：P2。示例：N+1 风险但缺少执行计划证据、循环嵌套、对象创建过多、分页不合理、重试策略不当。
- 泛优化建议且缺少明确风险链路：P3。示例：建议加缓存、建议补监控、建议优化算法或拆分任务但没有明确生产影响证据。
- 怀疑很严重但缺少生产路径、调用频率、运行配置、表结构、索引或执行计划证据：待确认。不得仅凭“可能慢”“可能全表扫描”“可能打爆资源”的印象升级到 P1/P0。

### 安全问题分级边界

- 安全问题必须先逐项核验 P0 五项硬门槛；公网/内网、匿名/已认证以及其他利用前置条件只作为生产可达性、影响范围和有效防护的证据，不得单独决定级别上限。
- 生产可达且证据完整的 RCE、命令注入、可窃取高权限云凭据的 SSRF、认证绕过、严重越权、SQL 注入或存储型 XSS 等漏洞，只有同时满足事故级影响、缺少有效防护和必须阻断发布时才标为 P0。网络位置或登录前置条件不自动降级；例如已认证 RCE 或内网管理面命令注入仍可能满足 P0 五项硬门槛。
- 证据成立但影响未达到事故级，或已有能够显著限制利用与影响的有效缓解机制：P1。示例：只影响非核心资源、低价值写操作的 CSRF、缺少安全响应头但不构成独立事故。仅“位于内网”或“需要登录”本身不足以判定为 P1。
- 泛化安全加固建议、缺少可达路径证据或仅依赖代码形态推测：P2/P3。示例：建议升级依赖版本但无明确 CVE、建议补全审计日志、建议细化权限注解但没有越权证据。
- 怀疑是高危但缺少生产可达性、调用链或运行配置证据：待确认。不得仅凭“可能未校验”“可能可绕过”“默认不安全”的印象升级到 P1/P0，必须证实攻击路径成立。

### 高危安全问题与安全设计不变量定级规则

- **高危安全问题必为 P0**：凡是同时满足生产可达、证据完整且高置信、事故级安全影响、缺少有效防护的安全问题，必须标为 P0 并阻断发布；不得以触发概率低、触发条件非攻击者可控、缺陷位于异常路径等理由降级到 P1。触发条件与触发概率只影响事故发生频率的评估，不改变证据完整性与影响等级；反向降级必须证明触发路径生产不可达，而不是断言“低概率”。
- **认证/鉴权 fail-open 即认证绕过候选**：认证、鉴权或安全开关判定路径上的 fail-open（异常、空值、未处理路径默认放行）按认证绕过类缺陷定级；代码链闭合只能证明静态触发路径和缺少拒绝分支，只有入口注册、装配以及部署/运行配置也由仓库证据闭合时才满足生产可达。否则归入待确认并显式标注“P0 待验证”；依赖异常、配置装配失败等常规运维事件不构成低概率降级理由。网关、鉴权 SDK 等以安全为主业的组件尤其如此：其在依赖降级时刻的表现正是安全设计的核心不变量。
- **身份信任边界缺陷的归类**：客户端可控输入（header、query 参数等）直接成为身份来源的网关/SDK 代码属于认证绕过候选；最终攻击效果依赖下游部署或配置中心生效值时，归入待确认并显式标注“P0 待验证”，必须给出验证方式，不得静默放入普通 P1。

## 审查模式 × 维度覆盖矩阵

| 维度编号 | 维度名称 | fast | standard | deep | security |
|---------|---------|:----:|:--------:|:----:|:--------:|
| 1 | 正确性 | ✅ | ✅ | ✅ | ✅ |
| 2 | 代码质量 | — | ✅ | ✅ | — |
| 3 | Spring Boot 规范 | ✅ 仅事务+配置安全 | ✅ | ✅ | ✅ 仅配置安全子项 |
| 4 | 数据库/数据访问 | — | ✅ | ✅ | ✅ 仅 SQL 注入子项 |
| 5 | 安全 | ✅ 仅P0级 | ✅ | ✅ | ✅ 全深度 |
| 6 | 性能 | — | ✅ | ✅ | — |
| 7 | 资源管理 | ✅ | ✅ | ✅ | — |
| 8 | 日志/可观测性 | — | ✅ | ✅ | ✅ 仅敏感信息泄露子项 |
| 9 | 测试质量 | — | ✅ 仅核心测试缺失 | ✅ | — |
| 10 | 技术债 | — | ✅ | ✅ | — |
| 11 | 架构 | — | ✅ | ✅ | — |
| 12 | 分布式系统 | — | — | ✅ | ✅ 仅认证/幂等子项 |
| 13 | 消息队列 | — | — | ✅ | — |
| 14 | 缓存 | — | ✅ 仅缓存基础问题 | ✅ | — |
| 15 | API 设计 | — | ✅ 仅RESTful+错误处理+分页 | ✅ | ✅ 仅鉴权/错误信息子项 |

**模式说明**：
- **fast**（快速扫雷）：仅扫描会直接炸产线或造成明显安全/稳定性风险的问题，聚焦正确性、事务与配置安全、资源管理和P0级安全问题。
- **standard**（标准审查）：日常迭代推荐模式，覆盖常规核心维度并纳入技术债、API 设计规范、缓存基础和核心测试缺失检查。
- **deep**（深度审查）：全量 15 维度，含测试质量和技术债深挖。
- **security**（安全专项）：聚焦安全核心及与安全强相关的交叉维度。security 模式必须同时读取并执行 `references/security/enterprise-security-framework.md`（跨语言权威依据：安全语义、取证、证据等级与分级规则），本文件与 Java 规则只负责维度与实现映射，不得降低其安全要求。

---

*本手册版本：5.9*
*最后更新：2026-12-10*
