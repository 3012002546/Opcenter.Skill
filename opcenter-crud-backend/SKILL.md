---
name: opcenter-crud-backend
description: 为 Opcenter 实体开发 CRUD 后台。用于新增或扩展实体、在 Project Studio 中建模 Command 或 Reading Function、为普通命令、复合命令或读取函数生成 Handler 文件对、添加预检查 PreChecks（PRECHECK）与后置动作 PostActions（POSTCOMMAND）、排查 Query 和 ProjectionQuery 的 LINQ 翻译与分页问题、检查 C# 风格、分派签名与项目登记，以及在独立 App（FBApp）或宿主 App 的扩展包（FBExtAp）中提供读写入口。
---

# Opcenter CRUD 后台开发

单独安装时保留 `SKILL.md`、`references/`、`assets/` 和 `scripts/`，下文的脚本命令均从本 Skill 根目录执行。无目标工程时可使用内置示例学习和自检。接入实际工程时先核对目标 Opcenter 版本、模型、SDK 和发布配置。

编写或审查任何 Handler 查询前，先按[查询表达式规则](#查询提供程序能翻译的表达式)划分服务端和内存处理。查询里只放简单条件和字段投影，默认把计算放在查询外。

已有命令需要在执行前拒绝请求，或在处理程序返回后追加逻辑时，先读[预检查 PreChecks 与后置动作 PostActions](references/command-extensions.md)。从实际 App 的发布入口追到基础命令。以 `OF` 指向的类型识别调用对象，以扩展自己的全名识别处理程序。

## 新建实体先交代平台已有字段

**通用规则：** 以下继承字段以随附的设备示例说明。开始建模时先向用户列出所选实体类型的继承字段及来源。新工程尚无程序集时使用下表并明确标注样例范围，生成后再核验。不能将这一份清单直接套给所有 Facet、投影或平台版本。

| 来源 | 示例字段 |
| --- | --- |
| 写模型 IEntity 与 App 公开模型共同继承 | Id、IsFrozen、CreatedOn、LastUpdatedOn、EntityType、ToBeCleaned |
| 仅在写模型继承链查到 | AId、ConcurrencyVersion、IsDeleted、OptimisticVersion、ConcurrencyToken |
| 仅在 App 公开模型继承链查到 | IsLocked |
| 直接声明的辅助属性，另列 | SegregationTags、Facets，公开模型还有 SegregationTagsInternal |

**通用规则：** 对用户字段先检查重名和语义重复。不要重建平台默认的 Id、创建时间、更新时间或并发字段。业务日期、业务启停和系统删除标志按实际语义分别处理。参考[字段核验流程](references/fields.md)和[实体检查脚本](scripts/Get-OpEntityFields.ps1)，提供声明类型、可空性、写入约束、公开范围、冲突及证据。向页面交接时区分 CLR 成员、OData 属性和命令参数。

**设计建议：** 常规单表默认公开实体供 OData GET 查询，生成新增、修改、删除三个写 Command。复杂投影或业务参数查询评估 Reading Function。仅当需求或已有契约确实要求时提供 Query Command。不要为通用查询自动增加 VersionToken 字段。保留已发布接口的兼容性。

功能块（FBLibrary）定义实体及其写入行为。独立应用（FBApp）通过自己的公共对象模型（POM）公开读写入口。扩展包（FBExtAp）挂在已有的宿主 App 上，既能使用宿主已公开的契约，也能通过扩展 POM 增加实体链接、命令别名和复合命令。开发一个操作时，先确认实体的来源全名、所属域和消费 App，再决定要改哪份模型、哪个 Handler，以及调用方需要什么契约。已有实体、系统参数类型和 Command 按其来源复用。

## 后端代码风格

**通用规则：** 新建和修改 C# 前先读 [后端编码规范与验收](references/csharp-style.md)，如目标包存在同类 Handler，则核对其签名。空白工程直接使用内置代码模板。以 [TestEquipment 示例](assets/csharp/CreateTestEquipmentHandler.cs) 和 [公共规则](assets/csharp/EquipmentRules.cs) 为手写样板。文件采用四空格、块级命名空间、Allman 大括号、单行分支也加括号，类与方法用 PascalCase，局部变量和参数用 camelCase。入口写中文 XML 摘要，业务校验失败提前返回。保持 SDK 契约，命令用 platform，读取函数用 Platform。执行壳只处理注入、转发及类型注册。旧文件只改本次相关代码。

### 业务错误编号

**通用规则：** 同一业务原因复用命名常量，不同原因不能共用同一编号。先读取目标项目已有错误目录并检查前端、外部接口和测试的引用。保持已发布数字稳定，用户明确要求调整时提供迁移表。新工程没有约定时可沿用[分段规则](references/csharp-style.md#业务错误码)。每个命令中不要按 if 顺序从 -1 重新计数。

以下 ExampleErrorCodes 为下文教学片段共享的示例，实际使用时按目标包已有或新建的错误目录替换。

```csharp
internal static class ExampleErrorCodes
{
    internal const int MissingNumber = -1001;
    internal const int InvalidNumber = -1002;
    internal const int MissingProfileKeys = -1003;
    internal const int InvalidReasonFields = -2001;
    internal const int MissingReasonName = -2002;
    internal const int InvalidSheetFields = -2003;
    internal const int MaterialMissing = -3001;
    internal const int DuplicateReasonCode = -3002;
    internal const int ReasonMissing = -3003;
    internal const int DuplicateSheetNumber = -3004;
    internal const int RowMismatch = -3005;
    internal const int DetailMismatch = -3006;
    internal const int CreateFailed = -5001;
    internal const int AssignGroupFailed = -5002;
}
```

## 协作约定

从目标模型、POM 和生成程序集确认包类型、宿主 App、服务名、公开名、源全名和版本。缺失的发布入口和实现分别处理，扩展优先复用宿主。以下自定义包、命令和文件名均为教学名，平台 API 与标准模型保留原名。

- 本 Skill 维护实体、命令、读取函数、业务 Handler 与执行壳、类库编译项及 POM 发布。Task 负责触发或人工交互，双方按源全名复用同一命令。页面按服务短名、发布名、输入集合层级、业务错误及回读键对接。
- 命令成功、读模型可见、任务最终完成分别核验。功能块同域根事务只覆盖同步操作链。完成请求交由动作订阅处理，按原 TaskId 回查。仅在业务拒绝明确且确认可重试时才允许修正重提。
- 交付解决方案顺序、引用包全名和版本、类库及 Installer 变更。示例中的模型生成、包安装、编译、发布和部署按实际请求范围执行。编译时每个解决方案单独恢复一次再构建，保留模型 BeforeBuild。新增引用、写入 Engineering、部署另行指定。

从零新增实体及第一个写入口，先走下面的 `Reason → CreateReason → AddReason`。已有模型、新增命令或修复命令分派时，查“Command 的代码生成与项目接入”。新增读取函数或补齐查询执行壳时，查“Reading Function 的代码生成与项目接入”。修改页面调用时，先定位实体来源和公开契约。

## 第一次开发：从模型到第一个可调用命令

如果需求是一次保存表头和多条明细，再在页面回读，直接从“首次开发：保存一张登记单并回读明细”开始。该例把两个模型工程、三对 Handler 和页面报文放在同一条调用链上。

**设计建议：** 用一个最小用例贯穿首轮开发：在功能块定义原因代码 `Reason`，由同域命令 `CreateReason` 创建，独立 App 以 `AddReason` 发布，调用方用返回的 Id 回读。下文“Reason 的最小实现”给出各个模型文件和业务方法。第一次只取其中的创建命令即可。

| 当前起点 | 首先落实的工程 |
|---|---|
| 已有合适的功能块，新增一种实体 | 在现有 `.umproj` 中添加模型元素。先读 `Model/Project.config` 的项目身份和 `.umproj` 的 `AssemblyName`，使用它们拼出来源全名。保留已有的 `VERSION` 头、元素标识和引用。 |
| 空目录，需要全新功能块 | 用目标 OP 版本配套的 Project Studio 功能块库模板建立解决方案，选择实际业务域、包名、前缀及版本。以生成的 `.sln`、模型 `.umproj`、同包 CommandHandler 类库和 Installer 为起点。核对 `.umproj` 引用的 DSL 和 Reference Manager targets 能加载。只有源码时可准备 UL 声明与 Handler 源文件，新的模型工程及平台生成物须在有该工具链的环境建立并验证。 |

**模型落位。** 本例约定前缀 `Demo`、域 `OperationalData`、模型项目 `Reason.OPModel`。实体全名为 `Demo.OperationalData.Reason.OPModel.DataModel.Reason`，源命令全名为 `Demo.OperationalData.Reason.OPModel.Commands.CreateReason`。在功能块的 `Model/DataModel/DataModel.ul` 和 `Model/Command/Command.ul` 分别维护声明，并核对 `.umproj` 已把这两条路径列为 `Content`。对已有文件只追加本次元素。保留目标工程生成的 UL 版本头。由 Studio 保存并同步模型标识和 `.um`、`.umd` 等模型文件。新包使用自己的项目、实体和属性标识；导入已有实体时，链接所引用的标识必须来自来源模型。

**首次构建与发布。** 按以下依赖链逐段核对，在哪段缺产物就回到该段定位。

| 边界 | 本例的检查点 |
|---|---|
| 功能块模型 → C# | 生成 `Reason.OPModel`。核对模型输出中的 `Demo.OperationalData.Reason.OPModel.dll`（提供 `IReason`）和 `Demo.OperationalData.Reason.OPModel.Commands.dll`（提供 `CreateReason` 及嵌套 `.Response`）。 |
| 命令 → 执行壳 | 在 `Reason.CommandHandler/Reason.OPModel/Commands/` 生成或复用 `CreateReasonHandler.cs` 和 `CreateReasonHandlerExecution.cs`。按“Command 的代码生成与项目接入”中的普通命令样板，把两份文件的类名统一为 `CreateReasonHandlerShell`，命名空间取本模型的 `.Commands`，业务文件引入其 `.DataModel`。执行壳的类型注册、强转和业务方法参数均为 `CreateReason`。 |
| 功能块包 → 消费 App | 构建 Handler 和引用模型、Handler 的功能块 Installer。让 `ReasonApp` 引用本次构建的包版本，确认 POM 的 `References` 中模型名、域、版本和模型 Guid 与来源匹配。在 App 的 DataModel 导入实体，在 Alias 发布源命令，交付构建清单。目标版本部署后进行联调。 |

**首次联调。** 先在 `/sit-svc/Application/ReasonApp/odata/$metadata` 核对实体集 `Reason` 和操作 `AddReason`。用有权账号执行下文请求；记录创建响应 Id，并将这个 Id 用于详情查询。再提交相同编号，预期收到重复错误，按编号仍只查到一条。若只能读不能写，先查 Alias 目标、访问权和 Handler 分派；若写成功但读不到，先查 POM 的实体链接、查询权限和读模型可见性。

## 域、包依赖与模型目录

先看模型工程的 `FunctionalBlockType`。常见映射中，FBLibrary 的 `.umproj` 是 `Library`，FBApp 的 `.pmproj` 是 `Project`，FBExtAp 的 `.pmproj` 是 `ExtendedProject`。

功能块的域取自模型 `Model/Project.config` 的 `Domain`。同域可以包含多个功能块。包依赖决定能引用哪些模型；具体查询方式还取决于调用位置，以及是否需要看到本次事务中的写入。

**设计建议：** 核实目标平台允许的依赖方向后，可按 `OperationalData → MasterData → ReferenceData` 组织，箭头从消费方指向被引用方。以下按功能块所在域选择目标模型。

| 调用方功能块 | 目标 OperationalData | 目标 MasterData | 目标 ReferenceData |
|---|---|---|---|
| OperationalData | Query 或 ProjectionQuery | ProjectionQuery | ProjectionQuery |
| MasterData | 逆向依赖，核实现有包与用途 | Query 或 ProjectionQuery | ProjectionQuery |
| ReferenceData | 逆向依赖，核实现有包与用途 | 逆向依赖，核实现有包与用途 | Query 或 ProjectionQuery |

**通用规则：** 排查反向引用时，分别检查上游 Manifest、Handler 实际使用的类型、UL 使用的模型标识和域。

包清单可能包含传递依赖。仅在 packages.reference 看见某个包，不能判断是否为显式业务引用。移除前沿 Manifest 追溯所有消费方，检查版本和实际使用。

**通用规则：** 扩展工程核对 Project.config 中的 ProjectKind、模型与 Installer 的 FunctionalBlockType。确认 packages.reference 的宿主 App 名和版本与模型的宿主 POM 引用相符。示例中的扩展和宿主组合仅说明接入方式。

### 模型源文件

先定位声明所属的模型。持久化实体和 Facet 由所属域的 FBLibrary 写入；FBApp 和 FBExtAp 的 POM 可声明实体链接及自己的读模型。下表目录相对于各自的模型工程。

| 要交付的声明 | 位置 | 识别格式 |
|---|---|---|
| 实体、扩展、实体入口 | `Model/DataModel/DataModel.ul` | ENTITY、FACET、ENTITYLINK |
| 参数类型和枚举 | `Model/Type/Type.ul` | PARAMETERTYPE、ENUM |
| 命令及其响应 | `Model/Command/Command.ul` | COMMAND、WITH、RESPONSE |
| App 命令发布别名 | `Model/Alias/Alias.ul` | PUBLISH COMMAND … AS … |
| App 读取函数 | `Model/ReadingFunction/ReadingFunction.ul` | READING FUNCTION、INPUT、OUTPUT |

## 字段、类型与实体

### Type 中的参数、集合与枚举

`Model/Type/Type.ul` 用 `PARAMETERTYPE … WITH` 声明接口复合参数，用 `ENUM … WITH` 声明命名整数值。平台提供的 `QuantityParameterType` 同样是有来源全名的参数类型。持久化实体需要组合若干字段时，核对模型值类型；命令收发一组值时，核对参数类型及其来源。

下面的约束用于 `PARAMETERTYPE` 成员。

| PARAMETERTYPE 成员 | 可配置的约束 | 读取时保留什么 |
|---|---|---|
| `string` | Optional、AllowEmptyString、Length、From/To | AllowEmptyString 要求 Optional 为 false；字符串范围约束长度 |
| `tinyint`、`smallint`、`int`、`bigint` | Optional、From/To | 整数种类及数值范围分别保留 |
| `decimal` | Optional | 按成员原文记录；实体的精度和小数位不能补到此处 |
| `bool`、`DateTime`、`Guid`、`TimeSpan` | Optional | 分清未提供、布尔 false、时间点、标识和时长 |
| `Blob` | Optional、Length | 每个成员有独立长度限制 |

**集合与嵌套。** `list of tinyint` 同时包含“集合”和“元素是 tinyint”两项信息。简单类型列表支持 Optional；标量 string 的 Length 无法推出列表项长度或元素个数。参数类型内嵌套另一个参数类型或其列表，嵌套成员要求 Optional 为 true。定义 Command 输入输出时，应按命令参数自身支持的约束建模。

以下 MeasurementInput 演示常用参数类型。@Guid 标识模型元素，AS Guid 表示字段传递 Guid 值。片段省略元素标识，新建时由 Studio 分配，修改时保留目标模型原标识。

```text
PARAMETERTYPE MeasurementInput
WITH
    [Length = 255]
    Label AS string
    [AllowEmptyString]
    [Length = 255]
    Notes AS string
    Grade AS tinyint
    [Optional]
    Payload AS list of tinyint
    [Optional]
    Offset AS smallint
    [From 1 To 9]
    [Optional]
    Count AS int
    [Optional]
    Serial AS bigint
    [Optional]
    Value AS decimal
    MeasuredAt AS DateTime
    Enabled AS bool
    [Optional]
    CorrelationId AS Guid
    [Optional]
    Tags AS list of string
    [Length = 25000]
    Attachment AS Blob
    [Length = 1048576]
    Preview AS Blob
    [Optional]
    Duration AS TimeSpan
```

枚举的定义和参数中的引用也放在 Type 声明区。`WeightingMode` 的三个整数是枚举值；`Mode` 的类型是该枚举的全名。

```text
ENUM WeightingMode
WITH
    Net AS 1
    Reduce AS 2
    Laser AS 3

PARAMETERTYPE MeasurementBatch
WITH
    Mode AS Demo.OperationalData.Reason.OPModel.Types.WeightingMode
    [Optional]
    Items AS list of Demo.OperationalData.Reason.OPModel.Types.MeasurementInput
```

### DataModel 中的实体字段

在功能块的 `Model/DataModel/DataModel.ul` 中，`ENTITY … WITH` 声明实体字段，`FACET … EXTENDS … WITH` 声明扩展字段。在 App 的这个目录中，`ENTITYLINK … TO …` 可为已有实体建立 App 入口。字段按“所属实体 → 类型 → 显式约束”读取。实体可用系统类型、值类型、枚举或类型别名；关联集合按导航及基数建模。接口参数中的 `list of` 不能直接照搬成实体列。

`SampleMeasurement` 演示 11 种系统类型如何用于实体，以及如何引用前面定义的 `WeightingMode`。它定义在 `Demo.OperationalData.Reason.OPModel` 模型中。`NId` 是业务逻辑键，`CorrelationId` 是业务字段，`[Mandatory]` 表示实体属性必须有值。给已有数据新增必填字段时，还要确认旧实例如何满足约束。

```text
[Securable]
ENTITY SampleMeasurement
WITH
    [LogicalKey]
    [Mandatory]
    [Length = 64]
    NId AS string
    Priority AS tinyint
    StationNo AS smallint
    [From 1 To 9]
    Grade AS int
    SequenceNo AS bigint
    Mass AS decimal(18,6)
    IsEnabled AS bool
    StartedOn AS DateTime
    CorrelationId AS Guid
    [Length = 25000]
    Payload AS Blob
    Elapsed AS TimeSpan
    Mode AS Demo.OperationalData.Reason.OPModel.Types.WeightingMode
```

`decimal(18,6)` 的总精度为 18，小数位为 6。`DateTime` 表示时间点，`TimeSpan` 表示时长。示例使用字符串逻辑键。若要把 `decimal` 作为逻辑键，先在目标 Studio 版本验证该组合。

### Facet 扩展已有实体

**设计建议：** 下面假设示例主数据模型已引用 UDM_MS.MSModel，在自身 Model/DataModel/DataModel.ul 中为 BillOfMaterialsItem 声明扩展。模型标识以 Studio 生成值为准。

```text
FACET BillOfMaterialsItemExtension EXTENDS BillOfMaterialsItem
WITH
    IsReplace AS bool
    [Length = 255]
    MainMaterialNId AS string
```

**设计建议：** 本例约定每个 BOM 项最多挂一个此类型的扩展。基础实体由来源模型定义，扩展声明保存在引用方的模型中。下面的同域 Command 已加载 `item.Facets` 并校验了两个输入。首次写入时挂接 Facet，后续更新复用已有实例。

```csharp
var extension = item.Facets.OfType<IBillOfMaterialsItemExtension>().SingleOrDefault();
if (extension == null)
{
    extension = platform.Create<IBillOfMaterialsItemExtension>();
    item.Facets.Add(extension);
}
extension.IsReplace = command.IsReplace;
extension.MainMaterialNId = command.MainMaterialNId;
platform.Submit(item);
```

## 三种包的查询、命令与事务

### 事务模型、投影模型与 App 读模型

先定位正在执行的 Handler，再看目标实体属于事务模型、投影模型还是 POM。查询的泛型和程序集由这两项共同决定。

| 调用位置与目标 | 查询及泛型类型 | 实体命名空间 | 实体程序集 |
|---|---|---|---|
| FBLibrary，同域，读取当前事务中的实体或随后更新 | `Query<I实体>()` | 来源模型 `.DataModel` | 来源模型 `.dll` |
| FBLibrary，同域，只需读投影 | `ProjectionQuery<I实体>()` | 来源模型 `.DataModel.ProjectionModel` | 来源模型 `.ProjectionModel.dll` |
| FBLibrary，跨域，目标投影已引用 | `ProjectionQuery<I实体>()` | **目标域**来源模型 `.DataModel.ProjectionModel` | **目标域**来源模型 `.ProjectionModel.dll` |
| FBApp，读已导入 POM 的实体 | `ProjectionQuery<实体>()` | App 模型 `.DataModel.ReadingModel` | App 模型 `.PublicModel.dll` |
| FBExtAp，复用宿主已公开的实体 | `ProjectionQuery<宿主实体>()` | 宿主 POM 的 `.DataModel.ReadingModel` | 宿主包的 `.PublicModel.dll` |
| FBExtAp，读扩展新增的实体链接或本地读模型 | `ProjectionQuery<扩展生成类>()` | 扩展 POM 的 `.DataModel.ReadingModel` | 扩展模型生成的 `.PublicModel.dll` |

**同域示例。** 以下在 `SettingsLibrary` 中对同一个 `ConfigurationEntry` 分别使用两种模型。类型短名相同，可在文件顶部给命名空间起别名。

```csharp
using Tx = Demo.Integration.OperationalData.SettingsLibrary.OPModel.DataModel;
using Read = Demo.Integration.OperationalData.SettingsLibrary.OPModel.DataModel.ProjectionModel;

// 以下放在 CommandHandler 方法体内
var id = command.Id;
var entity = platform.Query<Tx.IConfigurationEntry>().Where(x => x.Id == id).SingleOrDefault();
var projection = platform.ProjectionQuery<Read.IConfigurationEntry>()
    .Where(x => x.Id == id).Select(x => new { x.NId }).SingleOrDefault();
```

同一根命令链在 `Submit` 后需要立即回读或修改实体时，用事务模型的 `Query`。投影在该事务外读取，只用于读，无法确认本事务刚创建的记录。事务接口与投影接口即使短名相同，混用也可能直到运行时才报错。

**跨域示例。** 功能块 `SettingsLibrary`（OP）同时读取 MS 的物料和 RF 的单位。以下用教学命令 `ResolveUnit` 表示调用方，物料有多个修订时按请求修订筛选。示例要求唯一匹配。未指定修订且命中多条时提示补充条件，不推断哪个修订有效。

```csharp
using MS = Siemens.SimaticIT.MasterData.MAT_MS.MSModel.DataModel.ProjectionModel;
using RF = Siemens.SimaticIT.ReferenceData.UDM_RF.RFModel.DataModel.ProjectionModel;

// OperationalData CommandHandler 方法体
var materialNId = command.MaterialNId;
var revision = command.MaterialRevision;
var materials = platform.ProjectionQuery<MS.IMaterial>().Where(x => x.NId == materialNId);
if (!string.IsNullOrEmpty(revision))
{
    materials = materials.Where(x => x.Revision == revision);
}
var matches = materials.OrderBy(x => x.Id).Take(2).Select(x => x.UoMNId).ToList();
if (matches.Count == 0)
{
    return new ResolveUnit.Response(new ExecutionError(ExampleErrorCodes.MaterialMissing, "未找到物料"));
}
if (matches.Count > 1)
{
    return new ResolveUnit.Response(new ExecutionError(ExampleErrorCodes.MaterialAmbiguous, "请明确物料修订"));
}
var unitNId = matches[0];
if (string.IsNullOrWhiteSpace(unitNId))
{
    return new ResolveUnit.Response(new ExecutionError(ExampleErrorCodes.UnitMissing, "物料没有单位编号"));
}
var unit = platform.ProjectionQuery<RF.IUoM>().Where(x => x.NId == unitNId)
    .Select(x => new { x.Id, x.NId }).SingleOrDefault();
```

该 Handler 类库需引用 `Siemens.SimaticIT.MasterData.MAT_MS.MSModel.ProjectionModel.dll` 和 `Siemens.SimaticIT.ReferenceData.UDM_RF.RFModel.ProjectionModel.dll`。修改物料或单位应调用目标域的写命令。若需求是长期保存跨域实体关系，还须按目标模型核对引用值类型；同域主从的普通导航不足以表达这项跨域契约。

**FBApp 示例。** 独立 App 的复合命令按输入编号查配置，使用本 App 的读模型。

```csharp
using AppRead = Demo.Integration.SettingsApp.SettingsApp.POMModel.DataModel.ReadingModel;
// 在 FBApp 的复合命令方法中
var nid = command.NId;
var config = platform.ProjectionQuery<AppRead.ConfigurationEntry>()
    .Where(x => x.NId == nid).Select(x => new { x.Id, x.NId }).SingleOrDefault();
```

FBLibrary 用同域事务模型的 `Query<IReason>()` 加载可更新实体。FBApp 和 FBExtAp 在复合命令中用 `platform.ProjectionQuery<T>()` 读取具体类，写入通过 Command 进入所属功能块。在 Reading Function 中，使用执行壳提供的 `Platform` 查询并返回结果。

### 查询提供程序能翻译的表达式

**通用规则：** 对 `Query<T>()`、`ProjectionQuery<T>()` 按 EF 式 `IQueryable` 编写。提供程序收到表达式树，普通 C# 能编译不代表运行时能翻译。以下规则也适用于预检查、后置动作、复合命令和 Reading Function。`command.Lines` 等已经在内存中的输入集合可直接做 C# 校验。

1. **先取值。** 先判空，再把请求属性、另一条记录的属性、字典项、时间边界取成局部标量。按契约在查询外完成 `Trim`、解析、单位换算和格式化。避免在 lambda 内写 `command.Id`、`row.Code`、`DateTime.Now` 或 `id.ToString()`。
2. **再筛选。** 在服务端落实授权范围和父子归属，再按字段与标量比较。可选条件用外层 `if` 追加 `Where`。跨库 `ProjectionQuery`（含 `Include` 引入的实体）尤其避免单个谓词混用 `&&`、`||`。连续 `Where` 表示 AND，不能替代 OR。跨域和跨库分别确认。
3. **最后取结果。** 存在性用 `Any`，唯一键用 `Where(...).SingleOrDefault()`。按业务规则取首条时先排序并用唯一键打破并列，取末条用反向排序。只读时只投影需要的列，更新时保留事务实体。避免在 `Select` 后再追加带谓词的 `FirstOrDefault`。
4. **明确执行位置。** `Where`、排序、分组和 `Select` 中都不要默认使用自定义方法、字典索引、带 `StringComparison` 的比较或嵌套平台调用。查询返回前禁止用全表 `ToList()` 或 `AsEnumerable()` 绕过翻译问题。事务查询在当前任务内完成。数据库列表型 Reading Function 优先把简单字段映射后的 `IQueryable` 直接赋给 `Data`，保留 OData 继续筛选、排序和分页的能力。

```csharp
// 反例：查询同时做输入处理和逐行计算。
// platform.Query<IReason>().Where(x => x.NId == command.NId.Trim() && MatchesRule(x.Name));

// 示例假设已校验输入和访问范围，NId 在该范围内唯一。
var nid = command.NId.Trim();
var reason = platform.Query<IReason>()
    .Where(x => x.NId == nid)
    .Select(x => new { x.Id, x.Name })
    .SingleOrDefault();
// 至多一条记录，在内存中处理展示文本。
var displayName = reason == null ? null : (reason.Name ?? string.Empty).Trim();
```

**设计建议：** 需要逐行计算时先检查[复杂查询的拆分与验收](references/query-expressions.md)。内存过滤或排序会影响总数和分页，不能只处理当前页。用目标提供程序执行真实请求，`List<T>.AsQueryable()` 只能验证内存逻辑。

### Command 的代码生成与项目接入

**设计建议：** 以配置条目为例。由 SettingsLibrary 定义单条新增命令 CreateConfigurationEntry，独立应用 SettingsApp 通过 Alias 发布。以下用虚构的工程目录说明生成文件的分工。

```text
FunctionalBlocks/SettingsLibrary/
├── SettingsLibrary.sln
└── SettingsLibrary/
    ├── SettingsLibrary.OPModel/
    │   ├── SettingsLibrary.OPModel.umproj
    │   └── Model/
    │       ├── DataModel/DataModel.ul
    │       ├── Type/Type.ul
    │       └── Command/Command.ul                 ← 声明命令、输入和响应
    └── SettingsLibrary.CommandHandler/           ← 实现该命令的类库
        ├── SettingsLibrary.CommandHandler.csproj
        └── SettingsLibrary.OPModel/Commands/
            ├── CreateConfigurationEntryHandler.cs          ← 写业务逻辑
            └── CreateConfigurationEntryHandlerExecution.cs ← 生成的执行壳

Projects/SettingsApp/SettingsApp/
└── SettingsApp.POMModel/Model/Alias/Alias.ul   ← PUBLISH COMMAND
```

#### 为哪个命令生成文件

从目标模型的 `Command.ul` 找到声明，并在整个目标类库（含业务子目录）搜索 `<声明名>HandlerShell` 和对应编译项。普通和复合命令用源命令名，预检查和后置动作用扩展名。命名空间取声明该构件的**模型**，可能与 Handler 类库的 `RootNamespace` 不同。

| 模型中的声明 | C# 文件的位置 | 执行壳 |
|---|---|---|
| FBLibrary 自有 `COMMAND` | 功能块的 `<包>.CommandHandler/<模型项目>/Commands/` | `ICommandHandler`，`Execute(IUnifiedSdk, ICommand)` |
| FBApp 或 FBExtAp 自有 `[Composite] COMMAND` | 声明命令的 App 或扩展自己的 `CommandHandler/<POM项目>/Commands/` | `ICompositeCommandHandler`，`Execute(IUnifiedSdkComposite, ICommand)` |
| 功能块 `PRECHECK P OF B` | `CommandHandler/<模型项目>/PreChecks/<基础命令名>/` | `IPreCheckHandler`，`Execute(IUnifiedSdkPreCheck, ICommand)` |
| 功能块 `POSTCOMMAND A OF B` | `CommandHandler/<模型项目>/PostActions/<基础命令名>/` | `IPostCommandHandler`，`Execute(IUnifiedSdk, ICommand, Response)` |
| `Alias.ul` 里仅有 `PUBLISH COMMAND … AS …` | 修改发布模型即可，复用来源命令的文件 | 沿别名追到源命令；扩展发布到宿主也适用 |

**扩展已有命令时**直接按[专用文件对](references/command-extensions.md)处理。以下 `GetCommandType()` 模板只用于普通和复合命令。

**生成时按工作区现状处理。**

- **能运行模型工具链。** 先生成声明命令的 `.umproj` 或 `.pmproj`，取得与当前 UL 匹配的 `.Commands.dll` 和处理程序模板，再将选定模板导入所属 CommandHandler 类库。模型编译和 Handler 导入是两项独立操作。只有 DLL 时，仍需核对两份源文件及编译项是否已经落位。
- **仅有源码。** 已确定声明和归属时，优先核对同一类库、同一种命令的现有文件，缺少对照时直接用下方相应的内置模板生成缺少的 C# 文件及编译项，再填写业务方法。同步替换命名空间、源命令类型、响应类型、局部类名、执行转发和 `GetCommandType()`。契约类及嵌套 `.Response` 由模型编译器提供；若缺目标程序集，交付中区分“源码已生成”和“待用模型工具链构建”。
- **重复执行或契约有变。** 已有完整文件对时，只改任务要求的业务逻辑。只有一份时，保留现有文件及其中的实现，补齐另一半。UL 输入输出已变时，刷新模型契约并对照新签名调整受影响代码。若旧代码在业务子目录，沿用原位置，每个源文件只纳入编译一次。

#### 从 UL 生成业务文件和执行文件

以下用教学命令 `CreateConfigurationEntry` 串起声明、两个文件和项目引用。UL 演示的字段覆盖下文新增配置请求。新增模型标识沿用目标工程的分配方式。

```text
[Protected]
COMMAND CreateConfigurationEntry
WITH
    [Length = 255]
    NId AS string
    [Optional]
    [Length = 255]
    Provider AS string
    [Optional]
    [Length = 255]
    Name AS string
    [Optional]
    [Length = 255]
    Sequence AS string
    [Optional]
    Timeout AS bigint
RESPONSE
    [Optional]
    Id AS Guid
```

**业务文件 `CreateConfigurationEntryHandler.cs`**。两个局部类都放在 `<Prefix>.<Domain>.<模型项目名>.Commands`，以当前模型生成的全名为准。该文件声明平台发现业务入口所用的特性，返回模型的强类型响应。

```csharp
using Siemens.SimaticIT.Handler;
using Siemens.SimaticIT.Unified;
using Siemens.SimaticIT.Unified.Common;
using Siemens.SimaticIT.Unified.Common.Information;
using Demo.Integration.OperationalData.SettingsLibrary.OPModel.DataModel;

namespace Demo.Integration.OperationalData.SettingsLibrary.OPModel.Commands
{
    /// <summary>
    /// 新增一条接口配置。
    /// </summary>
    [Handler(HandlerCategory.BasicMethod)]
    public partial class CreateConfigurationEntryHandlerShell
    {
        /// <summary>
        /// 校验配置编号并提交配置，返回新记录标识。
        /// </summary>
        [HandlerEntryPoint]
        private CreateConfigurationEntry.Response CreateConfigurationEntryHandler(CreateConfigurationEntry command)
        {
            if (string.IsNullOrWhiteSpace(command.NId))
            {
                return new CreateConfigurationEntry.Response(new ExecutionError(ExampleErrorCodes.MissingNumber, "配置编号必填"));
            }

            IConfigurationEntry entity = platform.Create<IConfigurationEntry>();
            entity.NId = command.NId;
            entity.Provider = command.Provider;
            entity.Name = command.Name;
            entity.Sequence = command.Sequence;
            entity.Timeout = command.Timeout;
            entity.Creator = platform.Principal.Identity.Name;
            platform.Submit(entity);
            return new CreateConfigurationEntry.Response() { Id = entity.Id };
        }
    }
}
```

**执行文件 `CreateConfigurationEntryHandlerExecution.cs`**。平台经 `GetCommandType()` 匹配命令；`Execute` 给同一局部类里的 `platform` 赋值，再调用业务入口。这一半只做分派。

```csharp
using Siemens.SimaticIT.Unified;
using Siemens.SimaticIT.Unified.Common;

namespace Demo.Integration.OperationalData.SettingsLibrary.OPModel.Commands
{
    public partial class CreateConfigurationEntryHandlerShell : ICommandHandler
    {
        private IUnifiedSdk platform;

        public Response Execute(IUnifiedSdk unifiedSdk, ICommand command)
        {
            platform = unifiedSdk;
            return CreateConfigurationEntryHandler((CreateConfigurationEntry)command);
        }

        public global::System.Type GetCommandType()
        {
            return typeof(CreateConfigurationEntry);
        }
    }
}
```

生成复合命令时仍用一对同名局部类。以扩展自有命令 `DemoConfigExApp_CloneProfile` 为例，两份文件都放在扩展 POM 的 `.Commands` 命名空间。业务方法见下文“FBExtAp 怎样发布或编排命令”。执行文件沿用上例两个 SDK 的 `using`，将类声明、注入类型、分派目标一起换为：

```csharp
public partial class DemoConfigExApp_CloneProfileHandlerShell : ICompositeCommandHandler
{
    private IUnifiedSdkComposite platform;

    public Response Execute(IUnifiedSdkComposite unifiedSdkComposite, ICommand command)
    {
        platform = unifiedSdkComposite;
        return DemoConfigExApp_CloneProfileHandler((DemoConfigExApp_CloneProfile)command);
    }

    public global::System.Type GetCommandType()
    {
        return typeof(DemoConfigExApp_CloneProfile);
    }
}
```

独立 App 的自有复合命令沿用相同接口，类型归属改为独立 App 的 POM。方法体内部调用的 `.Commands.Published` 类型只用来构造已发布的子命令。`Execute` 的强转和 `GetCommandType()` 始终指向外层自有命令。

#### 将生成结果接入构建

本例是显式编译项的 .NET Framework 项目。在 **CommandHandler 的 `.csproj`** 核对当前实体模型 `.dll`、命令契约 `.Commands.dll` 和两条 `Compile` 路径。项目已有的引用及元数据直接复用。以下 XML 摘出了本例相关项。

```xml
<ItemGroup>
  <Reference Include="Demo.Integration.OperationalData.SettingsLibrary.OPModel">
    <HintPath>..\SettingsLibrary.OPModel\bin\Demo.Integration.OperationalData.SettingsLibrary.OPModel.dll</HintPath>
  </Reference>
  <Reference Include="Demo.Integration.OperationalData.SettingsLibrary.OPModel.Commands">
    <HintPath>..\SettingsLibrary.OPModel\bin\Demo.Integration.OperationalData.SettingsLibrary.OPModel.Commands.dll</HintPath>
  </Reference>
  <Compile Include="SettingsLibrary.OPModel\Commands\CreateConfigurationEntryHandler.cs" />
  <Compile Include="SettingsLibrary.OPModel\Commands\CreateConfigurationEntryHandlerExecution.cs" />
</ItemGroup>
```

先核对 `GetCommandType()`、`Execute` 中的强转、业务方法参数、嵌套 `.Response` 是否都指向同一个源命令，再检查两份文件是否属于同一个命名空间和局部类。构建顺序为模型 → Handler 类库 → 所属 Installer。模型项目依赖 OP 的 DSL targets，类库依赖平台 SDK 和模型输出；已有项目还声明了 `CommandHandler.coutput`，沿用项目的工具链配置。只有源码可用时，记录已核对的接线及实际缺失的构建依赖。能运行平台时，再从公开入口发送一条请求，核对业务入口命中、响应和持久化结果。

### 预检查 PreChecks 与后置动作 PostActions

**通用规则：** 以 `SetWorkOrderStatus` 为例，按基础命令全名检索 `OF` 声明，分别列出预检和后置动作，核对业务分支、启用范围与执行顺序。执行阶段由 UL 关键字决定。

| 选择 | 业务入口（B 表示基础命令） | 执行要点 |
|---|---|---|
| `PRECHECK P OF B` | `PreCheckResponse PHandler(B command)` | 只读，已启用的预检全部通过才执行基础命令。`FailAndProceed` 只允许继续做后续预检。 |
| `POSTCOMMAND A OF B` | `B.Response AHandler(B command, B.Response response)` | 基础命令返回业务错误也会进入后置链。仅成功时执行的逻辑应先检查 `response.Succeeded`。基础命令抛异常时跳过后置链。 |

两类执行壳均以 `HandlerExecution` 绑定**扩展全名**，`GetBaseCommandType()` 返回**基础命令类型**。文件夹名 `PostActions` 对应 UL 关键字 `POSTCOMMAND` 和枚举 `PostCommand`。源命令、发布别名和扩展分别核对，页面仍调用原公开命令。

按[从 UL 声明到现场验收](references/command-extensions.md)核对可扩展范围、`[Optional]`、四份 C# 样例、编译项、Solution Studio 配置和失败回滚。后置动作仍可能导致当前事务失败，向外部系统发送通知要单独处理提交时机、重复请求和补偿。

### 根命令与复合命令的提交范围

判断提交范围时，从公开入口沿 `PUBLISH COMMAND` 或 `CallCommand` 找到执行壳。FBLibrary 的 `ICommandHandler` 使用 `IUnifiedSdk` 执行写命令。FBApp 和 FBExtAp 的 `ICompositeCommandHandler` 使用 `IUnifiedSdkComposite` 编排调用。Reading Function 的执行壳使用 `IUnifiedSdkReadingFunction`，只承担查询。

| 调用场景 | 失败后如何处理 |
|---|---|
| FBApp 或 FBExtAp 以 `PUBLISH COMMAND` 直接公开功能块命令 | 别名直接进入目标命令，按一次功能块根事务验收。FBApp 从自己的服务解析公开名，FBExtAp 从宿主服务解析公开名。 |
| FBLibrary 在同域根 Command 中同步调用同一事务链内的子 Command | `Submit` 将修改提交给事务上下文。根命令以失败结束时，链中已执行的父、子命令写入一并回滚。检查子响应的 `Succeeded`，业务失败要传回根命令；捕获异常后也要保留失败结果。外部 HTTP 或远程系统的副作用不在该数据库事务内。 |
| FBApp 或 FBExtAp 的 Composite Command 先后调用多个功能块根 Command | 每个根命令管理自己的事务。第二步失败时，第一步已确认的写入仍然存在。逐步检查结果并返回失败步骤；有部分成功时，按业务约定回查、续做或补偿。整单必须原子保存且数据同域时，把写入收进一个功能块根 Command，App 一次调用它。 |

跨域投影只能证明可以读取目标数据。需要跨域或远程写入时，先确定命令实际由谁执行、是否开启独立根事务，再分别验证失败后的持久化结果。仅凭 `CallCommand` 的写法无法断定多个调用共享事务。

**FBLibrary 同域调用。** 教学根命令 `SubmitTaskRecord` 调用同域子命令 `InsertRecordBatch`。两者来自功能块模型的 `.Commands`。`batch` 为已组装的子命令，根命令将失败响应向上传递。

```csharp
var result = platform.CallCommand<InsertRecordBatch, InsertRecordBatch.Response>(batch);
if (!result.Succeeded)
{
    return new SubmitTaskRecord.Response(result.Error);
}
```

FBApp 与 FBExtAp 的完整对照见下文两个复合命令示例。验证事务边界时，同时检查外层响应和每个根命令执行后的业务数据。

## 独立 App 与扩展包的读写入口

### FBApp 用 POM 公开实体和 Facet

**设计建议：** 假设 `ConfigurationEntry` 定义在 `SettingsLibrary.OPModel/Model/DataModel/DataModel.ul`。消费方 `SettingsApp.POMModel/Model/Project.config` 的 `References` 记录了 `SettingsLibrary.OPModel`、版本 `01.00.00` 和域 `OperationalData`。将来源包中的实体导入 POM 后，App 的 `Model/DataModel/DataModel.ul` 生成以下声明。

```text
ENTITYLINK ConfigurationEntry TO Demo.Integration.OperationalData.SettingsLibrary.OPModel.DataModel.ConfigurationEntry
```

`ENTITYLINK` 左侧是 App 公开的名称，`TO` 右侧是来源全名。同名实体按来源区分，并在 App 中分配唯一公开名。可见的一对多关系从多端导入时还需一端，可见的多对多关系需要两端。消费方需要 BOM 扩展时须显式导入 Facet，这会带入根父实体；仅导入父实体还需另选其子 Facet。生成并部署 App 后，用该 App 的 `$metadata` 核对实际公开的实体集、字段和导航，再回读已写入的值。

### FBApp 发布别名或实现复合命令

`Model/Alias/Alias.ul` 把公开名绑定到功能块源命令。下面的教学声明把单条新增命令公开为 `AddConfiguration`，另外两条分别公开更新和删除操作。每个别名直接复用对应功能块的 Handler。

```text
PUBLISH COMMAND Demo.Integration.OperationalData.SettingsLibrary.OPModel.Commands.CreateConfigurationEntry AS AddConfiguration
PUBLISH COMMAND Demo.Integration.OperationalData.SettingsLibrary.OPModel.Commands.UpdateConfigurationEntry AS EditConfigurationEntry
PUBLISH COMMAND Demo.Integration.OperationalData.SettingsLibrary.OPModel.Commands.DeleteConfigurationEntry AS RemoveConfigurationEntry
```

#### FBApp 首次开发：登记一组配置

**设计建议：** 页面一次提交多个配置编号，外层 `RegisterConfigurations` 遍历输入，每个编号调用一次功能块新增命令。同域整批必须原子保存时，应另建一个功能块批量根命令。本例用于允许逐条提交、能够按编号回查的场景。

1. 已有独立 App 时在其 `.pmproj` 中建模；空目录起步用 Project Studio 的 App 模板。本例以 `SettingsApp.POMModel` 为载体，核对 `ProjectKind=Pom`、`FunctionalBlockType=Project`，并引用包含 `CreateConfigurationEntry` 的功能块包版本。
2. 在 `Model/Command/Command.ul` 声明下面的**外层**复合命令。在 `Model/Alias/Alias.ul` 使用上面已有的 `PUBLISH COMMAND …CreateConfigurationEntry AS AddConfiguration`。这条别名为**内层**调用生成 `.Commands.Published.AddConfiguration`。外层作为 POM 自有命令直接使用声明名，页面的提交目标是 `RegisterConfigurations`。
3. 生成 POM，再把外层命令导入 `SettingsApp.CommandHandler`。在类库的 `SettingsApp.POMModel/Commands/` 核对 `RegisterConfigurationsHandler.cs` 和 `RegisterConfigurationsHandlerExecution.cs`。业务入口如下；两份文件采用 POM 的 `.Commands` 命名空间。

```text
[Composite]
[Protected]
COMMAND RegisterConfigurations
WITH
    NIds AS list of string
```

```csharp
using PublishedWrites = Demo.Integration.SettingsApp.SettingsApp.POMModel.Commands.Published;

// 在 RegisterConfigurationsHandlerShell 中，沿用模板的 System.Linq 及 SDK 引用。
/// <summary>
/// 按请求顺序登记配置，子命令失败时结束本次调用。
/// </summary>
[HandlerEntryPoint]
private RegisterConfigurations.Response RegisterConfigurationsHandler(RegisterConfigurations command)
{
    if (command.NIds == null || !command.NIds.Any() ||
        command.NIds.Any(id => string.IsNullOrWhiteSpace(id) || id.Length > 255))
    {
        return new RegisterConfigurations.Response(new ExecutionError(ExampleErrorCodes.InvalidNumber, "配置编号缺失或过长"));
    }

    foreach (var id in command.NIds)
    {
        var request = new PublishedWrites.AddConfiguration() { NId = id };
        var result = platform.CallCommand<PublishedWrites.AddConfiguration, PublishedWrites.AddConfiguration.Response>(request);
        if (!result.Succeeded)
        {
            return new RegisterConfigurations.Response(
                new ExecutionError(ExampleErrorCodes.CreateFailed, $"新增 {id} 失败：{result.Error.ErrorMessage}"));
        }
    }

    return new RegisterConfigurations.Response();
}
```

执行文件沿用“从 UL 生成业务文件和执行文件”的复合壳。用 `IUnifiedSdkComposite` 注入上下文，`GetCommandType()` 返回 `typeof(RegisterConfigurations)`，`Execute` 将参数强转为相同外层类型并调用 `RegisterConfigurationsHandler`。如果注册成 `AddConfiguration`，即使子命令能编译，平台也无法按外层类型正确分派。

```http
POST /sit-svc/Application/SettingsApp/odata/RegisterConfigurations
Content-Type: application/json

{"command":{"NIds":["CFG-A","CFG-B"]}}
```

### FBExtAp 怎样引用实体

先检查宿主 POM 已经公开了什么。已公开的类型从宿主 ReadingModel 读取。缺少的实体可由扩展引用来源包并通过 ENTITYLINK 公开，核对实体别名和宿主部署后的元数据。

工单扩展中两种来源可以并用。以下保留模型名，省略 Studio 标识。链接左侧决定扩展生成的 C# 类型名，右侧指向拥有该实体的功能块。

```text
ENTITYLINK DemoStepsExApp_MaterialProperty TO Siemens.SimaticIT.MasterData.MAT_MS.MSModel.DataModel.MaterialProperty
```

```csharp
using HostRead = Siemens.SimaticIT.UAPI.PICore.PICore.PIPOMModel.DataModel.ReadingModel;
using ExtRead = Demo.PICoreEx.PICore.DemoStepsExApp.POMModel.DataModel.ReadingModel;

// 在扩展 CommandHandler 中，orderId 和 materialId 为已取得的 Guid。
var order = platform.ProjectionQuery<HostRead.WorkOrder>()
    .Where(x => x.Id == orderId).Select(x => new { x.Id, x.NId }).SingleOrDefault();
var propertyIds = platform.ProjectionQuery<ExtRead.DemoStepsExApp_MaterialProperty>()
    .Where(x => x.Material_Id == materialId).Select(x => x.Id).ToList();
```

宿主实体沿用宿主公开名。扩展链接按左侧名称取类，扩展自行声明的读实体则按自己的 `ENTITY` 名取类，例如 `vWorkOrder`。前缀以 UL 和生成类型为准。遇到同名类型时用上述命名空间别名指明来源。

### FBExtAp 怎样发布或编排命令

只需把已有功能块写操作公开给宿主调用时，在扩展的 `Model/Alias/Alias.ul` 写 `PUBLISH COMMAND <来源命令全名> AS <扩展公开名>`。物料扩展用这种方式发布规格扩展的新增、修改、删除，实际写入仍由来源功能块处理。需要在调用前读取宿主数据、转换输入或编排多个操作时，在扩展的 `Model/Command/Command.ul` 定义自己的复合命令。

扩展复合命令内部，若调用经 Alias 发布的契约，按声明该别名的 POM 选择 `.Commands.Published` 类型；若直接调用已引用的功能块命令，则使用其来源模型的 `.Commands` 类型。请求与 `.Response` 应取自同一契约。下面的 `Writes.CloneProfile` 演示直接调用来源功能块。

**设计建议：** 以下用教学扩展 `DemoConfigExApp` 说明“复制配置，再设置分组”。宿主为 `Configuration`。假设来源功能块 `Demo.ReferenceData.Profile.RFModel` 提供 `CloneProfile(SourceNId, NId)` 和 `AssignProfileGroup(NId, GroupNId)` 两个独立写命令。真实目标应按已引用版本的模型核对名称、参数、权限和唯一键。

1. 从空目录起步时使用 Project Studio 的 App 扩展模板并绑定宿主包及版本。已有扩展则核对 `ProjectKind=PomExtension`、`FunctionalBlockType=ExtendedProject`、宿主 POM 和目标功能块引用。
2. 在扩展 `Model/Command/Command.ul` 声明外层命令。在扩展 `Model/Alias/Alias.ul` 发布第二个子命令。第一个子命令直接取自来源功能块的 `.Commands`，无需为了此次内部调用再设置页面别名。第二步采用发布别名会增加一个宿主公开入口，应按其权限单独验收。
3. 生成扩展 POM，将外层模板导入扩展自己的 `DemoConfigExApp.CommandHandler`。两个文件位于 `DemoConfigExApp.POMModel/Commands/` 下，以 `DemoConfigExApp_CloneProfile` 为文件名前缀。执行壳用前述 `ICompositeCommandHandler` 样板，注册、强转和转发均取扩展外层类型。

```text
[Composite]
[Protected]
COMMAND DemoConfigExApp_CloneProfile
WITH
    [Length = 255]
    SourceNId AS string
    [Length = 255]
    TargetNId AS string
    [Length = 255]
    GroupNId AS string
```

```text
PUBLISH COMMAND Demo.ReferenceData.Profile.RFModel.Commands.AssignProfileGroup AS DemoConfigExApp_SetProfileGroup
```

```csharp
using Writes = Demo.ReferenceData.Profile.RFModel.Commands;
using PublishedWrites = Demo.ConfigEx.Configuration.DemoConfigExApp.POMModel.Commands.Published;

// 在扩展的 DemoConfigExApp_CloneProfileHandlerShell 中。
/// <summary>
/// 复制配置并分配目标分组。
/// </summary>
[HandlerEntryPoint]
private DemoConfigExApp_CloneProfile.Response DemoConfigExApp_CloneProfileHandler(
    DemoConfigExApp_CloneProfile command)
{
    if (string.IsNullOrWhiteSpace(command.SourceNId) || string.IsNullOrWhiteSpace(command.TargetNId)
    {
        || string.IsNullOrWhiteSpace(command.GroupNId))
        return new DemoConfigExApp_CloneProfile.Response(new ExecutionError(ExampleErrorCodes.MissingProfileKeys, "源编号、目标编号和分组必填"));
    }

    var copy = new Writes.CloneProfile() { SourceNId = command.SourceNId, NId = command.TargetNId };
    var created = platform.CallCommand<Writes.CloneProfile, Writes.CloneProfile.Response>(copy);
    if (!created.Succeeded)
    {
        return new DemoConfigExApp_CloneProfile.Response(created.Error);
    }

    var assign = new PublishedWrites.DemoConfigExApp_SetProfileGroup() { NId = command.TargetNId, GroupNId = command.GroupNId };
    var grouped = platform.CallCommand<PublishedWrites.DemoConfigExApp_SetProfileGroup,
        PublishedWrites.DemoConfigExApp_SetProfileGroup.Response>(assign);
    if (!grouped.Succeeded)
    {
        return new DemoConfigExApp_CloneProfile.Response(
            new ExecutionError(ExampleErrorCodes.AssignGroupFailed, $"配置 {command.TargetNId} 已复制，设置分组失败：{grouped.Error.ErrorMessage}"));
    }

    return new DemoConfigExApp_CloneProfile.Response();
}
```

```http
POST /sit-svc/Application/Configuration/odata/DemoConfigExApp_CloneProfile
Content-Type: application/json

{"command":{"SourceNId":"PROFILE-A","TargetNId":"PROFILE-B","GroupNId":"GROUP-1"}}
```

#### 从两个 POM 构建到页面提交

在各自 `.pmproj` 核对 `Command.ul` 与 `Alias.ul` 已纳入模型。按照“Command 的代码生成与项目接入”补齐缺少的文件，保留已有业务方法。每个外层命令仅在自己的 CommandHandler 类库编译一对文件。引用当前 POM 的 `.Commands.dll`；扩展示例直接使用的 `Writes.CloneProfile` 还需要来源模型的 `.Commands.dll`。`.Published` 是 C# 类型的命名空间。构建顺序为 POM → Handler → 引用两者的 Installer。测试环境完成部署后，用各自服务的 `$metadata` 核对页面要提交的外层命令。

| 页面入口 | `.mdui` 的 `commandRef.app / command / fullName` |
|---|---|
| 独立 App | `SettingsApp` / `RegisterConfigurations` / `Demo.Integration.SettingsApp.SettingsApp.POMModel.Commands.RegisterConfigurations` |
| 配置扩展 | `Configuration` / `DemoConfigExApp_CloneProfile` / `Demo.ConfigEx.Configuration.DemoConfigExApp.POMModel.Commands.DemoConfigExApp_CloneProfile` |

AngularJS Screen 的保存按钮从表单取值，调用以下对应方法。注入的服务名为 `common.services.runtime.backendService`。运行库根据 `appName` 选服务，按 `commandName` 拼路径，将 `params` 包一层 `command`。命令从 `result.data.Succeeded` 判断业务结果。缺失结果与网络异常均保留输入并回查，确认部分提交范围后再处理。

```js
function submitComposite(api, appName, commandName, params) {
    return api.invoke({appName: appName, commandName: commandName, params: params})
        .then(function (result) {
            var data = result && result.data;
            if (data && data.Succeeded === false)
                throw new Error((data.Error && data.Error.ErrorMessage) || '业务拒绝，请核对已提交项');
            if (!data || data.Succeeded !== true)
                throw new Error('提交结果未知，请按业务键回查');
            return result;
        });
}

function registerConfigurations(api, selectedNIds) {
    return submitComposite(api, 'SettingsApp', 'RegisterConfigurations', {NIds: selectedNIds});
}

function cloneProfile(api, sourceNId, targetNId, groupNId) {
    return submitComposite(api, 'Configuration', 'DemoConfigExApp_CloneProfile',
        {SourceNId: sourceNId, TargetNId: targetNId, GroupNId: groupNId});
}
```

#### 事务与失败验收

| 测试输入 | 预期行为与事务外回查 |
|---|---|
| FBApp：CFG-A 可创建，CFG-B 触发功能块业务错误 | 页面收到含 CFG-B 的失败。按两个编号核对：CFG-A 保留，CFG-B 维持调用前状态。按已核实的缺项续做。 |
| FBExtAp：复制失败；或复制成功、设置分组失败 | 前一种情况应没有分组调用。后一种情况外层返回第二步错误，目标配置已经存在；用有权账号回查目标编号与实际分组。业务允许续做时，核实目标属于本次请求后仅重做分组。 |
| 超时、断网或回包丢失 | 结果未知。保留业务编号并回查；同编号的已有数据本身不能证明归属于本次请求。自动重试需要有可验证的幂等契约。 |
| 业务要求所有步骤一起成功或一起失败 | 若数据同域且允许纳入同一事务，在 FBLibrary 设计一个根命令，一次完成所有写入并向上传播失败，页面只经一个公开入口调用它。验收应制造第二步失败并检查第一步也已回滚。 |

### Reading Function 的代码生成与项目接入

**设计建议：** 以独立应用按工作中心查询相邻库区为例，用 ListRelatedZones 展示模型、生成目录、查询逻辑和请求。

**首次建模先选 POM。** 已有 App 时打开持有函数的 `.pmproj`。空目录起步时，独立 App 用目标 OP 版本的 App 模板，扩展则用 App 扩展模板并绑定宿主包及版本。核对 `Model/Project.config` 和 `.pmproj` 的模型身份，在 `Model/ReadingFunction/ReadingFunction.ul` 追加声明，并检查该路径已列为模型工程的 `Content`。沿用目标工程的 DSL 版本，由 Studio 生成新元素标识。下面以两个教学函数分别贯穿模型、Handler 和页面。

| 用例 | 声明及生成函数的 POM | 查询类型来源 | 页面服务及公开名 |
|---|---|---|---|
| 按选中的工作中心列出库区 | `SettingsApp.POMModel`，`Pom / Project` | 确认设备和图关系已通过 `ENTITYLINK` 纳入本 App POM，使用其 PublicModel 的具体类 | `SettingsApp / ListRelatedZones` |
| 按宿主页面选中的工单列出工序 | `DemoStepsExApp.POMModel`，`PomExtension / ExtendedProject` | 扩展引用的宿主 PICore PublicModel 提供 `WorkOrderOperation` | `PICore / DemoStepsExApp_ListOrderSteps` |

发布前构建 POM、读取函数类库及引用两者的 Installer。部署对应 App 包或扩展包后，在各自的 `/sit-svc/Application/<服务名>/odata/$metadata` 核对函数公开名。

#### 由声明选择实现类库

查目标模型 `Model/ReadingFunction/ReadingFunction.ul` 的 `READING FUNCTION` 源名，再选持有该模型的类库。查询实体来自哪个功能块、页面在哪个 App 调用，都不足以确定实现文件放在哪。

| 本次需求 | 实现文件落点 |
|---|---|
| FBApp 自有函数 | 独立 App 的 `<App>.ReadingFunctionHandler/<POM项目名>/ReadingFunctions/`。两个文件的命名空间均为该 POM 的 `.ReadingFunctions`。 |
| FBExtAp 新声明的函数 | 扩展自己的 `<扩展>.ReadingFunctionHandler/<扩展POM项目名>/ReadingFunctions/`。函数契约来自扩展 POM，查询实体按来源引用宿主或扩展的 `.DataModel.ReadingModel`。公开名在宿主服务的 `$metadata` 核对。 |
| 调用宿主或其他 App 已公开的函数 | 沿用已有读取入口；只增加调用方时，无需生成新的 Handler 文件对。 |

```text
Projects/SettingsApp/
├── SettingsApp.sln
└── SettingsApp/
    ├── SettingsApp.POMModel/
    │   ├── SettingsApp.POMModel.pmproj
    │   └── Model/
    │       ├── ReadingFunction/ReadingFunction.ul   ← 函数名、INPUT、OUTPUT
    │       └── DataModel/DataModel.ul               ← 本例查询的两个实体链接
    └── SettingsApp.ReadingFunctionHandler/         ← 实现读取函数的 C# 类库
        ├── SettingsApp.ReadingFunctionHandler.csproj
        └── SettingsApp.POMModel/ReadingFunctions/
            ├── ListRelatedZonesHandler.cs          ← 在这里写查询
            └── ListRelatedZonesHandlerExecution.cs ← 平台调用入口
```

`Model/ReadingFunction/ReadingFunction.ul` 定义输入和至少一个输出。输出引用设备配置的编号和名称类型。`StorageZoneName` 与示例中的返回类型保持一致。模型元素标识和引用标识已省略，由 Studio 根据目标模型和已引用类型生成。

```text
READING FUNCTION ListRelatedZones
INPUT
    [Optional]
    [Length = 255]
    WorkCenterNId AS string
OUTPUT
    [Optional]
    [Length = Max]
    StorageZoneNId AS Siemens.SimaticIT.MasterData.EQU_MS.MSModel.DataModel.EquipmentConfiguration.NId
    StorageZoneName AS Siemens.SimaticIT.MasterData.EQU_MS.MSModel.DataModel.EquipmentConfiguration.Name
```

#### 生成或复用 Handler 文件对

以 UL 源名在**整个目标类库**搜索 `ListRelatedZonesHandlerShell`、两种文件名和 `.csproj` 的编译项。类名、命名空间及函数输入输出以当前模型为准。两份代码是同一个 partial 类，`Platform` 字段只由执行文件声明一次。

| 工作区状态 | 模型应执行的动作 |
|---|---|
| 有 Project Studio 工具链，新函数尚无源文件 | 先生成声明函数的 `.pmproj`，取得本版 `.ReadingFunctions.dll` 和模板。随后在对应的 **ReadingFunctionHandler** 类库通过“从模型导入命令”选择该读取函数。检查实际落位的两份文件，再填业务方法。 |
| 只有源码，已确定 UL 契约 | 沿用同一类库中同类读取函数的模板，按下例写出缺少的文件与编译项。函数类型及嵌套的 `.FunctionResponse` 由模型程序集提供。未取得该程序集时仍可完成源码接线，交付时标明构建依赖。 |
| 已有一份或两份文件 | 保留现有业务逻辑和业务子目录。缺执行文件就补分派；缺业务文件就按执行壳已有的目标方法名、参数和返回类型补入口。两份都在时只修任务涉及的代码或漏掉的编译项。 |
| UL 输入或输出已变化 | 刷新模型契约，对照生成的输入属性和结果行成员调整查询与赋值。复核现有执行壳的强转和类型注册；只有签名或类型归属变化时才需调整相应接线。 |

**业务文件 `ListRelatedZonesHandler.cs`**。业务入口接收模型生成的函数类型，用 `Platform.ProjectionQuery<T>()` 读 POM 已导入的实体。每行映射为契约的嵌套输出类型，再通过泛型响应的 `Data` 返回。空输入或无匹配项均返回空集合。

**设计建议：** 这是一个需要两次查询的关联示例。仅在已确认工作中心的关联数有界、导航字段可投影、目标提供程序能翻译小集合 `Contains` 时采用。第一步只取目标编号，第二步保留查询供 OData 继续处理。示例上限 100 条链接仅用于演示超限保护，按目标规模调整。无法确认翻译或规模时，优先使用已验证的关联读模型，直接按工作中心编号过滤。普通单表查询参照下方工序示例。

```csharp
using System.Linq;
using Siemens.SimaticIT.Handler;
using Siemens.SimaticIT.Unified;
using Siemens.SimaticIT.Unified.Common;
using Siemens.SimaticIT.Unified.Common.Information;
using Demo.Integration.SettingsApp.SettingsApp.POMModel.DataModel.ReadingModel;

namespace Demo.Integration.SettingsApp.SettingsApp.POMModel.ReadingFunctions
{
    /// <summary>
    /// 按工作中心查询关联库区。
    /// </summary>
    [Handler(HandlerCategory.BasicMethod)]
    public partial class ListRelatedZonesHandlerShell
    {
        /// <summary>
        /// 返回授权范围内与工作中心关联的库区。
        /// </summary>
        [HandlerEntryPoint]
        private FunctionResponse<ListRelatedZones.FunctionResponse> ListRelatedZonesHandler(
            ListRelatedZones readingFunction)
        {
            var center = readingFunction.WorkCenterNId;
            if (string.IsNullOrWhiteSpace(center))
            {
                return new FunctionResponse<ListRelatedZones.FunctionResponse>()
                {
                    Data = Enumerable.Empty<ListRelatedZones.FunctionResponse>().AsQueryable()
                };
            }

            var maxLinks = 100;
            var fetchCount = maxLinks + 1;
            var keys = Platform.ProjectionQuery<EquipmentGraphLinkConfiguration>()
                .Where(link => link.Source.EquipmentConfigurationNId == center)
                .OrderBy(link => link.Id)
                .Take(fetchCount)
                .Select(link => link.Destination.EquipmentConfigurationNId)
                .ToList();
            if (keys.Count > maxLinks)
            {
                throw new System.InvalidOperationException("关联数量超过示例查询上限。");
            }

            var destinations = keys.Where(key => !string.IsNullOrWhiteSpace(key)).Distinct().ToList();
            if (destinations.Count == 0)
            {
                return new FunctionResponse<ListRelatedZones.FunctionResponse>()
                {
                    Data = Enumerable.Empty<ListRelatedZones.FunctionResponse>().AsQueryable()
                };
            }

            var level = "StorageZone";
            var rows = Platform.ProjectionQuery<EquipmentConfiguration>()
                .Where(e => e.LevelNId == level)
                .Where(e => destinations.Contains(e.NId))
                .OrderBy(e => e.NId).ThenBy(e => e.Id)
                .Select(e => new ListRelatedZones.FunctionResponse()
                {
                    StorageZoneNId = e.NId,
                    StorageZoneName = e.Name
                });
            return new FunctionResponse<ListRelatedZones.FunctionResponse>() { Data = rows };
        }
    }
}
```

**执行文件 `ListRelatedZonesHandlerExecution.cs`**。平台通过 `GetReadingFunctionType()` 匹配函数类型。接口的 `Execute` 返回非泛型 `FunctionResponse`，把注入的读取上下文交给同一局部类，再强转并调用业务入口。

```csharp
using Siemens.SimaticIT.Unified;
using Siemens.SimaticIT.Unified.Common;

namespace Demo.Integration.SettingsApp.SettingsApp.POMModel.ReadingFunctions
{
    public partial class ListRelatedZonesHandlerShell : IReadingFunctionHandler
    {
        private IUnifiedSdkReadingFunction Platform;

        public FunctionResponse Execute(IUnifiedSdkReadingFunction unifiedSdk, IReadingFunction readingFunction)
        {
            this.Platform = unifiedSdk;
            return ListRelatedZonesHandler((ListRelatedZones)readingFunction);
        }

        public global::System.Type GetReadingFunctionType()
        {
            return typeof(ListRelatedZones);
        }
    }
}
```

#### 接入 ReadingFunctionHandler.csproj 并验证

以下摘自本例的显式编译项结构。编辑 `SettingsApp.ReadingFunctionHandler.csproj` 时，复用已有引用及其版本设置，只补缺项。`.ReadingFunctions.dll` 提供函数契约，`.PublicModel.dll` 提供本例的读模型；扩展读取宿主实体时还应核对宿主 PublicModel 的引用。

```xml
<ItemGroup>
  <Reference Include="Demo.Integration.SettingsApp.SettingsApp.POMModel.ReadingFunctions">
    <HintPath>..\SettingsApp.POMModel\bin\Demo.Integration.SettingsApp.SettingsApp.POMModel.ReadingFunctions.dll</HintPath>
  </Reference>
  <Reference Include="Demo.Integration.SettingsApp.SettingsApp.POMModel.PublicModel">
    <HintPath>..\SettingsApp.POMModel\bin\Demo.Integration.SettingsApp.SettingsApp.POMModel.PublicModel.dll</HintPath>
  </Reference>
  <Compile Include="SettingsApp.POMModel\ReadingFunctions\ListRelatedZonesHandler.cs" />
  <Compile Include="SettingsApp.POMModel\ReadingFunctions\ListRelatedZonesHandlerExecution.cs" />
</ItemGroup>
```

核对每份文件仅参与一次编译，`typeof`、`Execute` 的强转和业务入口均指向 UL 声明的同一函数。保留类库已有的平台 SDK 引用和输出配置。构建顺序为 POM 模型 → ReadingFunctionHandler 类库 → 引用该类库的 Installer。能部署时，按下文 GET 报文分别验证已知工作中心和空白编号，核对输出字段名及空集合。只有源码时，分别报告已核对的契约、编译项和待实测项。

#### FBExtAp 首次开发：读取宿主工单的工序

**设计建议：** 在扩展 POM 的 `Model/ReadingFunction/ReadingFunction.ul` 中声明下列教学函数。页面传入所选工单的 Id，列表显示工序编号，行键使用工序 Id。

```text
READING FUNCTION DemoStepsExApp_ListOrderSteps
INPUT
    WorkOrderId AS Guid
OUTPUT
    Id AS Guid
    [Optional]
    [Length = 255]
    StepNId AS string
```

生成 `DemoStepsExApp.POMModel.pmproj`，将模板导入扩展自己的 `DemoStepsExApp.ReadingFunctionHandler` 类库。在类库的 `DemoStepsExApp.POMModel/ReadingFunctions/` 下生成或复用 `DemoStepsExApp_ListOrderStepsHandler.cs` 和 `DemoStepsExApp_ListOrderStepsHandlerExecution.cs`。两份文件共用命名空间 `Demo.PICoreEx.PICore.DemoStepsExApp.POMModel.ReadingFunctions`。业务文件沿用独立 App 示例中的 SDK 引用和入口特性，查询类型取自宿主。

```csharp
using HostRead = Siemens.SimaticIT.UAPI.PICore.PICore.PIPOMModel.DataModel.ReadingModel;

// 以下方法位于扩展的 DemoStepsExApp_ListOrderStepsHandlerShell 中。
/// <summary>
/// 按工单读取宿主模型中的工序。
/// </summary>
[HandlerEntryPoint]
private FunctionResponse<DemoStepsExApp_ListOrderSteps.FunctionResponse> DemoStepsExApp_ListOrderStepsHandler(
    DemoStepsExApp_ListOrderSteps readingFunction)
{
    var orderId = readingFunction.WorkOrderId;
    var rows = Platform.ProjectionQuery<HostRead.WorkOrderOperation>()
        .Where(step => step.WorkOrder_Id == orderId)
        .OrderBy(step => step.NId).ThenBy(step => step.Id)
        .Select(step => new DemoStepsExApp_ListOrderSteps.FunctionResponse()
        {
            Id = step.Id,
            StepNId = step.NId
        });
    return new FunctionResponse<DemoStepsExApp_ListOrderSteps.FunctionResponse>() { Data = rows };
}
```

复用前例的执行文件结构，将 `GetReadingFunctionType()` 中的 `typeof`、`Execute` 中的强转和业务方法名都换成扩展的函数。检查扩展 `.csproj` 已编译上述两个文件，并引用扩展模型输出的 `.ReadingFunctions.dll` 及宿主包中的 `Siemens.SimaticIT.UAPI.PICore.PICore.PIPOMModel.PublicModel.dll`。扩展 Installer 须包含这次构建的 POM 和处理类库。用有工序的工单验证只返回该工单的行，再用无匹配工序的 Id 验证空集合。

#### 页面如何绑定和调用

**设计建议：** 示例中， 独立 App 的库区选择器从表单的工作中心取编号；扩展的工单页面从主列表所选行取 Id。以下用教学名称展示两处 `.mdui` 局部配置。第一段放在独立 App 的库区选择字段上，工作中心变化时重新装载选项。

```json
{
  "displayProperty": "StorageZoneName",
  "valueProperty": "StorageZoneNId",
  "reloadOnChange": true,
  "readingFunctionRef": {
    "app": "SettingsApp",
    "functionName": "ListRelatedZones",
    "params": {"WorkCenterNId": "action.fields.WorkCenter.NId"},
    "fullInfo": "Demo.Integration.SettingsApp.SettingsApp.POMModel.ReadingFunctions.ListRelatedZones"
  }
}
```

第二段放在扩展的工序明细内容上。这里主列表内容名为 `Master`，明细列绑定函数输出的 `Id`、`StepNId`。取消主选择时清空明细，选中有效工单时再发送必填参数。

```json
{
  "readingFunctionRef": {
    "app": "PICore",
    "functionName": "DemoStepsExApp_ListOrderSteps",
    "params": {"WorkOrderId": "contents.Master.selectedItem.Id"},
    "fullInfo": "Demo.PICoreEx.PICore.DemoStepsExApp.POMModel.ReadingFunctions.DemoStepsExApp_ListOrderSteps"
  }
}
```

**自定义 AngularJS 页。** 以下为读取函数 API 示例。正式页面由 Screen 服务封装远程 read 调用，控制器构造参数、处理结果、更新选项与明细，快速切换时仅采纳当前选择的结果。

```js
function readRows(backendService, request) {
    return backendService.read(request).then(function (result) {
        if (!result || result.succeeded === false || !Array.isArray(result.value)) {
            throw new Error('读取函数未返回有效的行集合');
        }
        return result.value;
    });
}

function loadZones(backendService, workCenterNId) {
    return readRows(backendService, {
        appName: 'SettingsApp', functionName: 'ListRelatedZones',
        params: {WorkCenterNId: workCenterNId}
    });
}

function loadOrderSteps(backendService, workOrderId) {
    return readRows(backendService, {
        appName: 'PICore', functionName: 'DemoStepsExApp_ListOrderSteps',
        params: {WorkOrderId: workOrderId}
    });
}
```

`.mdui` 参数中的表达式由页面求值。手写 JS 直接给 `params` 传对象，运行库会序列化并编码为 GET 的 `@x` 参数。独立 App 的 GET 见下一节；扩展的请求如下。排查时依次核对目标服务元数据、网络请求解码后的参数、执行壳注册类型及响应 `value` 的字段。403 应显示为权限失败。

```http
GET /sit-svc/Application/PICore/odata/DemoStepsExApp_ListOrderSteps(function=@x)?@x=%7B%22WorkOrderId%22%3A%2240000000-0000-4000-8000-000000000001%22%7D
```

### OData 请求与响应

报文以独立 App `SettingsApp` 的配置实体为例。POST 使用教学发布名 `AddConfiguration`，读取函数使用教学名 `ListRelatedZones`。实际联调时先查询已部署 App 的元数据，并使用已认证会话和专用测试数据。

**读取元数据和实体。** 先从元数据确认 App 公开的名称，再用 `$select` 指定要读取的字段。

```http
GET /sit-svc/Application/SettingsApp/odata/$metadata
```

```http
GET /sit-svc/Application/SettingsApp/odata/ConfigurationEntry?$select=Id,NId&$top=1
```

**调用 Command。** 路径末尾使用 App 发布别名，参数放在小写的 `command` 内。这里的 `Timeout` 对应 `bigint`，按数值传递。

```http
POST /sit-svc/Application/SettingsApp/odata/AddConfiguration
Content-Type: application/json

{"command":{"NId":"CRUD-CHECK-01","Name":"联调配置","Timeout":60}}
```

先检查 HTTP 状态，再检查命令响应中的 `Succeeded`。本例成功时读取 `Id` 并回查同一条配置；失败时记录平台错误及请求标识。

**调用 Reading Function。** 将输入 `{"WorkCenterNId":"WC-01"}` 序列化为 JSON，做一次 URL 编码后赋给 `@x`。使用 GET，请求参数全部在 URL 中。

```http
GET /sit-svc/Application/SettingsApp/odata/ListRelatedZones(function=@x)?@x=%7B%22WorkCenterNId%22%3A%22WC-01%22%7D
```

用有已知库区的工作中心核对响应集合 `value` 中的 `StorageZoneNId` 和 `StorageZoneName`。对同一函数传空白编号时，本例 Handler 返回空集合。

## 单表 CRUD

普通页面以公开实体读取列表、详情和提交结果。先对照[样例交接清单](assets/TestEquipment.json)列明 GET 所需字段与三个写入口，再填写下文模板。样例的软停用、Reason 与版本规则只在工程契约一致时复用。

### ConfigurationEntry 的单条读写

**设计建议：** 示例由 SettingsLibrary.OPModel 声明配置条目。假设独立应用已导入实体，通过别名公开单条和批量写命令。下表只说明单条命令的映射。删除、并发和各操作的返回字段按目标契约确定。

| 操作 | 教学公开名与源 Handler 行为 | 测试数据的回查 |
|---|---|---|
| 新增 | POST `AddConfiguration`。传 `NId="CRUD-CHECK-01"`、`Sequence="020"`、`Timeout=60`。同域 Handler 以当前用户设置 Creator、Submit 并返回 Id。NId 是逻辑键。 | 记录响应 Id。按该 Id 从 App EntitySet 读 `Id,NId,Sequence,Timeout`，预期为原编号、字符串 020、数值 60。 |
| 查询 | App 的 OData 入口是 `ConfigurationEntry`。App Handler 读 POM 时使用无 I 的投影类；功能块内需看到本事务修改时使用 `Query<IConfigurationEntry>()`。 | 列表按需选择字段；凭据字段不应出现在列表或联调日志。 |
| 修改 | POST EditConfigurationEntry。按 Id 查询，验证存在性、权限、当前状态及版本后更新可编辑字段。 | 验证缺失标识、记录不存在、版本冲突及修改成功回读。 |
| 删除 | POST RemoveConfigurationEntry。明确物理删除或逻辑停用的契约。 | 按删除语义回查记录是否已删除或停用，验证重复请求处理。 |

**设计建议：** 明确建模字段保留、替换与清空语义。并发更新时由服务端在事务中执行可验证的版本检查。

### 同一条配置从 FBApp 和 FBExtAp 调用

**设计建议：** 假设 SettingsApp 已发布实体与写别名。以公开实体集回读，App 内的复合命令读取 AppRead.ConfigurationEntry，向该 App 提交别名进入对应的源命令。

**通用规则：** 独立 App 的别名不会自动成为另一宿主的写入口。扩展需核实来源包引用、实体链接和公开动作。

**设计建议：** 若需在 `PICore` 宿主管理同一份配置，先查宿主元数据和宿主 PublicModel。若已公开同一来源实体，可复用宿主的公开名及其生成类。若缺少它，在扩展中引用包含该实体及命令的功能块版本，再为它建立链接。写入口单独核对。以下演示宿主尚缺这些入口时，扩展 DataModel 和 Alias 各自需要的声明（省略 Studio 标识）。

```text
ENTITYLINK DemoStepsExApp_ConfigEntry TO Demo.Integration.OperationalData.SettingsLibrary.OPModel.DataModel.ConfigurationEntry
```

```text
PUBLISH COMMAND Demo.Integration.OperationalData.SettingsLibrary.OPModel.Commands.CreateConfigurationEntry AS DemoStepsExApp_AddConfigEntry
PUBLISH COMMAND Demo.Integration.OperationalData.SettingsLibrary.OPModel.Commands.UpdateConfigurationEntry AS DemoStepsExApp_EditConfigEntry
PUBLISH COMMAND Demo.Integration.OperationalData.SettingsLibrary.OPModel.Commands.DeleteConfigurationEntry AS DemoStepsExApp_RemoveConfigEntry
```

假设上述公开名已在 `/sit-svc/Application/PICore/odata/$metadata`中确认，新增请求如下。将响应 Id 替换到回查请求中。若查询位于扩展 Handler，泛型取自扩展 POM 的 `DataModel.ReadingModel.DemoStepsExApp_ConfigEntry`。

```http
POST /sit-svc/Application/PICore/odata/DemoStepsExApp_AddConfigEntry
Content-Type: application/json

{"command":{"NId":"EXT-CHECK-01","Sequence":"020","Timeout":60}}
```

```http
GET /sit-svc/Application/PICore/odata/DemoStepsExApp_ConfigEntry?$filter=Id%20eq%2010000000-0000-4000-8000-000000000001&$select=Id,NId,Sequence,Timeout
```

两个服务的别名指向同一组功能块命令。在两个入口均已部署且账号有权的条件下，用扩展新增、用独立 App 按返回 Id 回查，可验证读写指向同一条配置。随后用扩展修改、删除同一 Id，后台仍用同域的 `IConfigurationEntry`。若一次复合调用循环新增多条，第二条失败时应从事务外回查第一条；每次成功的根命令独立提交。

### Reason 的最小实现

**设计建议：** 本例约定 `ReasonApp` 管理原因代码。`NId` 创建后只读，`Name` 是必填显示名。以下是由 Studio 分配标识之前的模型声明和应填入对应生成壳的方法。目标系统应配置服务端操作授权和逻辑键唯一性。

`Demo.OperationalData.Reason.OPModel` 在 `Model/DataModel/DataModel.ul` 中定义 `Reason`，在 `Model/Command/Command.ul` 中定义三个写命令。

```text
[Securable]
ENTITY Reason
WITH
    [LogicalKey]
    [Mandatory]
    [Length = 64]
    NId AS string
    [Mandatory]
    [Length = 128]
    Name AS string
```

```text
[Protected]
COMMAND CreateReason
WITH
    [Length = 64]
    NId AS string
    [Length = 128]
    Name AS string
RESPONSE
    Id AS Guid

[Protected]
COMMAND RenameReason
WITH
    Id AS Guid
    [Length = 128]
    Name AS string

[Protected]
COMMAND DeleteReason
WITH
    Id AS Guid
```

在 App 的 `Model/DataModel/DataModel.ul` 中导入实体。这里摘出链接声明；实际导入项还带自己的 `@Guid`，以及 `@GuidRef(来源模型 Guid, 来源实体 Guid)`。后者第二项取实体的 `@Guid`，与实体主键标识 `@GuidId` 分清。

```text
ENTITYLINK Reason TO Demo.OperationalData.Reason.OPModel.DataModel.Reason
```

在同一 App 的 `Model/Alias/Alias.ul` 中发布已经实现的源命令。只实现新增时只取第一条。

```text
PUBLISH COMMAND Demo.OperationalData.Reason.OPModel.Commands.CreateReason AS AddReason
PUBLISH COMMAND Demo.OperationalData.Reason.OPModel.Commands.RenameReason AS EditReason
PUBLISH COMMAND Demo.OperationalData.Reason.OPModel.Commands.DeleteReason AS RemoveReason
```

假设此示例的功能块模型项目叫 `Reason.OPModel`，类库叫 `Reason.CommandHandler`，导入三个命令后，在 `Reason.CommandHandler/Reason.OPModel/Commands/` 下分别维护 `CreateReasonHandler.cs`、`RenameReasonHandler.cs`、`DeleteReasonHandler.cs`。下面并列展示三个文件各自的业务入口；实际填写时沿用各文件已有的特性和方法签名，只替换方法体。`platform` 由执行壳初始化，实体接口、命令与响应由模型程序集提供。

```csharp
/// <summary>
/// 创建原因代码，拒绝重复编号。
/// </summary>
[HandlerEntryPoint]
private CreateReason.Response CreateReasonHandler(CreateReason command)
{
    var key = command.NId?.Trim();
    var name = command.Name?.Trim();
    if (string.IsNullOrEmpty(key) || key.Length > 64 ||
        string.IsNullOrEmpty(name) || name.Length > 128)
    {
        return new CreateReason.Response(new ExecutionError(ExampleErrorCodes.InvalidReasonFields, "代码或名称无效"));
    }

    if (platform.Query<IReason>().Any(x => x.NId == key))
    {
        return new CreateReason.Response(new ExecutionError(ExampleErrorCodes.DuplicateReasonCode, "代码已存在"));
    }

    IReason entity = platform.Create<IReason>();
    entity.NId = key;
    entity.Name = name;
    platform.Submit(entity);
    return new CreateReason.Response() { Id = entity.Id };
}

/// <summary>
/// 修改原因名称，保留原编号。
/// </summary>
[HandlerEntryPoint]
private RenameReason.Response RenameReasonHandler(RenameReason command)
{
    var name = command.Name?.Trim();
    if (string.IsNullOrEmpty(name) || name.Length > 128)
    {
        return new RenameReason.Response(new ExecutionError(ExampleErrorCodes.MissingReasonName, "名称无效"));
    }

    var id = command.Id;
    var entity = platform.Query<IReason>().Where(x => x.Id == id).SingleOrDefault();
    if (entity == null)
    {
        return new RenameReason.Response(new ExecutionError(ExampleErrorCodes.ReasonMissing, "记录不存在"));
    }

    entity.Name = name;
    platform.Submit(entity);
    return new RenameReason.Response();
}

/// <summary>
/// 删除指定原因，记录不存在时按重复请求处理。
/// </summary>
[HandlerEntryPoint]
private DeleteReason.Response DeleteReasonHandler(DeleteReason command)
{
    var id = command.Id;
    var entity = platform.Query<IReason>().Where(x => x.Id == id).SingleOrDefault();
    if (entity != null)
    {
        platform.Delete(entity);
    }

    return new DeleteReason.Response();
}
```

| ReasonApp 入口 | 查询字段或命令参数 | 示例预期 |
|---|---|---|
| Reason | 查询字段 Id、NId、Name | 返回授权范围内的记录 |
| AddReason | 单条 `{"NId":"R01","Name":"换线"}` | 成功返回 Id；重复代码返回业务错误 |
| EditReason | 单条 `{"Id":"10000000-0000-4000-8000-000000000001","Name":"换型"}` | 更新 Name；Id 不存在时返回错误 |
| RemoveReason | 单条 `{"Id":"10000000-0000-4000-8000-000000000001"}` | 本例允许重复删除同一 Id；有关联保护的业务须在服务端另行校验 |

首次创建的完整请求如下。回查示例中的 Guid 应替换成响应返回的 Id，更新和删除也使用该值。

```http
POST /sit-svc/Application/ReasonApp/odata/AddReason
Content-Type: application/json

{"command":{"NId":"R01","Name":"换线"}}
```

```http
GET /sit-svc/Application/ReasonApp/odata/Reason?$filter=Id%20eq%2010000000-0000-4000-8000-000000000001&$select=Id,NId,Name
```

### 单表的重试、更新与删除语义

**设计建议：** 对 `Reason` 字典约定以下行为。测试用账号和业务范围在服务端确定。

| 场景 | Reason 示例约定与可观察结果 |
|---|---|
| 列表与详情 | 列表取 `Id,NId,Name`，按 `NId,Id` 稳定排序并分页。点编辑时按 Id 重读授权范围内的详情；记录已删除或已失去访问权时停止编辑。要求防覆盖时随详情返回预期版本。 |
| 创建超时 | 模拟服务端已建成 R01、客户端未收到响应。人工维护可按 NId 回查并核对输入；已有同名行本身无法证明是本次请求创建的。若接口须自动重试并返回同一结果，另行建模请求标识，同一标识和相同内容重放原结果，同一标识而内容不同则拒绝；请求记录与业务结果在同一事务保存。 |
| 编辑字段 | `RenameReason` 仅改 Name，缺失、null 或空白均返回校验错误，NId 只读。另行设计可清空的字段时，约定“未提交”与“显式清空”的传输方式；若生成的参数类型无法区分二者，使用独立清空操作或显式更新标志。过期写入按“权限、唯一性与并发”中的双会话场景验证。 |
| 删除与引用 | 当前 `DeleteReason` 演示可重复删除。若配置被历史业务引用且业务要求保留，服务端必须在授权和一致性检查下拒绝删除或执行已建模的停用操作。分别测试“有引用，仍可回查”和“已删除，再次请求”两个结果。 |

## 主从 CRUD

### 首次开发：保存一张登记单并回读明细

**设计建议：** 本例新建教学模型 `EntrySheet`（登记单）和 `EntryLine`（明细）。约定每张单有唯一编号、至少一条有名称的明细，行序由服务端按提交顺序分配。使用独立 FBApp，功能块持有整单的唯一写事务。以下文件片段省略 Studio 分配的元素标识，所有业务方法均使用教学名。

#### 两个模型工程如何接起来

用功能块模板建立 `Entry.OPModel`（前缀 `Demo`，域 `OperationalData`），或将声明加入目标域已有模型并统一替换全名。在工程的 `Model/DataModel/DataModel.ul` 声明以下实体。父导航 `Sheet` 存在于子实体，反向集合为 `EntrySheet.Lines`。

```text
[Securable]
ENTITY EntrySheet
WITH
    [LogicalKey]
    [Mandatory]
    [Length = 64]
    NId AS string

[Securable]
ENTITY EntryLine
WITH
    [Mandatory]
    Position AS int
    [Mandatory]
    [Length = 128]
    Label AS string
    [OneToMany BackNavigation = EntrySheet.Lines OnDeleteCascade Simple]
    Sheet AS Demo.OperationalData.Entry.OPModel.DataModel.EntrySheet
```

在功能块的 `Model/Type/Type.ul` 定义一次行输入类型，在 `Model/Command/Command.ul` 定义原子创建命令。输入行只携带业务值。Id、父导航和行序由服务端产生。

```text
PARAMETERTYPE EntryLineInput
WITH
    [Length = 128]
    Label AS string
```

```text
[Protected]
COMMAND CreateEntrySheet
WITH
    [Length = 64]
    NId AS string
    Lines AS list of Demo.OperationalData.Entry.OPModel.Types.EntryLineInput
RESPONSE
    Id AS Guid
```

生成模型、导入并实现功能块 Handler，构建功能块 Installer。独立 App `EntryApp` 使用 `EntryApp.POMModel`（本例模型全名 `Demo.EntryApp.EntryApp.POMModel`），引用本次功能块包。在 POM 中导入两端实体并公开所需字段和导航；以下分别是 App **DataModel** 和 **Alias** 文件的声明。

```text
ENTITYLINK EntrySheet TO Demo.OperationalData.Entry.OPModel.DataModel.EntrySheet
ENTITYLINK EntryLine TO Demo.OperationalData.Entry.OPModel.DataModel.EntryLine
```

```text
PUBLISH COMMAND Demo.OperationalData.Entry.OPModel.Commands.CreateEntrySheet AS AddEntrySheet
```

在 App 的 `Model/Command/Command.ul` 定义页面提交入口。它直接引用功能块的行参数类型，所以行列表可传给内层命令。若目标工程已定义另一种 UI 参数类型，需要逐行映射。外层和内层各有自己的响应类型，两处均需声明 `Id`。

```text
[Composite]
[Protected]
COMMAND SubmitEntrySheet
WITH
    [Length = 64]
    NId AS string
    Lines AS list of Demo.OperationalData.Entry.OPModel.Types.EntryLineInput
RESPONSE
    Id AS Guid
```

在同一 App 的 `Model/ReadingFunction/ReadingFunction.ul` 声明回读契约。输入是刚保存的表头 Id，每个输出行同时带表头和明细的标识。

```text
READING FUNCTION ReadEntryLines
INPUT
    SheetId AS Guid
OUTPUT
    SheetId AS Guid
    LineId AS Guid
    Position AS int
    [Length = 128]
    Label AS string
```

#### 生成三个 Handler，沿同一张单核对类型

使用前文对应的文件对样板，在下列目录为**每个源名**生成或复用 `<源名>Handler.cs` 和 `<源名>HandlerExecution.cs`。三个业务入口如下；执行壳沿用各自接口和模型生成的类型。

| 源名 | 类库及其业务文件目录 | 执行壳注册类型与上下文 |
|---|---|---|
| `CreateEntrySheet` | `Entry.CommandHandler/Entry.OPModel/Commands/` | 功能块 `.Commands.CreateEntrySheet`，`ICommandHandler / IUnifiedSdk` |
| `SubmitEntrySheet` | `EntryApp.CommandHandler/EntryApp.POMModel/Commands/` | App `.Commands.SubmitEntrySheet`，`ICompositeCommandHandler / IUnifiedSdkComposite` |
| `ReadEntryLines` | `EntryApp.ReadingFunctionHandler/EntryApp.POMModel/ReadingFunctions/` | App `.ReadingFunctions.ReadEntryLines`，`IReadingFunctionHandler / IUnifiedSdkReadingFunction` |

在每个目标类库的 `.csproj` 中核对这两份文件都参与编译。显式列出源文件的工程按同目录已有的 `Compile Include` 和嵌套方式接入。重新导入模型后，复用已有文件对，按新契约核对执行壳签名，保留业务文件里的实现。`AddEntrySheet` 是指向功能块命令的发布别名，实际执行第一行的 Handler。

**普通 Command。** 所有调用方都经过功能块校验。逻辑键需在提交处保证唯一。实体创建、父子挂接和提交发生在同一根命令，任一写入失败须让根命令失败。

```csharp
using WriteModel = Demo.OperationalData.Entry.OPModel.DataModel;

// CreateEntrySheetHandlerShell 内；沿用普通命令模板及 System.Linq。
/// <summary>
/// 校验并提交登记单和明细。
/// </summary>
[HandlerEntryPoint]
private CreateEntrySheet.Response CreateEntrySheetHandler(CreateEntrySheet command)
{
    var nid = command.NId?.Trim();
    if (string.IsNullOrEmpty(nid) || nid.Length > 64 ||
        command.Lines == null || !command.Lines.Any() ||
        command.Lines.Any(row => row == null || string.IsNullOrWhiteSpace(row.Label) || row.Label.Length > 128))
    {
        return new CreateEntrySheet.Response(new ExecutionError(ExampleErrorCodes.InvalidSheetFields, "请填写编号和明细名称"));
    }

    if (platform.Query<WriteModel.IEntrySheet>().Any(sheet => sheet.NId == nid))
    {
        return new CreateEntrySheet.Response(new ExecutionError(ExampleErrorCodes.DuplicateSheetNumber, "登记单编号已存在"));
    }

    WriteModel.IEntrySheet sheet = platform.Create<WriteModel.IEntrySheet>();
    sheet.NId = nid;
    platform.Submit(sheet);
    var position = 0;
    foreach (var input in command.Lines)
    {
        WriteModel.IEntryLine line = platform.Create<WriteModel.IEntryLine>();
        line.Sheet = sheet;
        line.Position = ++position;
        line.Label = input.Label.Trim();
        platform.Submit(line);
    }

    return new CreateEntrySheet.Response() { Id = sheet.Id };
}
```

**复合 Command。** 页面进入 `SubmitEntrySheet`，内部一次调用 `AddEntrySheet`。功能块已负责整单事务。复合层把错误或成功后的表头 Id 传回页面。如果页面可以按同一契约直接调用公开别名，业务上可省去这层转发。

```csharp
using ChildWrites = Demo.EntryApp.EntryApp.POMModel.Commands.Published;

/// <summary>
/// 调用登记单写入命令并返回单据标识。
/// </summary>
[HandlerEntryPoint]
private SubmitEntrySheet.Response SubmitEntrySheetHandler(SubmitEntrySheet command)
{
    var request = new ChildWrites.AddEntrySheet() { NId = command.NId, Lines = command.Lines };
    var saved = platform.CallCommand<ChildWrites.AddEntrySheet, ChildWrites.AddEntrySheet.Response>(request);
    if (!saved.Succeeded)
    {
        return new SubmitEntrySheet.Response(saved.Error);
    }

    return new SubmitEntrySheet.Response() { Id = saved.Id };
}
```

**Reading Function。** 这里用 App 生成的具体类。先确认子实体父键在生成的 PublicModel 中名为 `Sheet_Id`；若导入时改过导航名，按实际生成名调整。先按表头 Id 在服务端缩小范围，再映射输出行。

```csharp
using AppRead = Demo.EntryApp.EntryApp.POMModel.DataModel.ReadingModel;

/// <summary>
/// 按行号和标识稳定排序，读取登记单明细。
/// </summary>
[HandlerEntryPoint]
private FunctionResponse<ReadEntryLines.FunctionResponse> ReadEntryLinesHandler(ReadEntryLines readingFunction)
{
    var sheetId = readingFunction.SheetId;
    var rows = Platform.ProjectionQuery<AppRead.EntryLine>()
        .Where(line => line.Sheet_Id == sheetId)
        .OrderBy(line => line.Position).ThenBy(line => line.Id)
        .Select(line => new ReadEntryLines.FunctionResponse()
        {
            SheetId = sheetId,
            LineId = line.Id,
            Position = line.Position,
            Label = line.Label
        });
    return new FunctionResponse<ReadEntryLines.FunctionResponse>() { Data = rows };
}
```

构建前检查三个项目各包含一对文件。功能块类库需要事务实体、命令及参数类型程序集；App 命令类库需要 POM 命令契约及被引用的功能块参数类型；读取函数类库需要 POM 的 ReadingFunctions 和 PublicModel。在相应 Installer 中核对模型及实际使用的类库。App 部署后从 `/sit-svc/Application/EntryApp/odata/$metadata` 查 `SubmitEntrySheet`、`AddEntrySheet`、`ReadEntryLines` 及其行类型。按场景配置服务端读写权限，内层别名也是可直接调用的入口。

#### 页面只保存一次，随后按返回 Id 回读

```http
POST /sit-svc/Application/EntryApp/odata/SubmitEntrySheet
Content-Type: application/json

{"command":{"NId":"S-01","Lines":[{"Label":"首检"},{"Label":"复核"}]}}
```

假设响应 Id 为 `10000000-0000-4000-8000-000000000001`，后续读取请求为：

```http
GET /sit-svc/Application/EntryApp/odata/ReadEntryLines(function=@x)?@x=%7B%22SheetId%22%3A%2210000000-0000-4000-8000-000000000001%22%7D
```

在 Screen 中注入 `common.services.runtime.backendService` 作为 `api`。新建草稿时初始化 `vm.state = 'draft'`、`vm.nid = ''`、`vm.lines = []`。保存按钮仅在 `draft` 可用。收到明确的业务拒绝后，允许用户修正草稿并恢复为 `draft`。取得 `savedId` 后，“重新加载明细”按钮直接调用 `loadSavedLines`。命令响应从 `result.data` 取建模输出，读取函数从 `result.value` 取行集合。

```js
function loadSavedLines(api, vm) {
    return api.read({appName: 'EntryApp', functionName: 'ReadEntryLines',
        params: {SheetId: vm.savedId}}).then(function (result) {
        if (!result || result.succeeded === false || !Array.isArray(result.value))
            throw new Error('明细读取失败');
        vm.rows = result.value;
        vm.state = vm.rows.length ? 'loaded' : 'savedNoVisibleLines';
    }).catch(function (error) {
        vm.state = 'savedReadFailed';
        throw error;
    });
}

function saveSheet(api, vm) {
    if (vm.state !== 'draft') return;
    vm.state = 'saving';
    return api.invoke({appName: 'EntryApp', commandName: 'SubmitEntrySheet',
        params: {NId: vm.nid, Lines: vm.lines.map(function (row) { return {Label: row.Label}; })}
    }).then(function (result) {
        var data = result && result.data;
        if (data && data.Succeeded === false) {
            vm.state = 'rejected';
            throw new Error((data.Error && data.Error.ErrorMessage) || '登记单被拒绝');
        }
        if (!data || data.Succeeded !== true || !data.Id) {
            vm.state = 'checkByNumber';
            throw new Error('请按登记单编号核对保存结果');
        }
        vm.savedId = data.Id;
        vm.state = 'saved';
        return loadSavedLines(api, vm);
    }, function (error) {
        vm.state = 'checkByNumber';
        throw error;
    });
}
```

用同一账号创建两张不同编号的测试单。按第一张返回的 Id 查询，应只看到第一张的两行、行序 1 和 2，以及两个不同的明细 Id。保存时模拟第二行持久化失败，从事务外确认整张单无残留。POST 已成功但 GET 被拒绝或暂时无可见行时，保留 `savedId` 并单独重读。POST 超时或缺少 Id 时，先按逻辑编号和授权范围回查、比对草稿，确认归属后再决定后续动作；相同编号本身不能证明本次请求已成功。

### RecordMain 的父子导航与创建入口示例

**设计建议：** 以两级一对多为例，在子实体保存父导航。以下为关系片段，省略 Studio 生成的标识。

```text
    [OneToMany BackNavigation = RecordMain.RecordRows OnDeleteCascade Simple]
    RecordMain AS Demo.Tasks.OperationalData.RecordLibrary.OPModel.DataModel.RecordMain

    [OneToMany BackNavigation = RecordRow.RecordRowDetails OnDeleteCascade Simple]
    RecordRow AS Demo.Tasks.OperationalData.RecordLibrary.OPModel.DataModel.RecordRow
```

**设计建议：** 示例中，功能块的批量创建命令接收 `list of RecordMainParam`，单头、行、行明细的参数按 `Items` 嵌套。教学名为 `InsertRecordBatch`，请求的 `Items` 形状如下。该功能块 Handler 从 `platform.Principal.Identity.Name` 获取创建人，为子对象设置 `recordRow.RecordMain = recordMain` 和 `recordRowDetail.RecordRow = recordRow`，逐级 `Submit`。空行和空明细的处理、修改权限、状态与删除条件按目标业务确认。

```json
{"Items":[{"NId":"REC-01","Items":[{"NId":"ROW-01","Sequence":1,"Items":[{"NId":"D-01","Val":"A","Sequence":1}]}]}]}
```

**设计建议：** 假设 `RecordsApp` 通过 Alias 公开功能块的任务入口。教学中用 `SubmitTaskRecord` 表示功能块根命令，用 `AddTaskRows` 表示 App 发布别名。根命令接收 `TaskId + list of RecordRowParam`。功能块读取同域 TSK_OP 的 `ProjectionQuery<ITask>()`，从已存在任务参数取得 `WONId`、`WOPNId`，生成表头编号并包装行列表，然后依次调用同域的批量创建子命令（教学名 `InsertRecordBatch`）和平台命令 `CompleteTask`。示例任务 Id 须换为专用测试任务；同步成功只表示记录已提交并已请求完成，页面沿用同一个 TaskId 查询记录与任务终态。

```text
PUBLISH COMMAND Demo.Tasks.OperationalData.RecordLibrary.OPModel.Commands.SubmitTaskRecord AS AddTaskRows
```

```http
POST /sit-svc/Application/RecordsApp/odata/AddTaskRows
Content-Type: application/json

{"command":{"TaskId":"40000000-0000-4000-8000-000000000001","Items":[{"NId":"ROW-01","Sequence":1,"Items":[{"NId":"D-01","Val":"A","Sequence":1}]}]}}
```

这是由 App 别名进入功能块根命令的一次调用。两个同步子命令均检查 `Succeeded`；同步调用 CompleteTask 被拒绝时根命令返回约定的业务错误。事务验收应令创建成功后同步完成请求被拒绝，再从事务外核对本次新增的头、行、明细均无残留，任务也未被本次操作完成。自动编号或外部系统效果不能作为数据库回滚的判断依据。本例假设 `RecordMain.NId` 未声明 `[LogicalKey]`，创建入口不返回表头 Id，也未约定超时后重放同一结果。

若 CompleteTask 已受理，后续动作订阅失败或延迟时，记录可能已经提交。检查动作日志、记录和任务状态，禁止重新提交整单来追赶状态。教学服务 `RecordsApp / SaveTaskOutputs(TaskId, IsComplete, Parameters)` 只处理参数写入和可选的完成请求。使用 `AddTaskRows` 时由这一个入口负责请求完成，两条完成路径互斥。

### 查询、整单编辑与删除的契约缺口

**通用规则：** 发布写入别名不代表同时公开三层读模型或整单编辑和删除。逐项确认下列入口。

| 所需操作 | 如何落地 |
|---|---|
| 列表、详情 | 先将头、行、明细导入目标 POM，生成并核对实际实体集与导航名。按头 Id 查详情；若沿用模型名，可展开 `RecordRows` 及下级 `RecordRowDetails`。仅在部署元数据确有对应入口后交付 URL。 |
| 普通新增 | 需要独立于任务的新增时，另行确认是否发布受权的功能块创建命令；需要按 Id 回读时，在创建响应中建模返回标识。已有任务入口仅用于其任务用例。 |
| 整单编辑、整单删除 | 业务确认可改、可删的条件后，在 `RecordLibrary.OPModel` 定义相应 Command，导入同域 CommandHandler 并在目标 App 发布别名。更新、删除前在功能块用 `Query<IRecordMain>()` 读头，按父级约束查行和明细。通过权限、版本、归属及关联校验后才执行 Submit 或 Delete。 |

### 同一张主从单从 FBApp 和 FBExtAp 调用

**FBApp 的推演。** `RecordsApp` 的任务别名足以接收上面的 `TaskId + Items` 请求。根命令在功能块内部创建头、行、明细并请求完成任务，执行写入并不要求 App 已把三层实体导入 POM。若还要交付列表和详情，需单独导入并核对三层读模型。若按源名公开，App Handler 通过本 App 的 `DataModel.ReadingModel.RecordMain` 按头 Id 读取，导航名以该 App 的元数据为准。新设计的 `SaveRecord` 和整单删除也各自绑定一个同域根命令。

**设计建议：** 在 `PICore` 暴露同一任务用例时，先核对宿主已有的实体及命令。若缺少独立的写入口，只需在扩展 Alias 绑定同一个根命令。需要列表和详情时，复用宿主已公开的同来源类型，并为仍缺的类型补链接。下面演示三层均需补入的情形。

```text
ENTITYLINK DemoStepsExApp_RecordMain TO Demo.Tasks.OperationalData.RecordLibrary.OPModel.DataModel.RecordMain
ENTITYLINK DemoStepsExApp_RecordRow TO Demo.Tasks.OperationalData.RecordLibrary.OPModel.DataModel.RecordRow
ENTITYLINK DemoStepsExApp_RecordDetail TO Demo.Tasks.OperationalData.RecordLibrary.OPModel.DataModel.RecordRowDetail
```

```text
PUBLISH COMMAND Demo.Tasks.OperationalData.RecordLibrary.OPModel.Commands.SubmitTaskRecord AS DemoStepsExApp_AddTaskRows
```

部署该教学契约后，扩展调用方把前述任务报文原样 POST 到 `/sit-svc/Application/PICore/odata/DemoStepsExApp_AddTaskRows`。输入的 `Items` 元素是行参数 `RecordRowParam`。内部子命令才接收表头参数 `RecordMainParam`；POM 的头、行、明细读取类均只用于查询。假设导入后三层的公开名如上，在扩展复合命令内回查表头可写为：

```csharp
using ExtRead = Demo.PICoreEx.PICore.DemoStepsExApp.POMModel.DataModel.ReadingModel;

// taskId 来自已知测试任务。任务命令本身没有返回表头 Id。
var heads = platform.ProjectionQuery<ExtRead.DemoStepsExApp_RecordMain>()
    .Where(x => x.TaskId == taskId).Select(x => x.Id).ToList();
```

分别用独立 App 和宿主 App 的测试任务验收。调用前记录该任务的状态及已有头、行、明细，令同步 CompleteTask 调用明确失败，再通过已公开且有权的读入口比对前后结果。两个别名都应让同一个功能块根命令返回失败，本次新增的三层记录都应回滚。若改成由 App 或扩展分别调用“创建记录”和“完成任务”两个根命令，第二步失败会留下第一步已提交的记录。整单修改和删除也应在各入口分别发布同一来源命令；父子归属、预期版本和级联条件都在功能块内校验。

### 整单差量保存与事务验收

**设计建议：** 以下 `SaveRecord` 为单张记录的差量编辑契约示例。启用前先确认记录允许修改的状态和角色，并为版本选择可原子校验的实现。列表只对表头分页，按主 Id 读详情，行和明细各按 `Sequence,Id` 排序。分页加载的明细只提交已编辑的部分。

```json
{
  "Id": "10000000-0000-4000-8000-000000000001",
  "ExpectedVersion": "v7",
  "Name": "交接记录",
  "AddedRows": [{"NId":"ROW-03","Items":[{"NId":"D-03","Val":"A"}]}],
  "UpdatedRows": [{
    "Id":"20000000-0000-4000-8000-000000000001",
    "Name":"复核行",
    "UpdatedDetails":[{"Id":"30000000-0000-4000-8000-000000000001","Val":"B"}]
  }],
  "DeletedRowIds": ["20000000-0000-4000-8000-000000000002"]
}
```

1. **校验整张单。** 以已授权的主 Id 加载记录。更新和删除的行都须属于该主记录，明细须属于指定行；拒绝重复 Id、跨单 Id 和同时出现在更新与删除集合的 Id。新增子项由服务端挂接父对象。若业务要求至少一行或每行至少一个明细，按应用差量后的最终集合校验。
2. **保存整张单。** 只修改契约允许且显式提交的字段。行只按 `DeletedRowIds` 删除；行内增改删同样可定义 `AddedDetails`、`UpdatedDetails`、`DeletedDetailIds`。未传的行、明细和集合保留。表头、行和明细的修改共用一个功能块根事务；任一变更都须原子校验并更新整单版本。成功后返回主 Id 和新版本供回读。若要求不同行可独立并发编辑，需要另定行级冲突规则。
3. **删除整张单。** 在根命令中核对当前状态、归属、权限、预期版本和外部引用。`OnDeleteCascade` 决定放行删除后的关联行为。生产追溯要求保留的记录按已确认的作废或更正规则处理，记录操作者、时间和原因。

功能块更新 Handler 可用下面的查询定位要改的单个明细。示例假定主记录已通过授权及状态检查，`mainId`、`rowId`、`detailId` 已从请求取出。每次查询都在同域事务模型上执行，入口最后按整单版本和事务规则提交。以下假设事务接口已生成 `RecordMain_Id` 和 `RecordRow_Id`。仅有导航时，按实际模型核对导航键的翻译能力，保留父键约束。

```csharp
var row = platform.Query<IRecordRow>()
    .Where(x => x.RecordMain_Id == mainId)
    .Where(x => x.Id == rowId).SingleOrDefault();
if (row == null)
{
    return new SaveRecord.Response(new ExecutionError(ExampleErrorCodes.RowMismatch, "记录行不属于当前记录"));
}
var detail = platform.Query<IRecordRowDetail>()
    .Where(x => x.RecordRow_Id == rowId)
    .Where(x => x.Id == detailId).SingleOrDefault();
if (detail == null)
{
    return new SaveRecord.Response(new ExecutionError(ExampleErrorCodes.DetailMismatch, "明细不属于当前记录行"));
}
detail.Val = newValue;
platform.Submit(detail);
```

**验收示例**

| 输入或故障 | 检查持久化结果 |
|---|---|
| 页面只加载第 1 页，修改其中一行 | 未传的行及其明细仍在；仅显式删除的行及其从属明细被移除。 |
| 请求夹带另一张单的行，或另一行的明细 | 整单拒绝；本单和被引用的另一单均无变化。 |
| 功能块创建两张单，第二张的最后一行缺少明细 | 在业务要求每行必须有明细时，按目标包错误目录核对“缺少明细”的命名常量和已发布编号。若同一次批量创建要求原子提交，检查两张单及已处理子项均无残留。若 App 分两次独立提交，第一张成功结果保留，第二张失败可独立处理。 |
| A、B 读取同一版本，A 改明细，B 再删该行或修改表头 | 整单版本策略下，A 成功并推进版本，B 得到冲突，回读仍是 A 的结果。 |
| 有权用户提交整单删除，但状态或外部引用禁止删除 | 主、行、明细全部保留；仅对明确允许删除的测试单验证两级级联。 |

## 构建、打包与验收

**通用规则：** 构建前对本次新增、修改的 Handler 及公共 C# 文件运行 [Test-OpHandlerStyle.ps1](scripts/Test-OpHandlerStyle.ps1)，传统显式工程同时传入对应 -Project。逐项核对静态检查、人工风格复核和实际编译结果。更新模板或检查器时再运行 [反例回归](scripts/Test-OpHandlerStyleRules.ps1)。调用与适用范围见 [验收说明](references/csharp-style.md#验收)。

### 从类库到 Installer

**通用规则：** 核对目标 .sln 的构建配置、平台映射、宿主位数、输出程序集及依赖。在目标环境实际调用读取函数以验证程序集加载和分派。

| 改动 | 在 Project Studio 中构建 | 包内核对 |
|---|---|---|
| 功能块写命令的契约或实现 | `SettingsLibrary.Installer.iproj` 引用 `SettingsLibrary.OPModel` 与 `SettingsLibrary.CommandHandler`。生成模型和 Handler 后，构建该 Installer 或所属解决方案。 | 检查本次生成的功能块 ZIP，核对版本、模型及命令处理程序集。若消费 App 需要新契约，核对现有引用版本，按请求安装或更新指定包后再生成 App。 |
| 独立 App 的读取函数或发布别名 | `SettingsApp.Installer.iproj` 引用 `SettingsApp.POMModel`、`SettingsApp.ReadingFunctionHandler` 和 `SettingsApp.CommandHandler`。构建该 Installer 或所属解决方案。 | 在 Installer 当前配置的输出目录取得新 ZIP；核对 `model/` 和 `handlers/`，确认包含本次修改的模型与相应程序集。功能块命令的 App 别名沿用功能块中的实现。 |
| FBExtAp 的模型或复合命令 | 构建扩展自己的 Installer。例如 `DemoConfigExApp.Installer.iproj` 引用扩展的 `.pmproj` 和 `CommandHandler.csproj`。 | 核对目标宿主包版本、扩展模型与 Handler，再用宿主的 `$metadata` 检查扩展公开名。 |

在已有类库中新增 Handler 时，核对两份源文件均参与编译；新增类库时还须把类库纳入对应 Installer。若手动添加包引用，核对 `<App>.References.xml` 和 Installer 的依赖配置。交付时记录生成的包名及版本，并分别注明源码核对和目标环境调用的结果。

### 权限、唯一性与并发

**设计建议：** 以下使用前面的 `ReasonApp` 举例。A、B 是测试账号，权限按目标环境的角色配置。选择一条授权范围内可回查的测试数据，记录账号、请求、结果和最终值。

| 场景 | 操作 | 验收依据 |
|---|---|---|
| 读写分权 | 给 A 查询和改名权限，给 B 同一数据的查询权限。两者各查询一次，再分别直接调用 `EditReason`。 | 两者均能读。A 改名成功；B 被服务端拒绝，回查仍是 A 写入的名称。若读取函数也受角色控制，用有权和无权账号直接调用同一函数，分别核对结果与拒绝。 |
| 重复创建 | 在测试范围确认 `R01` 可用，用两个有权会话同时调用 `AddReason`，传相同的 `NId`。 | 成功创建一条，另一请求报告冲突或重复。按 `NId` 回查只有一条。前置 `Any` 只能提前提示，最终以提交时的逻辑键唯一性为准。 |
| 旧页面覆盖 | 两个有权客户端读同一条记录；A 保存“名称甲”，B 继续用先前读到的版本提交“名称乙”。 | 若业务要求拒绝过期写入，B 应收到冲突，重新读取时为“名称甲”。教学版 `RenameReason` 只传 Id 和 Name，无法据此识别旧页面。采用此要求时，应扩展契约传入预期版本，并在持久化更新时原子校验；单独查询后比较仍会留下竞态。 |
