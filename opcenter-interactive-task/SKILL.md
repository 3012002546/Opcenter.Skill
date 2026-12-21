---
name: opcenter-interactive-task
description: 开发从 Opcenter 任务清单打开的 AngularJS 页面 Task，配置 DbInit、TaskUI 和组件资源，实现实例参数回显、暂存、确认完成、未完成退出时暂停与回查。
---

# 开发页面交互型 Task

**版本核对**　对照目标版本的任务清单和 POM，确认 TaskUI 注册名、实例参数及保存和完成入口。升级后分别用测试实例验证暂存再打开、确认后回查终态、未完成退出。每次回查沿用该实例的 TaskId。

## 协作约定

从任务清单进入时，本 Skill 负责 TaskUI、组件资源、实例上下文和退出行为。普通页面只提供控件和草稿编辑。按 TaskId 核对定义 NId、Revision、状态与参数行 Id，将缺少的写契约交给后台实现。与 DbInit 配合时只提供下面的定义及参数，由 DbInit 合并一次。独立执行时按完整键查重并就地合并，保留其他 Section，复查第二次无差异。按请求单独安排构建和部署。

以下包名与自定义操作都是教学名。先从目标 POM 核实服务短名、公开名、来源版本、输入和响应。扩展操作从宿主服务调用。没有已发布写入口时先补契约，不能仅更改前端 URL。

## Demo：PPE 佩戴确认

操作员打开一个 `InProgress` 实例，查看物料与属性，填写佩戴情况和说明，选择“仅保存”或“确认并完成”。本例的 TaskType 为 **`TSKType`**，上下文为 `Common`。

**未完成退出按原实例处理。** 本例在正常编辑、暂存成功或明确拒绝后退出时，重读原 TaskId，仅对仍在 InProgress 的实例请求一次暂停。提交期间等待响应。完成请求已受理或结果未知时，关闭只保留待核对标记，禁止追加暂停或重复提交。退出不自动提交草稿。

**设计建议：** 本例使用 `PPEConfirmationTask / 01`。是否允许暂存、未佩戴时能否完成及签名要求，以目标任务的业务契约为准。

### 文件清单

先定位 App 的 Installer、UserInterface 和发布命令的 POM。路径均相对于表中工程；`<模块>` 在本例中是 UI 工程下的 `Demo.Tasks.TaskDeskApp` 目录。开发新任务时按注册名搜索已有资源，补齐缺项；维护现有任务时按定义键和组件注册名就地修改。

| 动作 | 工程 | 工程内文件 | 改动 |
|---|---|---|---|
| 修改 | TaskDeskApp.Installer | `Config/Demo.Tasks.TaskDeskApp.Dbinit.xml` | 合并一个定义和四个参数，将执行组件填入 TaskUI。 |
| 核对 | TaskDeskApp.Installer | `TaskDeskApp.Installer.iproj` | 确认上述 DbInit 已纳入 Content。 |
| 复用 | TaskDeskApp.UserInterface | `<模块>/module.js` | 根模块用 `angular.module(模块名, [])` 创建一次。组件 JS 用单参数形式取得已有模块。 |
| 新增 | TaskDeskApp.UserInterface | `<模块>/components/demoTasksTaskDeskAppPpeConfirmationTask.json` | 声明组件注册名、元素名和尺寸。 |
| 新增 | TaskDeskApp.UserInterface | `<模块>/components/PPEConfirmationTask/PPEConfirmationTask.html` | 保留组件容器和加载提示，用命令栏和 OP 属性网格展示操作、实例参数及回查结果。 |
| 新增 | TaskDeskApp.UserInterface | `<模块>/components/PPEConfirmationTask/PPEConfirmationTask.js` | 注册组件，加载实例、回显参数、提交，在返回和组件销毁时共用暂停逻辑。 |
| 修改 | TaskDeskApp.UserInterface | `TaskDeskApp.UserInterface.csproj` | 将三个新文件各加入 Content 一次。 |
| 复用 | TaskDeskApp.POMModel | `Model/Alias/Alias.ul` | 确认 `SaveTaskOutputs` 已发布，页面从 `TaskDeskApp` 调用。 |
| 核对生成结果 | TaskDeskApp.UserInterface | `default.html`、`default-debug.html` | 两个开发入口都应在根 module.js 之后加载组件脚本一次。 |
| 核对已有配置 | TaskDeskApp.UserInterface | `app.js`、`config.js` | 检查根模块依赖，以及独立调试时 Task、TaskDeskApp 的服务地址。 |

### 1. 修改 DbInit，声明任务和参数

在已有 `TaskRules / MasterData` Section 中合并下面的 Entity。父定义由 NId 和 Revision 定位，参数还要匹配自己的 NId。先检索同义任务，已有节点按键复用。修改初值前核对同键冲突和已部署数据，检查父定义和参数的完整键及外部依赖。

| 参数 NId | 方向 / 类型 | 页面与报文 |
|---|---|---|
| `MaterialNId`、`MaterialAttrNId` | Input / String | 展示当前实例的物料号和属性号 |
| `IsPPE` | Output / Bool | 单选值按字符串 `"false"` 或 `"true"` 提交，空值表示待选择 |
| `PPEDescription` | Output / String | 说明文字，与自身的实例参数 Id 一起提交 |

<details>
<summary>完整 DbInit 示例</summary>

```xml
<Sections>
  <Section engineeringLevel="LibraryFunctionalBlock" implementationName="TaskRules" domainName="MasterData">
    <Entity type="Siemens.SimaticIT.MasterData.TSK_MS.MSModel.DataModel.TaskDefinition">
      <Property name="Revision" kind="Plain" value="01" />
      <Property name="Name" kind="Plain" value="PPE 佩戴确认" />
      <Property name="Description" kind="Plain" value="PPEConfirmationTask Task Definition" />
      <Property name="TaskDefinitionUI" kind="Plain" value="NULL" />
      <Property name="TaskMessageUI" kind="Plain" value="NULL" />
      <Property name="TaskTypeNId" kind="Plain" value="TSKType" />
      <Property name="NId" kind="Plain" value="PPEConfirmationTask" />
      <Property name="TaskUI" kind="Plain" value="Demo.Tasks.TaskDeskApp/demoTasksTaskDeskAppPpeConfirmationTask" />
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
      <Property name="NId" kind="Plain" value="MaterialNId" />
      <Property name="ParameterValue" kind="Plain" value="NULL" />
      <Property name="ParameterUoMNId" kind="Plain" value="NULL" />
      <Property name="Direction" kind="Plain" value="Input" />
      <Property name="IsReadOnly" kind="Plain" value="False" />
      <Property name="ParameterType" kind="Plain" value="String" />
      <Property name="TaskDefinition" kind="SingleReferenceToParent">
        <LogicalKey entityType="Siemens.SimaticIT.MasterData.TSK_MS.MSModel.DataModel.TaskDefinition">
          <Property name="Revision" kind="Plain" value="01" />
          <Property name="NId" kind="Plain" value="PPEConfirmationTask" />
        </LogicalKey>
      </Property>
    </Entity>
    <Entity type="Siemens.SimaticIT.MasterData.TSK_MS.MSModel.DataModel.TaskDefinitionParameter">
      <Property name="NId" kind="Plain" value="MaterialAttrNId" />
      <Property name="ParameterValue" kind="Plain" value="NULL" />
      <Property name="ParameterUoMNId" kind="Plain" value="NULL" />
      <Property name="Direction" kind="Plain" value="Input" />
      <Property name="IsReadOnly" kind="Plain" value="False" />
      <Property name="ParameterType" kind="Plain" value="String" />
      <Property name="TaskDefinition" kind="SingleReferenceToParent">
        <LogicalKey entityType="Siemens.SimaticIT.MasterData.TSK_MS.MSModel.DataModel.TaskDefinition">
          <Property name="Revision" kind="Plain" value="01" />
          <Property name="NId" kind="Plain" value="PPEConfirmationTask" />
        </LogicalKey>
      </Property>
    </Entity>
    <Entity type="Siemens.SimaticIT.MasterData.TSK_MS.MSModel.DataModel.TaskDefinitionParameter">
      <Property name="NId" kind="Plain" value="IsPPE" />
      <Property name="ParameterValue" kind="Plain" value="NULL" />
      <Property name="ParameterUoMNId" kind="Plain" value="NULL" />
      <Property name="Direction" kind="Plain" value="Output" />
      <Property name="IsReadOnly" kind="Plain" value="False" />
      <Property name="ParameterType" kind="Plain" value="Bool" />
      <Property name="TaskDefinition" kind="SingleReferenceToParent">
        <LogicalKey entityType="Siemens.SimaticIT.MasterData.TSK_MS.MSModel.DataModel.TaskDefinition">
          <Property name="Revision" kind="Plain" value="01" />
          <Property name="NId" kind="Plain" value="PPEConfirmationTask" />
        </LogicalKey>
      </Property>
    </Entity>
    <Entity type="Siemens.SimaticIT.MasterData.TSK_MS.MSModel.DataModel.TaskDefinitionParameter">
      <Property name="NId" kind="Plain" value="PPEDescription" />
      <Property name="ParameterValue" kind="Plain" value="NULL" />
      <Property name="ParameterUoMNId" kind="Plain" value="NULL" />
      <Property name="Direction" kind="Plain" value="Output" />
      <Property name="IsReadOnly" kind="Plain" value="False" />
      <Property name="ParameterType" kind="Plain" value="String" />
      <Property name="TaskDefinition" kind="SingleReferenceToParent">
        <LogicalKey entityType="Siemens.SimaticIT.MasterData.TSK_MS.MSModel.DataModel.TaskDefinition">
          <Property name="Revision" kind="Plain" value="01" />
          <Property name="NId" kind="Plain" value="PPEConfirmationTask" />
        </LogicalKey>
      </Property>
    </Entity>
  </Section>
</Sections>
```

</details>

### 2. 新增三个组件文件

执行页面由 **TaskUI = 模块名/组件注册名** 解析。TaskUI 右侧、JSON 的 `identity.name` 和 JS 的 `.component(...)` 必须逐字相同。`identity.source` 是短横线形式的元素名。JS 的 `templateUrl` 指定 HTML 的实际路径。同名组件复用已有注册，按实际模块名核对加载顺序。

#### 文件一：demoTasksTaskDeskAppPpeConfirmationTask.json

```json
{
  "manifestVersion": "02.00.00",
  "uiComponent": {
    "identity": {
      "name": "demoTasksTaskDeskAppPpeConfirmationTask",
      "version": "1.0.0",
      "title": "PPEConfirmationTask",
      "source": "demo-tasks-task-desk-app-ppe-confirmation-task",
      "dependencies": []
    },
    "metadata": {
      "description": "确认 PPE 佩戴情况",
      "icon": "fa-puzzle-piece",
      "size": {
        "default": {
          "rows": 6,
          "columns": 6
        },
        "min": {
          "rows": 6,
          "columns": 6
        },
        "max": {
          "rows": 6,
          "columns": 6
        }
      }
    },
    "contracts": {
      "api": {
        "methods": {},
        "events": {}
      },
      "dpc": {}
    }
  }
}
```

#### 文件二：PPEConfirmationTask.html

保留模板的 `content-area content-area-relative`、`div_{{vm.name}}` 和 `vm.ready` 加载分支。操作按钮放在 `command-bar-side-panel`，沿用 `btn side-panel-button`。HTML 使用 `controllerAs: 'vm'`，按钮方法由 JS 的 `exposeApi()` 挂到 `self`。

在 `sit-property-grid` 中用 `sit-property` 指定 `sit-widget` 和 `sit-value`。物料和属性只读。佩戴情况用 `sit-radio`，其选项值与实例参数都使用字符串 `"true"`、`"false"`，空值表示未选择。说明用 `sit-textarea`，长度限制与命令一致。

```html
<div class="content-area content-area-relative" style="height: 100%">
    <div style="width: 100%; height: 100%; overflow-y: auto" id="div_{{vm.name}}" ng-if="vm.ready">
        <div class="command-bar-side-panel">
            <button type="button" ng-click="vm.submit(false)" class="btn side-panel-button"
                    ng-disabled="!vm.canSubmit()">仅保存</button>
            <button type="button" ng-click="vm.submit(true)" class="btn side-panel-button"
                    ng-disabled="!vm.canSubmit()">确认并完成</button>
            <button type="button" ng-click="vm.refresh()" class="btn side-panel-button"
                    ng-disabled="vm.busy">回查实例</button>
            <button type="button" ng-click="vm.cancel()" class="btn side-panel-button"
                    ng-if="vm.canReturn" ng-disabled="vm.busy">
                {{vm.server.status === 'InProgress' ? '取消并返回' : '返回任务清单'}}
            </button>
        </div>

        <div role="status">{{vm.message}}</div>
        <sit-property-grid ng-if="vm.server" sit-id="ppe_form_{{vm.taskId}}"
                           sit-layout="Vertical" sit-type="Fluid" sit-mode="edit" sit-columns="1">
            <sit-property sit-widget="sit-text" sit-value="vm.material"
                          sit-read-only="true">物料号</sit-property>
            <sit-property sit-widget="sit-text" sit-value="vm.attribute"
                          sit-read-only="true">属性号</sit-property>
            <sit-property sit-widget="sit-radio" sit-name="vm.answerGroup"
                          sit-options="vm.answerOptions" sit-value="vm.answer"
                          sit-validation="{required: true}"
                          sit-read-only="!vm.editable || vm.busy">佩戴情况</sit-property>
            <sit-property sit-widget="sit-textarea" sit-value="vm.note"
                          sit-validation="{maxlength: 255}"
                          sit-read-only="!vm.editable || vm.busy">佩戴说明</sit-property>
        </sit-property-grid>

        <div ng-if="vm.server">
            任务状态 {{vm.server.status}}，已保存的佩戴情况
            {{vm.server.answer === 'true' ? '已佩戴' : (vm.server.answer === 'false' ? '未佩戴' : '未选择')}}，
            已保存的说明 {{vm.server.note}}
        </div>
    </div>
    <div ng-if="!vm.ready"><i class="fa fa-spinner fa-spin fa-3x" aria-label="正在加载"></i></div>
</div>
```

#### 文件三：PPEConfirmationTask.js

在 Project Studio 创建组件后，保留生成的 `ComponentDefinition()`、`ComponentController.$inject` 和四个宿主回调。新增依赖时，按相同顺序修改 `$inject` 和控制器形参。`activate()` 调用 `init()` 初始化实例数据，再由 `exposeApi()` 暴露方法。本例在 `onComponentReady()` 首次加载任务，避免在 `init()` 重复查询。

从宿主的 `$stateParams.componentStateParams.taskId` 取 **任务实例 Id**，查 `Task / Task` 并展开 TaskParameters。提交时外层 TaskId 取此 Guid；两条 Parameters 分别使用当前实例中两个输出参数的 Id。组件绑定的 id、任务定义 Id 和业务记录 Id 各自标识不同对象。

本例假设 `TaskDeskApp` 已发布 `SaveTaskOutputs(TaskId, IsComplete, Parameters)`，每个参数行的类型为 `TaskOutputInput(Id, ParameterNId, ParameterValue)`，值最长 255 字符。核对 Alias、源命令、类型和 Handler。功能块在同一根命令内检查状态、权限、版本及参数归属，逐项调用 `UpdateTaskParameter`，仅在 IsComplete 为真时请求 `CompleteTask`，任一同步失败都向上传递。提交两个 Output，其他任务按实际方向和契约处理。

**完成请求与最终状态。** `response.data.Succeeded` 表示本次命令结果。只有按原 TaskId 读到 Completed 才设置 `self.isCompleted`。受理后若仍在执行，保留只读页面供回查。结果未知时也只查状态、输出及动作日志。明确收到业务拒绝且实例与原值一致才可修正后重提。任务已完成但输出不符时保留差异并核对，禁止再次完成。

组件用模块内的实例表阻止同一页面会话内重复提交和误暂停。该表只存待核对的 TaskId，刷新、跨客户端和并发写入须由服务端按实例、动作和业务请求标识查重并核对动作日志。重开待核对实例时，确认完成或由授权人员查明原动作未执行后再解除限制。

- 任务清单宿主提供 `taskList.service` 时，调用 `taskListService.pauseTask({Id: self.taskId})`，成功后设置 `taskListService.isCommandSuccess = true`。不要调用 `cancelTask` 或 `suspendTask`。
- 仅在没有该服务时直接调用 `Task / PauseTask`，用 `common.services.ui.authentication` 的 `getIdentity().unique_name` 传入当前用户。宿主调用失败或超时只回查，禁止换入口重发。

```javascript
(function () {
    'use strict';
    var awaitingCompletion = Object.create(null);
    angular.module('Demo.Tasks.TaskDeskApp').component('demoTasksTaskDeskAppPpeConfirmationTask', ComponentDefinition());

    function ComponentDefinition() {
        return {
            bindings: {
                name: '@',
                id: '@'
            },
            templateUrl: 'Demo.Tasks.TaskDeskApp/components/PPEConfirmationTask/PPEConfirmationTask.html',
            controller: ComponentController,
            controllerAs: 'vm'
        };
    }

    ComponentController.$inject = ['common.base', '$state', '$stateParams', '$q', '$injector', 'common.widgets.notificationTile.globalService'];
    function ComponentController(base, $state, $stateParams, $q, $injector, globalService) {
        var self = this;
        var instance, logger, backendService, taskListService;
        var pending, baseline, writing, leaving;
        var destroyed = false;
        var guid = /^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i;

        activate();

        function activate() {
            logger = base.services.logger.service.getModuleLogger('demoTasksTaskDeskAppPpeConfirmationTask');
            backendService = base.services.runtime.backendService;
            taskListService = $injector.has('taskList.service') ? $injector.get('taskList.service') : null;
            init();
            exposeApi();
        }

        function init() {
            logger.logDebug('Initializing component....', self.name);
            var context = $stateParams.componentStateParams || {};
            self.taskId = context.taskId;
            self.previousStateName = context.previousStateName;
            self.canReturn = !!self.previousStateName;
            self.answerGroup = 'ppeAnswer_' + self.taskId;
            self.answerOptions = [
                { label: '已佩戴', value: 'true' },
                { label: '未佩戴', value: 'false' }
            ];
            self.ready = false;
            self.busy = false;
            self.editable = false;
            self.isCompleted = false;
        }

        function exposeApi() {
            self._onComponentReady = onComponentReady;
            self._onComponentDestroy = onComponentDestroy;
            self._onComponentResize = onComponentResize;
            self._onDesignModeToggle = onDesignModeToggle;
            self.$onDestroy = onComponentDestroy;
            self.refresh = refresh;
            self.canSubmit = canSubmit;
            self.submit = submit;
            self.cancel = cancel;
        }

        function onComponentReady(compInstance) {
            if (destroyed || self.ready) return;
            instance = compInstance;
            self.ready = true;
            return refresh();
        }

        function onComponentDestroy() {
            if (destroyed) return leaving;
            destroyed = true;
            self.ready = false;
            instance = null;
            if (!self.isCompleted && guid.test(self.taskId)) {
                return writing ? writing.then(pauseTask) : pauseTask();
            }
        }

        function onComponentResize(size) {
            logger.logDebug('Component resized....' + size.width + ',' + size.height);
        }

        function onDesignModeToggle(isEnabled) {
            logger.logDebug('Design mode toggled....' + isEnabled);
        }

        function pauseTask() {
            if (self.isCompleted || awaitingCompletion[self.taskId]) return;
            if (!leaving) {
                leaving = loadTask().then(function (task) {
                    if (task.Status.StatusNId === 'InProgress' && !awaitingCompletion[self.taskId])
                        return requestPause();
                });
                leaving = leaving.catch(function (e) {
                    if (e) globalService.warning(e.message);
                });
            }
            return leaving;
        }

        function requestPause() {
            if (taskListService) {
                return taskListService.pauseTask({Id: self.taskId}).then(function (response) {
                    if (response === false) throw new Error('任务暂停失败');
                    if (response && response.data && response.data.Succeeded === false)
                        throw new Error(response.data.Error.ErrorMessage);
                    taskListService.isCommandSuccess = true;
                }, onBackendError);
            }
            var user = $injector.get('common.services.ui.authentication').getIdentity();
            if (!user || !user.unique_name) return $q.reject(new Error('无法识别当前用户'));
            var command = {
                appName: 'Task',
                commandName: 'PauseTask',
                params: {
                    Id: self.taskId,
                    User: user.unique_name
                }
            };
            return backendService.invoke(command).then(function (response) {
                if (!response || !response.data || response.data.Succeeded === undefined)
                    throw new Error('未收到暂停结果');
                if (response.data.Succeeded === false) throw new Error(response.data.Error.ErrorMessage);
            }, onBackendError);
        }

        function current() {
            var active = $stateParams.componentStateParams;
            return !destroyed && active && active.taskId === self.taskId;
        }

        function cancel() {
            if (!current() || self.busy || !self.canReturn || !guid.test(self.taskId)) return;
            return $q.when(pauseTask()).then(gotoPreviousPage);
        }

        function gotoPreviousPage() {
            return $state.go(self.previousStateName, {}, { reload: true });
        }

        function onBackendError(error) {
            backendService.backendError(error);
            return $q.reject(); // 框架已提示，停止查询或暂停的成功流程
        }

        function loadTask() {
            var op = {
                appName: 'Task',
                entityName: 'Task',
                options: '$expand=TaskParameters&$filter=Id eq ' + self.taskId
            };
            return backendService.findAll(op).then(function (r) {
                if (!r || r.succeeded !== true || !r.value || r.value.length !== 1)
                    throw new Error('未能读到唯一的任务实例');
                var t = r.value[0];
                if (String(t.Id).toLowerCase() !== self.taskId.toLowerCase() ||
                        t.TaskDefinitionNId !== 'PPEConfirmationTask' || t.TaskDefinitionRevision !== '01' ||
                        !t.Status || !t.Status.StatusNId)
                    throw new Error('任务身份、版本或读取字段不符');
                if (t.Status.StatusNId === 'Completed') {
                    self.isCompleted = true;
                    delete awaitingCompletion[self.taskId];
                }
                return t;
            }, onBackendError);
        }

        function read() {
            return loadTask().then(function (t) {
                if (!current()) return;
                if (!Array.isArray(t.TaskParameters)) throw new Error('缺少任务参数');
                function field(name, direction, type) {
                    var matches = t.TaskParameters.filter(function (p) { return p.NId === name; });
                    if (matches.length !== 1 || !guid.test(matches[0].Id) ||
                            matches[0].Direction !== direction || matches[0].ParameterType !== type)
                        throw new Error('请核对实例参数的唯一性、方向和类型：' + name);
                    return matches[0];
                }
                var answer = field('IsPPE', 'Output', 'Bool');
                var note = field('PPEDescription', 'Output', 'String');
                var raw = String(answer.ParameterValue).toLowerCase();
                return {
                    material: field('MaterialNId', 'Input', 'String').ParameterValue,
                    attribute: field('MaterialAttrNId', 'Input', 'String').ParameterValue,
                    status: t.Status.StatusNId,
                    readOnly: answer.IsReadOnly !== false || note.IsReadOnly !== false,
                    answerId: answer.Id, noteId: note.Id,
                    answer: ['false', 'true'].indexOf(raw) >= 0 ? raw : '',
                    note: note.ParameterValue || ''
                };
            });
        }

        function reconcile() {
            self.editable = false;
            if (!current()) return;
            return read().then(function (s) {
                if (!current() || !s) return;
                self.server = s;
                if (!pending && awaitingCompletion[self.taskId]) {
                    self.message = '完成结果待核对，请查看原任务与动作日志';
                    return;
                }
                var writable = !self.isCompleted && s.status === 'InProgress' && !s.readOnly;
                var draft = baseline && (self.answer !== baseline.answer || self.note !== baseline.note);
                var changed = baseline && (baseline.material !== s.material || baseline.attribute !== s.attribute ||
                    baseline.answerId !== s.answerId || baseline.noteId !== s.noteId);
                if (changed || (draft && !pending && (s.answer !== baseline.answer || s.note !== baseline.note))) {
                    self.message = '实例数据已变化。请保留草稿，核对后重新打开任务';
                    return;
                }
                if (pending) {
                    var matches = s.answer === pending.answer && s.note === pending.note;
                    if (pending.rejected) {
                        self.message = pending.error;
                        if (!writable || s.answer !== baseline.answer || s.note !== baseline.note) return;
                        pending = null;
                        self.editable = true;
                        return;
                    }
                    if (pending.complete && matches && s.status === 'Completed') {
                        self.message = '已回查，任务已完成且输出一致';
                        pending = null;
                        globalService.info(self.message);
                        if (self.canReturn) return gotoPreviousPage();
                    } else if (!pending.complete && matches) {
                        self.message = pending.accepted ? '已保存' : '回查的输出与草稿一致，请核对操作记录';
                        pending = null;
                    } else {
                        self.message = s.status === 'Completed' ? '任务已完成，输出不符，请核对' :
                            (pending.error || '请求已受理') + '。请回查状态和输出，勿重复提交';
                        return;
                    }
                } else {
                    self.message = draft ? '已保留未提交的输入' : '';
                    self.answer = draft ? self.answer : s.answer;
                    self.note = draft ? self.note : s.note;
                }
                baseline = s;
                self.material = s.material;
                self.attribute = s.attribute;
                self.editable = writable;
                if (!writable) self.message += ' 当前状态或参数只读';
            }).catch(function (e) {
                if (current()) self.message = e ? e.message : '回查失败，请重新回查实例';
            });
        }

        function refresh() {
            if (!guid.test(self.taskId)) { self.message = '缺少有效的任务实例 Id'; return; }
            if (!current() || self.busy) return;
            self.busy = true;
            return reconcile().finally(function () { self.busy = false; });
        }

        function canSubmit() {
            return !awaitingCompletion[self.taskId] && current() && self.editable && !self.busy &&
                (self.answer === 'true' || self.answer === 'false') &&
                self.note !== undefined && (!self.note || self.note.length <= 255);
        }

        function submit(complete) {
            if (!canSubmit()) return;
            self.busy = true;
            self.editable = false;
            pending = {answer: self.answer, note: self.note || '', complete: complete};
            var outputs = [
                {Id: baseline.answerId, ParameterNId: 'IsPPE', ParameterValue: pending.answer},
                {Id: baseline.noteId, ParameterNId: 'PPEDescription', ParameterValue: pending.note}
            ];
            var command = {
                appName: 'TaskDeskApp',
                commandName: 'SaveTaskOutputs',
                params: {
                    TaskId: self.taskId,
                    IsComplete: complete,
                    Parameters: outputs
                }
            };
            if (complete) awaitingCompletion[self.taskId] = true;
            writing = backendService.invoke(command).then(function (response) {
                if (response && response.data && response.data.Succeeded === true) {
                    pending.accepted = true;
                } else if (response && response.data && response.data.Succeeded === false) {
                    if (complete) delete awaitingCompletion[self.taskId];
                    pending.rejected = true;
                    pending.error = (response.data.Error && response.data.Error.ErrorMessage) || '提交被拒绝';
                    if (current()) globalService.warning(pending.error);
                } else {
                    pending.error = '未收到提交结果';
                }
            }, function (error) {
                pending.error = '提交结果未知';
                if (current()) backendService.backendError(error);
            }).then(function () {
                return reconcile();
            }).finally(function () {
                writing = null;
                self.busy = false;
            });
            return writing;
        }
    }
})();
```

### 3. 修改 UI 工程资源项

在 `TaskDeskApp.UserInterface.csproj` 中合并以下 Content 项，并核对根 module.js 已纳入工程。若定义修改后旧任务仍显示旧页面，读取该实例的 TaskUI、TaskDefinitionRevision、TaskParameters，再用新建实例对照。

```xml
<ItemGroup>
  <Content Include="Demo.Tasks.TaskDeskApp\components\demoTasksTaskDeskAppPpeConfirmationTask.json" />
  <Content Include="Demo.Tasks.TaskDeskApp\components\PPEConfirmationTask\PPEConfirmationTask.html" />
  <Content Include="Demo.Tasks.TaskDeskApp\components\PPEConfirmationTask\PPEConfirmationTask.js" />
</ItemGroup>
```

在 Project Studio 对 UserInterface 执行“生成 UI 应用程序文件”。核对 `app.js` 已依赖根模块，`default.html` 和 `default-debug.html` 的组件脚本区在根 `module.js` 后各含以下引用。仅有源码时按相邻组件补缺项，重新生成后复查一次。

```html
<script src="Demo.Tasks.TaskDeskApp/components/PPEConfirmationTask/PPEConfirmationTask.js"></script>
```

独立调试时检查 `config.js` 的 `applicationServiceUrls` 是否能解析跨 App 的 Task 读服务。按目标环境配置地址。构建 UI 和 App Installer 后核对包中的组件资源、DbInit 及版本。最终从任务宿主打开实例，检查是否收到 taskId。

### 4. 从任务清单联调

先定位任务流中创建实例、传入两个输入的节点。独立联调时也可用 Task App 的 CreateTask 创建测试实例，每次使用唯一的实例 NId，记录响应 TaskId。创建请求用 ParameterValues，后续更新才用带参数行 Id 的 Parameters。

```http
POST /sit-svc/Application/Task/odata/CreateTask
Content-Type: application/json

{"command":{"NId":"PPE-DEMO-001","TaskDefinitionNId":"PPEConfirmationTask","TaskDefinitionRevision":"01","ParameterValues":[{"ParameterNId":"MaterialNId","ParameterValue":"MAT-01"},{"ParameterNId":"MaterialAttrNId","ParameterValue":"PPE"}]}}
```

1. 新实例初始为 Created。按宿主流程激活至 Ready、启动至 InProgress 后打开。核对实例 TaskUI、JS 加载和模板路径。打开已保存实例时，原值 false 应回显为“未佩戴”。
2. 选择“未佩戴”，填写“面罩待补发”，点“仅保存”。页面的 invoke 接收 params，直接 HTTP POST 的外层是 command。以下报文的三个 Guid 都须替换为实测值。回查后任务仍可编辑，再次打开验证两个输出均已保存。

```http
GET /sit-svc/Application/Task/odata/Task?$expand=TaskParameters&$filter=Id%20eq%2040000000-0000-4000-8000-000000000001
```

```http
POST /sit-svc/Application/TaskDeskApp/odata/SaveTaskOutputs
Content-Type: application/json

{"command":{"TaskId":"40000000-0000-4000-8000-000000000001","IsComplete":false,"Parameters":[{"Id":"50000000-0000-4000-8000-000000000001","ParameterNId":"IsPPE","ParameterValue":"false"},{"Id":"50000000-0000-4000-8000-000000000002","ParameterNId":"PPEDescription","ParameterValue":"面罩待补发"}]}}
```

3. 在允许完成的用例点“确认并完成”。同一命令传 `IsComplete:true`，后台校验并更新输出，再以当前身份请求完成。由 `ActionOnTaskRequested` 订阅处理动作。模拟先读到 InProgress、再读到 Completed。前一次仅显示待核对，后一次确认输出一致才提示完成并返回。若已关页，在任务清单按原 TaskId 回查。
4. 命令返回 `response.data.Succeeded === false` 时，用 `globalService.warning` 显示 `response.data.Error.ErrorMessage`。回查确认实例仍可写且参数未变化后，保留草稿供修正。请求异常交给 `backendService.backendError`。超时或响应缺失时只回查，先核对动作日志。切换任务后，旧实例的回包和按钮都应失效。模拟另一客户端修改输出，带草稿回查时应提示冲突。服务端仍须处理两次读取之间的并发写入。
5. 分别测试直接关闭、仅保存后返回和完成被明确拒绝后取消。每次对仍在执行的原实例只发一次暂停，按原 Id 复查 Paused。完成请求超时、已受理但状态未迁移、已完成三种情况下关闭都应为零次暂停。分别模拟取消和销毁连续发生、发送中关闭及切换任务，检查没有重复操作。暂停请求失败或超时到任务清单核对原实例与动作日志。

独立联调 `PauseTask` 时替换原实例 Id 和当前登录名。已通过宿主暂停的实例无需再发此请求。

```http
POST /sit-svc/Application/Task/odata/PauseTask
Content-Type: application/json

{"command":{"Id":"40000000-0000-4000-8000-000000000001","User":"demo.operator"}}
```

**提交记录并完成任务。** 本例从 `TaskDeskApp` 只调用一次 `AddTaskRows`，别名指向功能块根命令 `SubmitTaskRecord`。TaskId 定位实例，外层 Items 是行，内层 Items 是明细。根命令生成表头并请求完成，响应无表头 Id。替换示例中的提交方法及输出比对逻辑，使用 TaskId 回查记录、任务状态及动作日志。此路径由根命令负责请求完成，页面禁止追加 SaveTaskOutputs 或 CompleteTask。

```http
POST /sit-svc/Application/TaskDeskApp/odata/AddTaskRows
Content-Type: application/json

{"command":{"TaskId":"40000000-0000-4000-8000-000000000003","Items":[{"NId":"ROW-01","Sequence":1,"Items":[{"NId":"D-01","Val":"A","Sequence":1}]}]}}
```

交付时列出实际新增、修改和复用的文件，核对父定义键、TaskUI 注册名、三个资源的 Content 项及请求字段。分别记录静态校验与 OP 中实测的组件加载、暂存、退出暂停、完成和回查结果。
