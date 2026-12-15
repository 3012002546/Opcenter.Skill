# 给已有命令增加预检查和后置动作

**设计建议：** 本例在教学功能块 `OrderRules` 扩展标准工单状态命令，保留 OP2307 的模型名、SDK 和文件结构。假设业务要求开工前检查工序，基础处理成功后复核工单设备。若设备在执行前就能确定且不依赖处理结果，可将该检查前移。示例动词、错误号及业务条件需按目标包确认。无需为两项扩展再建对外命令。

## 1. 确认扩展挂在哪里

**通用规则：** 在 Opcenter 2307 中，先从调用方使用的公开名定位基础命令，再根据执行时机和命令的可见性选择扩展类型。

| 需要 | 在 Project Studio 中选择 | 生效条件 |
|---|---|---|
| 执行前只读判断，失败时拒绝 | 功能块非私有命令或基础、扩展 App 的复合命令 → 新建预检 | 默认启用。对功能块受保护命令，消费 App 或其扩展须引用定义预检的功能块，且基础命令要在 App 发布。给已有 App 的公共命令加预检时按扩展 App 路径处理。 |
| 基础处理程序返回后追加逻辑 | 功能块受保护命令或 App 复合命令 → 新建后处理操作 | 私有命令和公共命令不能直接定义后置动作。沿 `PUBLISH COMMAND` 找受保护的源命令。多个动作可绑定同一来源，评估其他入口及内部调用的影响。 |

**通用规则：** 先按包版本、模型全名、`OF` 目标和实际调用入口核对已有声明。两个阶段都继承基础命令角色权限。服务端仍要核实数据范围、操作者和迁移条件。可被关闭的预检不能独自承担必须执行的授权、幂等和并发控制。预检读到的状态可能在写入前改变，写入入口仍需做最终校验。

**适用范围**　内置的两对文件用于功能块受保护命令。复合命令的预检需核对 `IUnifiedSdkPreCheckComposite` 等对应生成接口，复合后置也要从所属 POM 导入核对。不要把功能块执行壳套到复合入口。

## 2. 声明和导入

**设计建议：** 本例使用标准命令 `SetWorkOrderStatus`，`Id`（Guid）标识工单，`Verb`（String）指定要执行的动作。在 `OrderRules.OPModel/Model/Command/Command.ul` 中，用 `OF` 指向基础命令全名。已有 `[@Guid(...)]` 原样保留，新元素由目标工程生成自己的标识，不复制其他元素的 Guid。

```text
PRECHECK CheckStartOperations OF Siemens.SimaticIT.OperationalData.UDM_OP.OPModel.Commands.SetWorkOrderStatus

[Optional]
POSTCOMMAND VerifyStartedEquipment OF Siemens.SimaticIT.OperationalData.UDM_OP.OPModel.Commands.SetWorkOrderStatus
```

1. 核对模型对目标版本 `UDM_OP` 的引用。预检沿用原输入，后置再接收原响应，无须为扩展声明一套输入输出。可选后置设 `Optional=True`，默认启用，可按工厂关闭。未设可选时默认为强制执行。业务要求始终执行时移除示例中的 `[Optional]` 并核实部署配置。
2. 构建模型，在 `CommandHandler` 项目选择“从模型导入命令”，按扩展名分别导入。业务和执行文件均按扩展命名，在基础命令名的目录下配对。已有同名局部类先核实绑定，保留业务实现，执行壳由对应版本工具生成。不要再生成一个 `SetWorkOrderStatusHandler`。
3. 本例把 `PreChecks`、`PostActions` 与 `Commands` 放在同一级。将内置 `assets/command-extensions/` 下的两个子目录对应到 `OrderRules.CommandHandler/OrderRules.OPModel/`。如果 Studio 已生成文件，只合并业务逻辑并核对执行壳，避免重复编译。下面的路径相对于 `OrderRules.CommandHandler.csproj`，显式工程每个文件只登记一次。

```xml
<ItemGroup>
  <Compile Include="OrderRules.OPModel\PreChecks\SetWorkOrderStatus\CheckStartOperationsHandler.cs" />
  <Compile Include="OrderRules.OPModel\PreChecks\SetWorkOrderStatus\CheckStartOperationsHandlerExecution.cs" />
  <Compile Include="OrderRules.OPModel\PostActions\SetWorkOrderStatus\VerifyStartedEquipmentHandler.cs" />
  <Compile Include="OrderRules.OPModel\PostActions\SetWorkOrderStatus\VerifyStartedEquipmentHandlerExecution.cs" />
</ItemGroup>
```

## 3. 四份文件怎样对应

| 阶段 | 业务文件 | 执行文件 |
|---|---|---|
| 预检查 | [CheckStartOperationsHandler.cs](../assets/command-extensions/PreChecks/SetWorkOrderStatus/CheckStartOperationsHandler.cs) | [CheckStartOperationsHandlerExecution.cs](../assets/command-extensions/PreChecks/SetWorkOrderStatus/CheckStartOperationsHandlerExecution.cs) |
| 后置动作 | [VerifyStartedEquipmentHandler.cs](../assets/command-extensions/PostActions/SetWorkOrderStatus/VerifyStartedEquipmentHandler.cs) | [VerifyStartedEquipmentHandlerExecution.cs](../assets/command-extensions/PostActions/SetWorkOrderStatus/VerifyStartedEquipmentHandlerExecution.cs) |

**设计建议：** 用两对文件演示同一个 `Start` 请求。`CheckStartOperations` 在基础命令执行前查询工序，缺少工序时返回预检错误。`VerifyStartedEquipment` 在基础命令返回成功后检查设备，缺少设备时返回后置错误。其他动词跳过这两个自定义判断。若另加扩展，逐项核对 `OF` 目标及生效条件，避免重复执行。

**设计建议：** 每对文件采用定义扩展的模型命名空间，本例是 `Example.OperationalData.OrderRules.OPModel.Commands`，基础命令从 `Siemens.SimaticIT.OperationalData.UDM_OP.OPModel.Commands` 引入。两份文件均使用 `public partial class <扩展名>HandlerShell`，业务类标记 `[Handler(HandlerCategory.BasicMethod)]`，方法标记 `[HandlerEntryPoint]`。

- **预检**　`HandlerExecution("Example.OperationalData.OrderRules.OPModel.Commands.CheckStartOperations", HandlerExecutionCategory.PreCheck)` 对应 `IPreCheckHandler`。`Response Execute(IUnifiedSdkPreCheck unifiedSdk, ICommand command)` 注入 `platform`，只转发强转后的基础命令。业务方法返回 `new PreCheckResponse()` 放行，或 `new PreCheckResponse(new ExecutionError(code, message))` 拒绝。限用预检 SDK 提供的读取能力，不能提交实体、调用写命令或产生外部业务副作用。
- **后置**　`HandlerExecution("Example.OperationalData.OrderRules.OPModel.Commands.VerifyStartedEquipment", HandlerExecutionCategory.PostCommand)` 对应 `IPostCommandHandler`。`Response Execute(IUnifiedSdk unifiedSdk, ICommand command, Response response)` 注入 `platform`，将参数分别转为 `SetWorkOrderStatus` 和 `SetWorkOrderStatus.Response`。本例只在成功且 `Verb == "Start"` 时查设备，其余分支直接 `return response;`。需要拒绝时返回 `new SetWorkOrderStatus.Response(new ExecutionError(code, message))`。
- **共同点**　`GetBaseCommandType()` 都返回 `typeof(SetWorkOrderStatus)`。接入时同时核对 `OF` 全名、业务入口参数、`Execute` 强转和 `typeof`，确保它们指向同一个基础命令。

**通用规则：** 后置需要调用子命令时先确认调用不会再次触发自身。检查每个 `Succeeded`。必须成功的同事务子步骤失败时把错误传给基础命令响应，不能捕获后照常返回成功。外部 ERP、HTTP 效果不会随本地回滚。需要提交后可靠投递时，可在业务批准后采用同事务待发送记录、提交后投递及接收端幂等，校验重复与超时恢复。

## 4. 配置与验证

**通用规则：** 先选定目标工厂、应用和实际命令。在 Solution Studio 的应用程序管理 → 已安装 → 应用程序配置 → 命令，打开公共或复合命令的执行前和执行后配置，检查选中项、顺序及首次失败时是否停止，保存后复核。未公开的受保护命令通过平台的后置动作配置脚本管理，不能用公共命令页面的选中状态推断其配置。同一宿主有多个扩展时核对合并后的有效配置，不能依赖 UL 书写顺序或文件名排序。

**通用规则：** 按以下分支准备测试数据，分别核对调用轨迹、响应和数据库回读。测试多项预检时，可在测试模型中另加一项只读预检并记录调用次数。

| 测试 | 应检查的结果 |
|---|---|
| 两项预检，第一项失败 | `StopAndFail` 默认停止。`FailAndProceed` 继续余下预检。两者都不执行被拒绝的基础处理程序及其后置动作，核对响应错误。 |
| 子命令预检失败 | 预期业务失败由调用方处理并决定是否向根返回失败。意外错误按当前事务回滚，核对先前写入。 |
| 非开工动词或全部成功 | 本例非开工动词跳过两个自定义判断，仍由基础命令决定合法性。开工成功检查执行顺序和响应，确认没有重复执行。 |
| 基础处理程序返回业务错误 | 已启用的后置动作仍会运行，遇到抛异常的后置动作才中断。核对最终为基础错误或该异常。本例保留原错误，不执行成功分支。 |
| 基础处理程序直接抛异常 | 不执行后置动作。与返回错误响应分开测试。 |
| 基础处理成功，后置返回错误或抛异常 | 后续后置动作停止，返回失败，当前事务回滚。回查工单状态。复合命令中已独立提交的其他根事务另查。 |
| 关闭可选后置、切换 App 或重试 | 对比各入口的实际命中次数，检查预检所在块是否被引用、源命令是否发布以及强制动作是否保留。核对重复调用的业务标识和外部效果。 |

**通用规则：** 后置动作可向基础命令已有的列表输出追加项，不能删改基础处理程序写入的项，也看不到其他后置动作已追加的项。简单类型列表自动去重，参数类型列表需另行处理重复。`SetWorkOrderStatus` 没有此类输出，不依赖修改请求或标量响应来传值。

**通用规则：** 在本 Skill 根目录检查样例。替换为目标工程文件后按单个类库传 `-Project`。静态检查覆盖功能块样例的文件对、签名、注册和转发，不解析 UL 引用或实际权限。另核对 `OF` 全名、模型版本、Installer 和应用配置。记录工厂、入口、原始请求标识、操作者、时间、原因和回读结果，区分源码检查、构建与现场实测。

```powershell
& ./scripts/Test-OpHandlerStyle.ps1 -Path './assets/command-extensions' -Verbose
```
