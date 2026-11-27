<!-- 适用: **/*.sql -->
# SQL 专项清单（*.sql：schema 迁移 / 存储过程 / 手写查询）

- 确认目标方言（PostgreSQL/MySQL/SQLite/SQL Server 或文件与迁移工具标注的引擎）后再报引擎专属缺陷；只报可能造成错误结果、数据丢失、完整性破坏、安全问题或实质生产影响的缺陷——格式化、标识符引号、关键字大小写等格式工具管辖内容不报，方言合法写法不改写成另一方言习惯，方言不明保持沉默
- 检查破坏性不可逆迁移：`DROP TABLE`/`DROP COLUMN`/`TRUNCATE`/无 `WHERE` 的 `DELETE` 删除生产数据且同变更内无归档、回填或 down-migration；列类型收窄、`VARCHAR` 缩短、加 `NOT NULL` 无默认值且未回填存量行；重命名表/列而应用侧 SQL 未同步改——可逆纯增量迁移（新可空列/新表，down 路径存在或工具链已记录）不报
- 排查锁与在线迁移风险：大表 `CREATE INDEX` 缺 `CONCURRENTLY`（或方言等价在线选项）造成表重写锁；非可空默认值触发整表重写的 `ADD COLUMN ... DEFAULT`（PG<11、旧 MySQL）；大表回填与 schema 变更混在一个长事务；兄弟迁移都设了 `lock_timeout`/`statement_timeout` 而本迁移缺失（空表/小字典表不要求）；已用在线选项的不报
- 核对 NULL 语义：`= NULL`/`!= NULL` 恒不匹配（应为 `IS [NOT] NULL`）；子查询可返回 NULL 的 `NOT IN` 使谓词整体未知；聚合或 `UNIQUE` 作用在含 NULL 列而周边代码把 NULL 当零/竞争键；`COALESCE`/`NULLIF`/`IS DISTINCT FROM` 把有意义的 NULL 折叠成查询其他部分不预期的哨兵值
- 检查连接/过滤/结果正确性：`JOIN` 缺关联谓词产生意外笛卡尔积；`LEFT`/`RIGHT JOIN` 外侧列又在 `WHERE` 必现条件退化为内连接；兄弟查询都有而本查询缺租户/软删除过滤导致跨租户或已删行泄漏；调用方需要确定性切片的 `LIMIT`/`TOP`/`FETCH` 无 `ORDER BY`；`UNION` 与 `UNION ALL` 误用改变调用方依赖的结果
- 核对约束与数据完整性：应用按必填/唯一/外键对待的列，schema 变更缺对应 `NOT NULL`/`UNIQUE`/`REFERENCES`；级联删除/置空产生应用不预期的子行结果；`CHECK`/排他约束与应用实际写入值不符，或 `UNIQUE` 会被存量行违反且无去重步骤；方言或迁移策略有意延后的约束不要求
- 排查性能与索引：`WHERE`/`JOIN` 对索引列套函数或类型转换导致不 sargable（时间戳列包 `DATE()`、非 citext 列套 `LOWER()`）；大表前导通配 `LIKE '%foo'` 且无 trigram/全文索引；调用方依赖稳定列清单的视图/热路径查询用 `SELECT *`；表规模可观时无界 `SELECT` 无 `LIMIT`/分页；一次性管理脚本或本地巡检迁移里的 `SELECT *` 不报
- 审视动态 SQL 与权限边界：`EXECUTE`/`EXEC`/`sp_executesql`/`PREPARE` 字符串拼接不可信值而非参数占位符；`SECURITY DEFINER` 例程把参数插值进动态 SQL 或缺固定 `search_path` 造成提权；`GRANT ALL` 或例程以 superuser/dbo 运行而更窄 owner 即可；参数化/绑定参数/search_path 已钉死的不报
- 检查敏感数据落库形态：迁移/DDL 内嵌真实生产凭据、API 密钥或真实个人数据作为示例值（应使用占位符）；密钥类发现照常输出但值以 `***` 掩码
