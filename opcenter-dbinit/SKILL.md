---
name: opcenter-dbinit
description: 为 Opcenter Installer 编制、增量编辑或审阅 DbInit.xml。适用于当前模型及引用功能块的初始数据、逻辑键、复杂属性和跨实体引用，含 Configuration_RF 的 ConfigurationAppDomain、ConfigurationKey 和 ConfigurationKeyMultiValue 三表配置。
---

# 编制安装包初始数据

从需求取得“由哪个包交付、目标实体、实例逻辑键、初始值和引用对象”。交付指定 Installer 下的 XML 差异、涉及的实例清单和环境依赖。业务规则从本次需求取得，实例类型由工程模型决定。

## 协作约定

本 Skill 负责安装初值的合并和校验。独立使用时从版本匹配的模型和需求取得配置。与 Task 协作时接收定义 NId、Revision、类型、TaskUI、方向和参数类型，按完整键只合并一次。事件任务使用目标环境已有的事件类型，人工任务另核组件注册名。仅配置定义不会创建运行实例。后台维护模型，构建时核对最终 Installer 内容。示例使用教学名称，先按业务用途查重，再按真实键落位。

## 定位模型与包

1. 找到目标 Installer 的 `.iproj` 及其 `Content Include` 指向的配置文件，分别核对 Section 的 engineeringLevel、implementationName、domainName。一个文件可含多个 Section。保留已有注释、编码、其他 Section 及面向新环境的注释块。
2. 首选相同版本 Project Studio 在已编译模型及其引用上“生成 DBInit 架构”得到的 XML 模板。已有实例、源模型及引用版本可用于核对。确认实体全名、可初始化性、完整逻辑键、属性种类及前向关系。仅有 SQL 表名或业务用例时，标出缺少的模型证据。
3. 在整个交付包范围检索同一实体实例。身份由实体类型和完整逻辑键决定；父级导航是键的一部分时也纳入。核对跨 Section 或跨包的同键不同值，向用户说明冲突。Automation 应用数据按产品的专用配置工作流处理。

## 编制与验收

- 在目标 Section 写 Entity。普通值使用 Plain 及不依赖本机区域的值表示；枚举使用模型成员名，空值按模型需要用大写 NULL。Complex 按模板写内部 Property。SingleReferenceToParent 用一个 LogicalKey，ManyToManyReference 为每个关联对象各写一个 LogicalKey。使用目标类型和完整键，复合导航键可嵌套。
- 初次创建、补充配置、审阅现有文件均可独立处理。编辑时只合并请求涉及的实例和字段；同键同值复用原节点，同键不同值区分“工程初值调整”和“数据库中已有数据需迁移”。DBInit 不能覆盖数据库中已存在的同键实例。无逻辑键的手工节点有重复追加风险。
- 使用下列脚本检查 XML 形状，结合模型模板复核具体键、前向导航、枚举名、类型和必填值。将本包可匹配的依赖和环境已有依赖分别列出。对同一输入重复生成，第二次工程差异应为空。
- 有对应环境时检查 Project Studio 创建数据包和测试库更新的结果，两步分别记录。只做静态核验时明确覆盖范围。

```sh
python scripts/check_dbinit.py "<Installer/Config/包.Dbinit.xml>"
```
检查脚本支持 Python 3.10+。有多个文件时重复传 `--include`，只选同一交付范围内的文件。对 TSK_MS 任务，定义键为 (NId, Revision)，参数键为 (父定义 NId, 父定义 Revision, 参数 NId)。跨 Section 和文件同键重复、缺键和错误的父类型均报错。默认列出未随包提供的父定义，需另外核对目标环境。要求定义随包齐套时使用严格模式。

```sh
python scripts/check_dbinit.py definitions.xml --include parameters.xml --require-task-parents
```

Configuration_RF 可按下节启用专项检查。其余实体的逻辑键、上下文、任务类型、外部引用和数据库现状仍按来源模型及环境核对。对下方任务示例，复制一份参数应报告重复键，改错父版本应在严格模式下失败。

## ReferenceData 完整示例 · ConfigurationAppDomain 三表初始化

先打开 [Configuration_RF.DbInit.xml](examples/Configuration_RF.DbInit.xml)。需要生成这三类配置时，按这个文件逐个核对实体和嵌套引用。本节命令在本 Skill 目录执行。示例可独立检查，合并到已有文件时只取需要的 `Entity`，保留目标 Installer 生成的 `Section`，不要复制第二个根节点。

**设计建议：** 假设要给演示看板设置默认视图，并分别控制两列是否显示。示例采用 `Configuration_RF` 的实体、属性和导航名，功能块 `DemoBoard_RF`、业务标识和初值均为化名。看板如何消费配置由应用决定。

| 实体 | 本例写入 | 引用和预期结果 |
|---|---|---|
| `ConfigurationAppDomain` | `DemoBoard` | 配置域，名称为“演示看板” |
| `ConfigurationKey` | `DefaultView` | 属于 `DemoBoard`，单值 `System.String`，`Val=Summary` |
| `ConfigurationKey` | `ColumnVisibility` | 属于 `DemoBoard`，`IsMultiValue=true`。本例没有总开关，父键 `Val=NULL` |
| `ConfigurationKeyMultiValue` | `DemoBoard.ColumnVisibility.Line` | 属于 `DemoBoard / ColumnVisibility`，`System.Boolean`，`Val=True` |
| `ConfigurationKeyMultiValue` | `DemoBoard.ColumnVisibility.Note` | 属于同一个多值键，`System.Boolean`，`Val=False` |

### 怎样定位父级

**通用规则：** 先按目标版本的实体定义核对逻辑键和父级导航。下列顺序对应内置 XML 和检查脚本，目标模型不同时先调整示例与校验规则。

1. **域**按 `NId` 找。它是业务配置的分组。XML 的 `domainName` 仍取模板的数据域，本例是 `ReferenceData`。
2. **键**按 `(ConfigurationAppDomain.NId, NId)` 找。两个不同配置域允许区分同名键。键上的 `ConfigurationAppDomain` 用 `SingleReferenceToParent` 指向域的 `LogicalKey`。
3. **明细**的参考模型只把自身 `NId` 标为逻辑键。它的 `ConfigurationKey` 引用需要提供父键的完整身份。先写键 `NId=ColumnVisibility`，再在同一个 `LogicalKey` 内嵌入 `ConfigurationAppDomain → LogicalKey → NId=DemoBoard`。明细自身的 `NId` 留在最外层。不要用 `ConfigurationKey_Id`、`ConfigurationAppDomain_Id`、反向集合或硬编码 GUID 代替导航。

**设计建议：** 本例将 `ColumnVisibility` 的 `IsMultiValue` 设为 `true`，并为两条明细写入完整的父键引用。示例不使用多值键的主值。已有业务使用主值时保留它，按目标模型确认能否留空。

**通用规则：** DbInit 按实体定义填写类型名和属性名。本例使用 `System.String`、`System.Boolean` 和 `IsMultiValue`，不要直接照搬命令参数中的 `String`、`Boolean` 或 `IsMultivalue`。两类键都用 `IsProtected=false`，只放非敏感示例值。需要保护的值应走已配置加密的授权入口，不把明文或回读掩码放进初始化文件。

**当前证据限制：** 命令处理程序的判重范围不能证明 DbInit 允许跨父键复用明细 `NId`。本例用带域和键前缀的独立 NId，点号只是命名约定。遇到重名或目标版本模板不同，先核对目标模型和测试库，再决定如何合并。

### 校验、增量合并和回读

```sh
python scripts/check_dbinit.py examples/Configuration_RF.DbInit.xml --check-configuration
```

预期首行为 `XML structure OK: 5 entities, 3 types`，三类数量依次为 1、2、2。`--check-configuration` 按上述三个完整类型名查重，核对两层父类型、嵌套 NId、父实例是否随包提供，以及有明细的键是否启用多值。分文件时用 `--include` 补齐父级。父实例只存在于环境时单做结构检查并另行回查。脚本不验证所有字段、业务类型转换、数据库现状或实际导入结果。

- **增量练习**　给同一看板增加“班次列”时，复用域和两个键，只复制一条明细，改自身 NId 为 `DemoBoard.ColumnVisibility.Shift`，更新名称、说明和布尔值，保留两层引用。预期变为 6 个实例，再次合并差异为空。同键不同值先报告冲突，库内已有值另走授权变更。
- **反例**　在副本中删除明细引用内的域、把父键改为 `DefaultView` 或复制同一条明细，专项检查应分别报父键不完整、父键未启用多值、明细重复。
- **测试库回读**　核对生成的数据包及测试库更新日志。按 `NId=DemoBoard` 取得域 Id，传给 `GetConfigurationKeyList(ConfigurationAppDomain_Id)`。核对 `DefaultView` 和 `ColumnVisibility`，再将后者的 Id 传给 `GetConfigurationKeyMultiValueList(ConfigurationKey_Id)`，逐条核对 Line、Note 的完整 NId 和值。单值键下不应出现这两行。记录包版本、环境、操作者、时间及回读差异。函数参数见 `Configuration App Reference Guide → Reading Functions`。

## 内置示例：按父级逻辑键增加一个状态

**设计建议：** 假设目标环境已提供状态机 `MTUStateMachine`，需求是在其中增加 `Returned` 状态。以下为完整初始化文档。父状态机属于部署依赖，编辑前核对它在目标环境中的逻辑键。

```xml
<Sections>
  <Section engineeringLevel="LibraryFunctionalBlock" implementationName="CusReferenceData" domainName="ReferenceData">
    <Entity type="Siemens.SimaticIT.ReferenceData.UDM_RF.RFModel.DataModel.Status">
      <Property name="NId" kind="Plain" value="Returned" />
      <Property name="Name" kind="Plain" value="Returned" />
      <Property name="Description" kind="Plain" value="Returned" />
      <Property name="Color" kind="Plain" value="#C8D2D7" />
      <Property name="IsInitial" kind="Plain" value="False" />
      <Property name="IsHidden" kind="Plain" value="False" />
      <Property name="IsSystemDefined" kind="Plain" value="False" />
      <Property name="Outcome" kind="Plain" value="0" />
      <Property name="StateMachine" kind="SingleReferenceToParent">
        <LogicalKey entityType="Siemens.SimaticIT.ReferenceData.UDM_RF.RFModel.DataModel.StateMachine">
          <Property name="NId" kind="Plain" value="MTUStateMachine" />
        </LogicalKey>
      </Property>
      <Property name="StatusBehaviorDefinitions" kind="ManyToManyReference" />
    </Entity>
  </Section>
</Sections>
```

将上段保存为 `status.xml`，执行 `python scripts/check_dbinit.py status.xml`。预期首行为 `XML structure OK: 1 entities, 1 types`。若移除父引用中的 LogicalKey 节点，检查应失败并指出 `StateMachine: expected one LogicalKey`。

变更摘要示例：新增 1 个状态；依赖 1 个父状态机；所给数据未声明任何迁移。对同一初始文件重复编制时复用同一节点。数据库中的父状态机和同键实例由部署环境另外核对。

## 内置示例：MasterData 中的任务定义和输入参数

同一份初始化中，主数据任务定义的身份包含 NId 和 Revision。两个参数分别使用自己的 NId，并通过 SingleReferenceToParent 指回同一版本的任务定义。Common 上下文及 DemoEventTask 为目标环境依赖。ParameterType 的值 String 来自任务参数实体的配置契约；此处是在编制实例，模型字段声明使用 `AS string`。

```xml
<Sections>
  <Section engineeringLevel="LibraryFunctionalBlock" implementationName="TaskRules" domainName="MasterData">
    <Entity type="Siemens.SimaticIT.MasterData.TSK_MS.MSModel.DataModel.TaskDefinition">
      <Property name="Revision" kind="Plain" value="01" />
      <Property name="Name" kind="Plain" value="ReviewPrecedingSteps" />
      <Property name="Description" kind="Plain" value="ReviewPrecedingSteps" />
      <Property name="TaskDefinitionUI" kind="Plain" value="NULL" />
      <Property name="TaskMessageUI" kind="Plain" value="NULL" />
      <Property name="TaskTypeNId" kind="Plain" value="DemoEventTask" />
      <Property name="NId" kind="Plain" value="ReviewPrecedingSteps" />
      <Property name="TaskUI" kind="Plain" value="" />
      <Property name="TaskEntityType" kind="Plain" value="Siemens.SimaticIT.MasterData.TSK_MS.MSModel.DataModel.TaskDefinition" />
      <Property name="TaskInstanceUI" kind="Plain" value="NULL" />
      <Property name="TaskTypeIcon" kind="Plain" value="NULL" />
      <Property name="TaskContextDefinitions" kind="ManyToManyReference">
        <LogicalKey entityType="Siemens.SimaticIT.MasterData.TSK_MS.MSModel.DataModel.TaskContextDefinition">
          <Property name="NId" kind="Plain" value="Common" />
        </LogicalKey>
      </Property>
    </Entity>
    <Entity type="Siemens.SimaticIT.MasterData.TSK_MS.MSModel.DataModel.TaskDefinitionParameter">
      <Property name="NId" kind="Plain" value="WONId" />
      <Property name="ParameterValue" kind="Plain" value="NULL" />
      <Property name="ParameterUoMNId" kind="Plain" value="NULL" />
      <Property name="Direction" kind="Plain" value="Input" />
      <Property name="IsReadOnly" kind="Plain" value="False" />
      <Property name="ParameterType" kind="Plain" value="String" />
      <Property name="TaskDefinition" kind="SingleReferenceToParent">
        <LogicalKey entityType="Siemens.SimaticIT.MasterData.TSK_MS.MSModel.DataModel.TaskDefinition">
          <Property name="Revision" kind="Plain" value="01" />
          <Property name="NId" kind="Plain" value="ReviewPrecedingSteps" />
        </LogicalKey>
      </Property>
    </Entity>
    <Entity type="Siemens.SimaticIT.MasterData.TSK_MS.MSModel.DataModel.TaskDefinitionParameter">
      <Property name="NId" kind="Plain" value="WOPNId" />
      <Property name="ParameterValue" kind="Plain" value="NULL" />
      <Property name="ParameterUoMNId" kind="Plain" value="NULL" />
      <Property name="Direction" kind="Plain" value="Input" />
      <Property name="IsReadOnly" kind="Plain" value="False" />
      <Property name="ParameterType" kind="Plain" value="String" />
      <Property name="TaskDefinition" kind="SingleReferenceToParent">
        <LogicalKey entityType="Siemens.SimaticIT.MasterData.TSK_MS.MSModel.DataModel.TaskDefinition">
          <Property name="Revision" kind="Plain" value="01" />
          <Property name="NId" kind="Plain" value="ReviewPrecedingSteps" />
        </LogicalKey>
      </Property>
    </Entity>
  </Section>
</Sections>
```

预期结构检查结果：3 个实例、2 种实体类型。核对两个父级引用都包含 `ReviewPrecedingSteps` 和 `01`，参数名分别为 `WONId`、`WOPNId`。切换任务版本时应同步检查引用中的 Revision。

## 内置示例：OperationalData 中的接口配置初值

**设计建议：** 下例假设接口配置以 NId 为逻辑键。接口地址使用示例相对路径，具体字段与初始化能力按目标模型核实。

```xml
<Sections>
  <Section engineeringLevel="LibraryFunctionalBlock" implementationName="Adapter" domainName="OperationalData">
    <Entity type="Demo.Integration.OperationalData.ProductionData.OPModel.DataModel.InteroperationConfiguration">
      <Property name="NId" kind="Plain" value="DemoMaterialRequest" />
      <Property name="Name" kind="Plain" value="领料请求示例" />
      <Property name="Provider" kind="Plain" value="DemoWMS" />
      <Property name="Sequence" kind="Plain" value="020" />
      <Property name="Direction" kind="Plain" value="Outbound" />
      <Property name="Url" kind="Plain" value="/demo/material-requests" />
      <Property name="Timeout" kind="Plain" value="60" />
      <Property name="HttpMethod" kind="Plain" value="POST" />
    </Entity>
  </Section>
</Sections>
```

预期结构检查结果：1 个实例、1 种实体类型。Sequence 的模型类型是 string，应保留 `020` 的前导零；Timeout 是 bigint，`60` 是整数的文本表示。两者都用 Plain。对枚举字段也用 Plain，例如字段声明为 `Mode AS Demo.OperationalData.Reason.OPModel.Types.WeightingMode`、枚举成员为 `Net AS 1` 时，初始化写 `<Property name="Mode" kind="Plain" value="Net" />`。这是另一模型的枚举示意；上面的接口实体只写其自身声明的字段。
