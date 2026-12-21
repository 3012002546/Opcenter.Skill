---
name: opcenter-trigger-task
description: 开发由 Opcenter 任务状态变化触发的自动 Task，配置 TaskType、事件订阅和功能块中的 C# 处理程序。
---

# 事件触发型 Task

**版本核对**　按目标版本核对事件载荷、订阅过滤字段和处理程序签名。升级后用同一个测试 TaskId 追踪状态变化、订阅命中、命令调用和终态，复测重复投递是否引起重复写入。

## 协作约定

状态变化触发自动处理时，先按定义 NId、Revision、业务用途和现有订阅查重。定位源功能块与版本、命令签名、运行工厂和 worker role。独立开发时按以下示例合并初始化数据、模型和代码。定义按 NId 和 Revision 定位，参数追加自己的 NId 作为键，复用同键同值节点，同键冲突先核实。第二次合并应无差异。多 Skill 协作时由 DbInit 合并一次 XML，后台维护同一个业务 Command 文件对，本 Skill 负责事件入口、订阅、动作验证和恢复路径。

所有自定义包、任务类型和命令均为教学名。示例依赖目标环境已配置的事件任务类型和动作订阅，替换时核对定义、过滤值及处理程序三处。标准平台的 TaskStatusChanged 和 CompleteTask 保留原名。

## Demo：任务开始时检查前序工序

工单 WO-17 的工序 20 上有一个自动任务。它进入 `InProgress` 时，检查同一工单中序号小于 20 的工序。前序全部完成就请求完成本任务，否则记录未完成的工序，等待处理。

### 文件清单

先定位 App 的 Installer 和功能块的 OPModel、EventHandler、CommandHandler 四个工程。下表的文件路径均相对于所在工程。实现其他任务时，用实际业务名称替换 `ReviewPrecedingSteps`，事件处理程序保留 `TaskStatusChanged_` 前缀。开始前搜索同名定义、声明和 C# 文件，已有项就地核对或修改，缺失项按下表补齐。

| 动作 | 所在工程 | 文件 | 要做的改动 |
|---|---|---|---|
| 修改 | `TaskDeskApp.Installer` | `Config/Demo.Tasks.TaskDeskApp.Dbinit.xml` | 在已有 MasterData Section 合并 1 个 TaskDefinition、2 个 TaskDefinitionParameter，复用 `DemoEventTask`。移植时从 Installer 的 `.iproj` 中读取实际 DbInit 文件名。 |
| 修改 | `TaskRules.OPModel` | `Model/Event/Event.ul` | 在已有声明后追加第 2 步的 `[Reliable] EVENTHANDLER TaskStatusChanged_ReviewPrecedingSteps LINKED TO …TaskStatusChanged`。 |
| 修改 | `TaskRules.OPModel` | `Model/Command/Command.ul` | 追加第 2 步的 `[Protected] COMMAND ReviewPrecedingSteps`，声明输入 `TaskId AS Guid`。 |
| 导入新增，再编辑 | `TaskRules.EventHandler` | `TaskRules.OPModel/Events/TaskStatusChanged/TaskStatusChanged_ReviewPrecedingSteps.cs` | 在生成的 partial 类中填写第 3 步的事件入口。 |
| 导入新增 | `TaskRules.EventHandler` | `TaskRules.OPModel/Events/TaskStatusChanged/TaskStatusChanged_ReviewPrecedingStepsExecution.cs` | 保留生成的执行壳，核对 Execute 将 TaskStatusChanged 和 envelope 转交给同名入口。 |
| 导入新增，再编辑 | `TaskRules.CommandHandler` | `TaskRules.OPModel/Commands/ReviewPrecedingStepsHandler.cs` | 在生成的 partial 类中填写第 4 步的业务入口。 |
| 导入新增 | `TaskRules.CommandHandler` | `TaskRules.OPModel/Commands/ReviewPrecedingStepsHandlerExecution.cs` | 保留生成的执行壳，核对 Execute 调用 ReviewPrecedingStepsHandler 并返回其响应。 |
| 检查导入结果，按需修改 | `TaskRules.EventHandler` | `TaskRules.EventHandler.csproj` | 核对上面两个事件文件均纳入编译。采用显式 Compile Include 的工程只补缺项。 |
| 检查导入结果，按需修改 | `TaskRules.CommandHandler` | `TaskRules.CommandHandler.csproj` | 对两个命令文件执行同样的编译项检查。 |

**订阅单独配置。** Event.ul 声明可用的处理程序。还需按第 3 步在 App POM 或目标工厂配置事件、处理程序、过滤值及 worker role。

### 1. 准备任务定义

触发型任务使用 **`DemoEventTask`**（Event Task Type）。先在目标环境确认该类型和 `Common` 上下文已初始化，然后在 App 的 Installer 工程 `Config/*.Dbinit.xml` 中添加以下定义。功能块名沿用 `TaskRules`。

| 配置项 | Demo 取值 |
|---|---|
| TaskDefinition | `NId=ReviewPrecedingSteps`，`Revision=01`，`TaskTypeNId=DemoEventTask`，TaskUI 留空 |
| TaskDefinitionParameter | `WONId`（工单号）和 `WOPNId`（当前工序号），均为 `String / Input`，父定义均指向 `ReviewPrecedingSteps / 01` |

<details>
<summary>展开 DbInit 示例</summary>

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

</details>

### 2. 在功能块建模，导入两个类库

事件处理程序按 **`TaskStatusChanged_<业务名称>`** 命名。本例的业务名称是 `ReviewPrecedingSteps`。在 `TaskRules.OPModel` 工程的 `Model/Event/Event.ul` 绑定平台事件：

```text
[Reliable]
EVENTHANDLER TaskStatusChanged_ReviewPrecedingSteps LINKED TO Siemens.SimaticIT.OperationalData.TSK_OP.OPModel.Events.TaskStatusChanged
```

本例用 FBLibrary 普通命令。先按源全名检查 Model/Command/Command.ul 和两个 Handler 文件，缺少时补齐。命令只接收实例 Id，工单号与工序号从原任务读取。事件入口按生成的命令类型调用，复用已存在的实现。

```text
[Protected]
COMMAND ReviewPrecedingSteps
WITH
    TaskId AS Guid
```

编辑现有 .ul 时保留 VERSION、其他声明及其模型标识。构建 `TaskRules.OPModel.umproj` 后，在 Project Studio 右键事件类库，选“从模型导入”并选中 `TaskStatusChanged_ReviewPrecedingSteps`，生成第 3 步的两个事件文件。在命令类库选“从模型导入命令”并选中 `ReviewPrecedingSteps`，另外生成两个命令文件。重新导入时保留已有业务实现。

只有源码时，沿用同一命令类库中的普通命令模板，按第 4 步生成缺少的文件并补齐编译项。已有一份时保留其实现，补齐另一份；命令契约及嵌套 Response 由模型构建生成。

### 3. 配置订阅，传入 TaskId

在 App POM 配置预定义订阅，或在 Solution Studio 为目标工厂配置订阅，将 `TaskStatusChanged` 关联到 `TaskStatusChanged_ReviewPrecedingSteps` 并分配运行的 worker role。此状态事件的包络过滤条件同时匹配以下三个值：

| 包络字段 | 取值 |
|---|---|
| `UserField3`（目标状态） | `InProgress` |
| `UserField4`（任务类型） | `DemoEventTask` |
| `UserField5`（任务定义 NId） | `ReviewPrecedingSteps` |

**一个事件处理程序对应两个 C# 文件。** 两个文件都位于 `TaskRules.EventHandler` 类库的 `TaskRules.OPModel/Events/TaskStatusChanged/` 目录，使用同一命名空间和同一个 `partial class TaskStatusChanged_ReviewPrecedingStepsShell`。

#### 文件一：TaskStatusChanged_ReviewPrecedingStepsExecution.cs（生成后核对）

平台先调用这个文件的 `Execute`。它保存 SDK 上下文，将 `IEvent` 转成 `TaskStatusChanged`，再调用文件二的同名业务入口。下面是用于核对导入结果的执行壳。

```csharp
using Siemens.SimaticIT.Unified.Common;
using Siemens.SimaticIT.Unified.Lean;
using Siemens.SimaticIT.OperationalData.TSK_OP.OPModel.Events;

namespace Demo.Tasks.OperationalData.TaskRules.OPModel.Events
{
    [UnifiedEvent("Siemens.SimaticIT.OperationalData.TSK_OP.OPModel.Events.TaskStatusChanged", true)]
    public partial class TaskStatusChanged_ReviewPrecedingStepsShell : IEventHandler
    {
        private IUnifiedSdkEvent platform;

        public void Execute(IUnifiedSdkEvent unifiedSdk, IEvent evt, EventEnvelope envelope)
        {
            platform = unifiedSdk;
            TaskStatusChanged_ReviewPrecedingSteps((TaskStatusChanged)evt, envelope);
        }

        public global::System.Type GetEventType()
        {
            return typeof(TaskStatusChanged);
        }
    }
}
```

#### 文件二：TaskStatusChanged_ReviewPrecedingSteps.cs（导入后编辑）

入口校验状态、定义和版本，再把 TaskId 传给命令。这里用 SDK 的 Tracer 记录错误，核对 EventHandler 引用了匹配版本的 Diagnostics.Common 和命令契约程序集。需要持久化任务错误或更新错误计数时，按目标模型接入相应日志命令并检查结果。若工程使用自定义扩展，还要核对扩展实现、命名空间和真实程序集或 ProjectReference。解决方案构建顺序不能提供这些类型。

```csharp
using System;
using Siemens.SimaticIT.Handler;
using Siemens.SimaticIT.Unified.Common;
using Siemens.SimaticIT.Unified.Common.Information;
using Siemens.SimaticIT.OperationalData.TSK_OP.OPModel.Events;
using Demo.Tasks.OperationalData.TaskRules.OPModel.Commands;
using Siemens.SimaticIT.SDK.Diagnostics.Common;

namespace Demo.Tasks.OperationalData.TaskRules.OPModel.Events
{
    [Handler(HandlerCategory.Event)]
    public partial class TaskStatusChanged_ReviewPrecedingStepsShell
    {
        [HandlerEntryPoint]
        private void TaskStatusChanged_ReviewPrecedingSteps(TaskStatusChanged evt, EventEnvelope envelope)
        {
            if (evt?.StatusInfo?.CurrentStatusNId != "InProgress" ||
                evt.TaskInfo?.TaskDefinitionNId != "ReviewPrecedingSteps" ||
                evt.TaskInfo.TaskDefinitionRevision != "01" ||
                !evt.TaskInfo.TaskId.HasValue || evt.TaskInfo.TaskId.Value == Guid.Empty)
                return;

            var id = evt.TaskInfo.TaskId.Value;
            var result = platform.CallCommand<ReviewPrecedingSteps, ReviewPrecedingSteps.Response>(
                new ReviewPrecedingSteps { TaskId = id });
            if (!result.Succeeded)
                platform.Tracer.Write("Siemens-SimaticIT-Trace-BusinessLogic", Category.Error,
                    $"ReviewPrecedingSteps TaskId={id}: {result.Error?.ErrorMessage}");
        }
    }
}
```

### 4. 查询前序工序，请求完成任务

**一个功能块命令对应两个 C# 文件。** 两个文件都放在 `TaskRules.CommandHandler` 类库的 `TaskRules.OPModel/Commands/` 目录。文件名取自 Command.ul 的源命令 `ReviewPrecedingSteps`，两个文件共用模型的 Commands 命名空间和局部类 `ReviewPrecedingStepsHandlerShell`。

#### 文件一：ReviewPrecedingStepsHandlerExecution.cs（生成后核对）

事件入口调用 `platform.CallCommand<ReviewPrecedingSteps, ReviewPrecedingSteps.Response>` 后，平台通过本文件的 `ICommandHandler.Execute` 分派命令。执行壳保存 SDK 上下文，将命令转为强类型，调用文件二的入口并原样返回响应。

```csharp
using Siemens.SimaticIT.Unified;
using Siemens.SimaticIT.Unified.Common;

namespace Demo.Tasks.OperationalData.TaskRules.OPModel.Commands
{
    public partial class ReviewPrecedingStepsHandlerShell : ICommandHandler
    {
        private IUnifiedSdk platform;

        public Response Execute(IUnifiedSdk unifiedSdk, ICommand command)
        {
            platform = unifiedSdk;
            return ReviewPrecedingStepsHandler((ReviewPrecedingSteps)command);
        }

        public global::System.Type GetCommandType()
        {
            return typeof(ReviewPrecedingSteps);
        }
    }
}
```

#### 文件二：ReviewPrecedingStepsHandler.cs（导入后编辑）

把业务判断写在本文件的 `[HandlerEntryPoint]` 方法中。用文件一保存的 `platform` 按 TaskId 查任务，以 WONId 和 WOPNId 定位工序；前序全部完成时调用 TSK_OP 的 `CompleteTask`，将调用结果传回事件入口。

```csharp
using System.Linq;
using Siemens.SimaticIT.Handler;
using Siemens.SimaticIT.Unified;
using Siemens.SimaticIT.Unified.Common;
using Siemens.SimaticIT.Unified.Common.Information;
using Siemens.SimaticIT.OperationalData.TSK_OP.OPModel.Commands;
using Siemens.SimaticIT.OperationalData.TSK_OP.OPModel.DataModel.ProjectionModel;
using Siemens.SimaticIT.OperationalData.UDM_OP.OPModel.DataModel.ProjectionModel;

namespace Demo.Tasks.OperationalData.TaskRules.OPModel.Commands
{
    [Handler(HandlerCategory.BasicMethod)]
    public partial class ReviewPrecedingStepsHandlerShell
    {
        [HandlerEntryPoint]
        private ReviewPrecedingSteps.Response ReviewPrecedingStepsHandler(ReviewPrecedingSteps command)
        {
            var task = platform.ProjectionQuery<ITask>().Include(x => x.TaskParameters)
                .FirstOrDefault(x => x.Id == command.TaskId);
            if (task == null)
                return new ReviewPrecedingSteps.Response(new ExecutionError(-4, "未找到任务实例"));
            if (task.TaskDefinitionNId != "ReviewPrecedingSteps" ||
                task.TaskDefinitionRevision != "01" || task.Status.StatusNId != "InProgress")
                return new ReviewPrecedingSteps.Response();

            var order = task.TaskParameters.FirstOrDefault(x => x.NId == "WONId")?.ParameterValue;
            var step = task.TaskParameters.FirstOrDefault(x => x.NId == "WOPNId")?.ParameterValue;
            if (string.IsNullOrWhiteSpace(order) || string.IsNullOrWhiteSpace(step))
                return new ReviewPrecedingSteps.Response(new ExecutionError(-1, "缺少工单或工序"));

            var operations = platform.ProjectionQuery<IWorkOrderOperation>()
                .Where(x => x.WorkOrder.NId == order).ToList();
            var current = operations.FirstOrDefault(x => x.NId == step);
            if (current == null)
                return new ReviewPrecedingSteps.Response(new ExecutionError(-2, "当前工序不存在"));
            var pending = operations.Where(x => x.Sequence < current.Sequence &&
                x.Status.StatusNId != "IsCompleted").Select(x => x.NId).ToList();
            if (pending.Count > 0)
                return new ReviewPrecedingSteps.Response(new ExecutionError(-3,
                    "前序工序未完成：" + string.Join(", ", pending)));

            var done = platform.CallCommand<CompleteTask, CompleteTask.Response>(
                new CompleteTask { Id = task.Id, User = platform.Principal.Identity.Name });
            return done.Succeeded ? new ReviewPrecedingSteps.Response() :
                new ReviewPrecedingSteps.Response(done.Error);
        }
    }
}
```

在 `TaskRules.CommandHandler.csproj` 核对这两个源文件各纳入编译一次，模型引用能解析当前版本的 `ReviewPrecedingSteps` 和嵌套的 `.Response`。

### 5. 联调一次

1. 用上述定义创建测试实例，填入 `WONId=WO-17`、`WOPNId=20`。记下实例 TaskId，启动任务。可对照下面的事件正文字段，确认传给命令的是同一个 Guid。
2. 让序号 10 的工序保持执行中。预期日志列出该工序的 NId，当前任务仍为 `InProgress`。待前序完成后，按下方恢复策略重查同一实例。
3. 确认环境中的 `ActionOnTaskRequested` 动作订阅能够处理开始和完成请求。`CompleteTask` 成功返回后，状态迁移可能仍在处理中。重复投递时先核对实例状态与动作日志；若生产业务要求只执行一次，在业务命令内增加原子去重。

```json
{"StatusInfo":{"CurrentStatusNId":"InProgress"},"TaskInfo":{"TaskDefinitionNId":"ReviewPrecedingSteps","TaskDefinitionRevision":"01","TaskId":"40000000-0000-4000-8000-000000000001","ErrorCount":0}}
```

### 失败恢复与重复投递

本例订阅的是当前任务进入 InProgress 的状态变化。其他工序完成不会再次触发这一订阅。动作请求事件 `ActionOnTaskRequested` 的 UserField3 是动词，而状态变化事件的同名字段是目标状态。完成请求被受理后，由动作订阅处理，按原 TaskId 回查至 Completed 才确认完成。

| 情况 | 恢复入口与验证 |
|---|---|
| 前序未完成，校验明确拒绝 | 本例选择人工复查。在授权 App 的 Alias 中按需发布下方命令。操作员确认前序已完成、当前任务仍在执行且没有待决动作后，传原 TaskId 复查。服务端重验身份、权限、定义版本、状态和前序条件。 |
| 要求自动复查 | 另行明确触发源，例如前序完成事件或定时检查。按关联键定位等待中的任务，再调用同一命令。验收覆盖无关工单、重复事件和已完成实例。 |
| 完成已受理、超时或结果未知 | 只查原实例、动作日志和订阅执行情况。确认原请求失败且允许重试后才重新发起。禁止用暂停后启动制造状态事件。 |

```text
PUBLISH COMMAND Demo.Tasks.OperationalData.TaskRules.OPModel.Commands.ReviewPrecedingSteps AS RetryStepCheck
```

```http
POST /sit-svc/Application/TaskDeskApp/odata/RetryStepCheck
Content-Type: application/json

{"command":{"TaskId":"40000000-0000-4000-8000-000000000001"}}
```

人工入口复用原 Handler。启用前须在服务端限制操作角色，以实例、定义版本和本次执行轮次区分逻辑动作，原子登记待处理请求并核对最终结果。示例的投影查询只能帮助筛选，不能排除并发重复请求。没有可靠去重或动作对账能力时，先交付诊断结果和缺口，保留人工核对。

**交付检查。** 列出实际修改、新增及复用的文件。解析 DbInit 检查定义和参数父键，核对 Event.ul 的处理程序名与事件入口、Command.ul 的命令名与 CallCommand 入参。需要编译时汇总模型、两个 Handler 和 Installer，按解决方案统一恢复和构建。包库更新及部署另行指定。分别报告静态检查、实际生成物、工厂订阅和联调结果，标明待验证项。
