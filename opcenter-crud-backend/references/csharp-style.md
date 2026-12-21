# OP 后端 C# 编码规范

## 按契约选择处理程序

**通用规则：** 业务类使用带 Handler 特性的 public partial class，入口标记 HandlerEntryPoint，执行壳与业务类使用同一命名空间。按目标框架生成的签名选择下表的接口和参数。

| 入口 | SDK 字段 | 参数 |
| --- | --- | --- |
| 普通命令 | IUnifiedSdk platform | command |
| 复合命令 | IUnifiedSdkComposite platform | command |
| 功能块预检查 PreChecks | IUnifiedSdkPreCheck platform | 基础命令 command |
| 功能块后置动作 PostActions | IUnifiedSdk platform | 基础命令 command 和基础响应 response |
| 读取函数 | IUnifiedSdkReadingFunction Platform | readingFunction |

**通用规则：** 新增手写 C# 文件使用 CRLF、UTF-8 无 BOM。存量文件控制改动范围，不做无关格式化。

## 统一写法

**通用规则：** 以目标模型的 .ul、生成类型和 .csproj 为准。若已有同接口的 Handler 可就地核对，没有时直接用本 Skill 中的对应接口模板和 assets/csharp 代码样例。工程的生成签名、模型名和公开契约优先，发现不同 SDK 形态，先说明差异并调整检查范围。

1. **文件与命名。** 普通命令、复合命令和读取函数以源类型为 T，预检和后置动作以扩展名为 T。两份文件 THandler.cs 和 THandlerExecution.cs 共用 THandlerShell。沿用源类型的大小写和下划线。命令归入模型的 .Commands，读取函数归入 .ReadingFunctions。类、方法、属性及常量用 PascalCase，普通参数和局部变量用 camelCase。保留 Id、NId、IsEnabled 等模型拼写。相同含义在三种写入中统一用 command、entity、row、existingError 等名称，避免 data1、obj2。
2. **格式。** 新文件采用 UTF-8 无 BOM、CRLF，已有文件保留编码。四个空格缩进，禁用制表符缩进和行尾空白。using 置于命名空间外，按 System、Siemens、模型引用排列，移除无用项。同名跨模型类型使用清晰别名。用块级 namespace 和 Allman 大括号，控制语句关键字后留空格，即使只有一条语句也加大括号。成员之间留一空行，长 LINQ 链分行缩进。遵守目标 VS 和语言版本。可按文件范围合并 [EditorConfig 片段](../assets/csharp.editorconfig)，保留已有工程配置。
3. **入口与职责。** 业务类写 [Handler(HandlerCategory.BasicMethod)]。入口前用中文 XML summary 说明操作及关键约束，参数和返回值说明写业务含义。普通与复合入口为 private T.Response THandler(T command)，读取函数为 private FunctionResponse<T.FunctionResponse> THandler(T readingFunction)。执行壳只放 SDK 字段、Execute 注入并转发、类型注册。普通与复合命令用 GetCommandType，读取函数用 GetReadingFunctionType。[预检查与后置动作](command-extensions.md)用 GetBaseCommandType 注册基础命令，HandlerExecution 标注扩展全名及类别。保留生成器签名，不把业务逻辑搬进执行壳。
4. **声明与结果。** 创建实体显式写接口类型，如 ITestEquipment entity = platform.Create<ITestEquipment>()。查询、投影、子命令结果等右侧类型清楚时用 var。命名类型初始化保留构造括号。单字段响应可写 new T.Response() { Id = entity.Id }，多字段映射分行。失败时按模型支持的构造器返回 new T.Response(new ExecutionError(code, message)) 或传递子命令 Error。错误码沿用目标包已定义的含义，错误消息说明业务原因，禁止把异常堆栈直接返回前端。
5. **写操作顺序。** 核实调用身份、服务端授权和数据范围，校验必填项及业务键，查询并判空，核对状态、版本及幂等条件，应用变更，提交并记录可追溯信息，最后返回响应。按业务流程安排审计和事务边界。同步子命令逐次检查 Succeeded，失败立即处理。禁止空 catch、throw ex、捕获异常后返回成功。仅在需要补充上下文或做补偿时捕获，原异常继续传播用 throw。不得记录凭据或不必要的敏感数据。
6. **共享逻辑。** 新增与修改共用的校验和映射提取为同项目内部方法，修改与停用复用现有记录检查。优先复用同包已有实现，不引入额外框架。列表与详情默认由 App 公开实体走 OData，只在明确的独立读契约下实现读取函数或保留查询命令。

## 业务错误码

**设计建议：** 无既有编号约定时按负四位整数分段，首位表示类别，其余三位在类别内顺序分配。1 为身份与请求，2 为字段约束，3 为记录状态、版本和唯一性，4 为查询参数，5 可用于跨命令编排。复用目标项目既有目录时保留原有格式。新增编码只追加，禁止随逻辑顺序变化重排。已定义的子命令错误按契约透传。

**设计建议：** 内置的[设备错误目录](../assets/csharp/EquipmentRules.cs)演示按类别分配编号。新业务先核对目标目录和已有调用方。

| 当前编号 | 常量名 | 场景 |
| --- | --- | --- |
| -1001 | LoginRequired | 登录身份无效 |
| -1002 | MissingId | 未提供设备标识 |
| -1003 | InvalidReason | 操作原因不合规 |
| -2001 | MissingRequiredFields | 设备必填字段缺失 |
| -2002 | InvalidStatus | 输入状态值无效 |
| -2003 | TextTooLong | 字段超长 |
| -2004 | InvalidPrice | 价格精度或范围超限 |
| -3001 | NotFound | 设备不存在 |
| -3002 | NotWritable | 记录被冻结或当前状态无效 |
| -3003 | VersionConflict | 并发版本不匹配 |
| -3004 | DuplicateCode | 设备编码重复 |
| -4001 | InvalidPagination | 分页参数错误 |
| -4002 | InvalidQueryKey | 查询条件无效 |

**通用规则：** 对手写入口及公共错误目录一起执行风格检查。检查器识别 ExecutionError 的内联数字，按每个以 ErrorCodes 结尾的类核对 const int 编号格式和重复值。另用实际 Handler 验证成功、失败和同一错误在不同命令中的返回值，检查提示与原因一致。不同错误目录间的冲突及外部调用方仍需按项目核实。

已有错误编号格式不同的项目，按获得确认的规则传入 -ErrorCodePattern。例如负五位整数用 `-ErrorCodePattern '^-[1-9]\d{4}$'`。此参数不改变已有编号，也不关闭重复值与内联数字检查。

## 可运行示例的边界

**设计建议：** [新增](../assets/csharp/CreateTestEquipmentHandler.cs)、[修改](../assets/csharp/UpdateTestEquipmentHandler.cs)、[停用](../assets/csharp/DeleteTestEquipmentHandler.cs)、三个执行壳及 [公共规则](../assets/csharp/EquipmentRules.cs) 使用虚构的 Example.MasterData.EquipmentLibrary 命名空间。接入时替换为目标包的生成类型和引用。示例删除设为 IsEnabled=false，示例保留设备和原状态。示例中 ExpectedVersion 可传带 t: 前缀的原始 LastUpdatedOn 时间戳。保留 EquipmentRules.Read 方法时，教学类型 TestEquipmentRow 需要提供 VersionToken 属性。使用实体 GET 的页面无需增加查询命令或实体字段。

**适用范围**　包内脚本可直接检查示例语法和文件对。编译设备示例时需要在目标模型生成 TestEquipmentRow、命令及实体类型，并引用对应版本的 SDK 和模型程序集。身份检查只验证登录，未证明生产权限、审计持久性、数据库原子并发或跨请求唯一性。新业务必须核实这些条件和删除语义。不要照搬样例状态值、错误码、版本格式及停用规则。

## 验收

**通用规则：** 在 Skill 根目录用 PowerShell 7 运行，使用自带的 Roslyn 语法树解析 C#。其他宿主须通过 -RoslynBin 指定与运行时兼容的程序集目录。缺少依赖视为检查未执行。

```powershell
# Skill 自检，包含通过样例与故意破坏的反例
& ./scripts/Test-OpHandlerStyleRules.ps1

# 手写示例，传入目录自动选取 Handler 文件对，公共文件单独列入
& ./scripts/Test-OpHandlerStyle.ps1 -Path './assets/csharp','./assets/csharp/EquipmentRules.cs' -Verbose
& ./scripts/Test-OpHandlerStyle.ps1 -Path './assets/command-extensions' -Verbose

# 真实工程按一个类库一次执行，变量替换为本次改动文件及对应工程
& ./scripts/Test-OpHandlerStyle.ps1 -Path $changedSources -Project $handlerProject -Verbose

# 额外列出需要复核翻译能力的表达式
& ./scripts/Test-OpHandlerStyle.ps1 -Path $changedSources -ReviewQueries -ReportOnly
```

| 层次 | 通过条件 |
| --- | --- |
| 配对及项目登记 | 任传一半即查两份文件。传入 -Project 时，传统显式工程每份源文件须恰有一条对应 Compile Include。脚本按字面路径核对，不求值条件、通配符和导入。涉及这些机制时另核对 MSBuild 实际编译项。 |
| 静态检查 | 默认发现问题即列出文件、行、规则并抛错。检查 C# 语法、缩进倍数、块括号、命名首字母、入口摘要、SDK 大小写、注册转发、构造括号、空 catch 和错误重抛。执行壳只检查语法和配对契约。-ContractOnly 仅用于历史接口比对，-ReportOnly 仅供诊断，不能作为新代码验收通过依据。 |
| 查询复核 | 使用 `-ReviewQueries -ReportOnly` 诊断直接调用链，按[查询示例](query-expressions.md)复核命中项、分段查询、数据量和 OData 分页。默认风格检查不启用该项。 |
| 人工复核 | 对照同类样例检查命名含义、using 顺序、实际缩进层次、摘要准确性、授权、审计、错误码、状态及并发语义。修改旧文件遇到存量问题时对比改前报告并逐项列明，禁止无关重排。 |
| 构建与行为 | 在目标版本核对生成类型和程序集，构建受影响项目及 Installer。验证成功、重复、非法、无权、过期版本、失败回滚和写后回读，明确哪些只做了模拟。报告编译警告、Engineering 复制与服务器部署各自状态。 |
