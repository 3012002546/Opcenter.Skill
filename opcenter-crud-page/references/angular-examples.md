## 基础组件：从一个输入框开始

在 AngularJS 屏幕中，HTML 写控件，控制器提供草稿和点击回调。使用 `controllerAs: 'vm'` 时，模板里的 `vm` 就是控制器实例。先看名称输入框：

```html
<label>名称
  <sit-text sit-value="vm.draft.Name" sit-validation="{required: true}"></sit-text>
</label>
```

在控制器内写 `var vm = this; vm.draft = {Name: ''};`。输入会写回 `vm.draft.Name`。点击保存时，从草稿里挑出命令需要的字段。示例里的 App、模块和命令均为教学名称，接入时替换成目标服务实际公开的名称。

### 按字段选择控件

| 字段或交互 | 控件与绑定 | 交给命令的值 |
|---|---|---|
| 文本、备注 | `sit-text`、`sit-textarea` 的 `sit-value` 绑字符串。按契约设置 `sit-validation` 的 `required`、`maxlength`。 | 取草稿字符串。编号 `"020"` 保留前导零。 |
| 数值 | `sit-numeric` 的 `sit-value` 绑数值，契约有上下限时设置 `sit-validation="{min: 0, max: 100}"` 等规则。 | 区分 `0` 和空值。若 bigint 或 decimal 可能超出 JavaScript Number 的精度，采用该契约支持的无损输入及序列化方式。 |
| 单选按钮 | `sit-radio` 用 `sit-name` 标识同组按钮，`sit-options` 传 `[{label, value}]`，`sit-value` 接收选中项的 value。 | 提交选中值，枚举值的类型对齐命令。 |
| 复选框 | `sit-checkbox` 的 `sit-value` 绑 `[{label, checked}]`。单个开关也可用只含一项的数组。 | 布尔参数取该项的 `checked`；多项选择给每项保存业务键，提交勾选的键。 |
| 下拉单选、多选 | `sit-select` 用 `sit-options`、`sit-to-display="'Name'"`、`sit-to-keep="'Id'"` 配置对象列表，`sit-value` 绑定选中对象。`sit-multi-select` 接收 `[{id,name}]`，通过 `sit-selected-string` 读写逗号分隔的选中 id。 | 单选取对象 Id；多选先处理空串，再按命令要求转换为键集合。 |
| 日期、实体选择 | 日期或日期时间分别用 `sit-datepicker`、`sit-date-time-picker` 配 `sit-value`。`sit-entity-picker` 用 `sit-datasource` 提供候选记录，`sit-selected-object` 接收所选实体。 | 日期按契约处理日期范围和时区；实体引用取对应的 Id 或业务键。 |
| 树形导航 | `<sit-tree sit-options="vm.treeOptions"></sit-tree>`；`treeOptions.data` 是含 `id`、`label` 和可选 `children` 的节点数组。在选项的 `$init` 中通过 `this.$subscribe('onNodeSelected', handler)` 订阅选中。 | 用 `eventArgs.node.id` 查询相应子项或详情，切换节点时清除旧选择。 |
| 管理列表、自定义表格 | 有筛选、分页、选中的列表用 `sit-item-collection-viewer`。逐行定义单元格的明细表可用 `<table sit-table="detailRows" sit-config="vm.tableConfig">`，行循环读取 `vm.tableConfig.data`，表头与单元格用同名 `sit-field`。 | 根据选中 Id 或已修改的明细草稿组包。分页列表的当前可见行只代表当前页。 |

### 直接写控件标签 · 自定义表单

下例演示名称、数量、模式和启用状态四类字段，可放入自己的新增或编辑模板。先初始化草稿与选项，再选择独立标签或属性表单。这里只练习控件和草稿绑定。保存、取消及其忙碌状态在后面的 Demo 表单控制器中实现；将字段接入页面时，应同时调整请求映射。

```js
var vm = this;
vm.draft = {Name: '', Quantity: null, Mode: null};
vm.modeOptions = [{label: '手动', value: 'M'}, {label: '自动', value: 'A'}];
vm.flags = [{label: '启用', checked: false}];

function buildParams() {
  return {
    Name: vm.draft.Name,
    Quantity: vm.draft.Quantity,
    Mode: vm.draft.Mode,
    Enabled: vm.flags[0].checked
  };
}
```

```html
<form name="vm.entryForm" ng-submit="vm.save()" novalidate>
  <label>名称
    <sit-text sit-value="vm.draft.Name" sit-validation="{required: true}"></sit-text>
  </label>
  <label>数量
    <sit-numeric sit-value="vm.draft.Quantity"></sit-numeric>
  </label>
  <fieldset>
    <legend>模式</legend>
    <sit-radio sit-name="entryMode" sit-options="vm.modeOptions"
               sit-value="vm.draft.Mode"></sit-radio>
  </fieldset>
  <sit-checkbox sit-value="vm.flags"></sit-checkbox>
  <button type="submit" ng-disabled="vm.entryForm.$invalid || vm.busy || vm.uncertain || vm.saved">保存</button>
  <button type="button" ng-click="vm.cancel()" ng-disabled="vm.busy">取消</button>
  <p role="alert">{{vm.error}}</p>
</form>
```

`sit-text` 和 `sit-numeric` 直接写回对应字段。独立 `sit-radio` 的 `sit-name="entryMode"` 是组名，`sit-options` 和 `sit-value` 是 AngularJS 表达式。复选框自带每项的标签，通过 `checked` 写回勾选状态。保存按钮用 `type="submit"`，点击或按回车均走表单的 `ng-submit` 一次；取消按钮只执行 `vm.cancel()`。

若模式选项较多，可以用下拉控件替换单选组。仍使用上面的 `vm.modeOptions`，将 `vm.selectedMode` 初始化为匹配当前值的选项对象，新增时可为 null。此时 `buildParams()` 中的 Mode 取 `vm.selectedMode ? vm.selectedMode.value : null`。

```html
<label>模式
  <sit-select sit-options="vm.modeOptions" sit-value="vm.selectedMode"
              sit-to-display="'label'" sit-to-keep="'value'"></sit-select>
</label>
```

### 使用属性表单 · 同一组字段

需要与现有 OP 侧栏对齐标签、列宽和查看/编辑模式时，把输入区域写成以下形式。此处 `sit-property` 的 `sit-name="'entryMode'"` 按表达式读取组名。两种模板共用同一份草稿和参数映射。

```html
<sit-property-grid sit-id="entry_form" sit-layout="Horizontal" sit-type="Fixed" sit-mode="edit" sit-columns="1">
  <sit-property sit-id="entry_name" sit-widget="sit-text" sit-value="vm.draft.Name"
                sit-validation="{required: true}">名称</sit-property>
  <sit-property sit-id="entry_quantity" sit-widget="sit-numeric"
                sit-value="vm.draft.Quantity">数量</sit-property>
  <sit-property sit-id="entry_mode" sit-name="'entryMode'" sit-widget="sit-radio" sit-value="vm.draft.Mode"
                sit-options="vm.modeOptions">模式</sit-property>
  <sit-property sit-id="entry_flags" sit-widget="sit-checkbox"
                sit-value="vm.flags">启用状态</sit-property>
</sit-property-grid>
```

编辑时用详情值初始化草稿，保留 `0` 和 `false`。

### 操作按钮：把点击交给控制器

列表命令栏中的 `sit-command` 接收函数引用。下面是一个最小的新增按钮，`vm.openAdd` 在列表控制器内定义。普通 HTML 按钮则写 `ng-click="vm.cancel()"`；侧栏按钮在 `sit-actions` 数组中写 `onClick: vm.save`。三种写法在后面的屏幕示例中都有对应的回调。

```html
<sit-command-bar sit-type="action" sit-layout="vertical">
  <sit-command sit-name="demo.reason.add" sit-icon="fa-plus" sit-type="main"
               sit-label="新增" sit-tooltip="新增原因代码" ng-click="vm.openAdd"></sit-command>
</sit-command-bar>
```

### 被宿主装配的 UIComponent

后面的 `<reason-editor>` 示例由页面直接挂载。若要让 OP 的宿主设计器识别组件并向实例传任务或父项，先对齐组件清单的 `uiComponent.identity.name/source`、Angular 注册名与模板，再对齐 `contracts` 中对外公开的方法、事件和属性。参照 `SampleReviewTask` 的生命周期：在 `_onComponentReady(compInstance)` 取得宿主实例后初始化上下文，在 `_onComponentDestroy` 清理实例持有的订阅和引用。父页面拥有当前任务或父键；子组件持有自己的草稿，提交成功后只由一方触发父级回读。把同一组件挂两次、移除其中一次，再操作另一实例，可以发现共享选择、重复监听和错误刷新。

### 控制器中的依赖怎样读

`$inject` 数组里的注册名按位置对应函数形参。例如 `['$state', 'Demo.ReasonApp.ReasonModule.ReasonScreen.service']` 对应 `function EditController($state, dataService)`。按当前控制器的用途选择依赖。

| 注册名 | 用途 |
|---|---|
| `$translate` | 模板用 `translate` 过滤器；控制器在语言资源就绪后用 `$translate.instant(key)` 取列标题等配置文本。 |
| `Demo.ReasonApp.ReasonModule.ReasonScreen.service` | 自己在 `-srv.js` 注册的服务，在控制器中可命名为 `dataService`。 |
| `$q` | AngularJS promise 服务。参数无效时可返回 `$q.reject(error)`；已有服务 promise 时直接返回。 |
| `$state`、`$stateParams` | 前者负责跳转，后者读取当前路由参数，如记录 id。 |
| `$scope`、`$rootScope` | 当前屏幕作用域和应用根作用域。表单有效性等局部事件用 `$scope` 监听；注册根监听时在页面销毁时解除。 |
| `common.base` | 从 `base.services.runtime.backendService` 获取后端服务，从 `base.services.sidePanel.service` 打开、关闭侧栏。 |
| `common.services.logger.service` | 用 `getModuleLogger(模块名)` 创建模块日志，记录动作名和结果，避免写入凭据或整份表单。 |

## Demo：接通查询和公开命令

示例服务 `ReasonApp` 公开实体集 `Reason` 和三个动作：`AddReason(NId,Name)`、`EditReason(Id,Name)`、`RemoveReason(Id)`。Id 是 Guid，NId 是唯一代码。替换 Demo 时，逐个请求查目标服务的 `/sit-svc/Application/<服务短名>/odata/$metadata`，核对实体集、导航、读取函数或动作，再查生成契约、发布名和写入语义。

**UI 放在哪个包，由页面入口决定；请求里的 `appName`，由谁公开这项能力决定。** FBApp 自己的 POM 通过本 App 访问，FBExtAp 加到宿主 POM 的实体链接或别名通过宿主访问。若页面直接消费另一个已部署 App 的公开入口，填写那个 App 的服务短名。逐项核对服务地址、用户在目标服务的授权和返回契约。模型依赖包、可查询的实体集、可执行的命令各有对应的声明。

| 入口 | 如何选择服务 |
|---|---|
| 普通独立页 | 列表、详情与回读使用目标 App 的实体集。新增、编辑和删除用同一 App 公开的三个写命令。 |
| 扩展侧栏 | 核对宿主的实体和写入别名，按宿主服务名调用。另一个服务提供选项时，分别核对读取权限。 |
| 宿主传入选中项 | 先检查父项标识和选择数量，再将明确需要的字段映射到参数。写入后回读受影响的数据。 |

### 根据发布契约和页面交互选服务

| 需求 | 在屏幕服务中调用 | 控制器怎样使用结果 |
|---|---|---|
| 按实体字段筛选、投影或按 Id 查详情 | `backendService.findAll({appName, entityName, options})` | 集合在 `result.value`，请求且返回总数时取 `result.count`。 |
| 查询需要业务入参，或读取后台计算好的投影 | `backendService.read({appName, functionName, params, options})` | 先核对发布的是 Reading Function，再按返回类型读结果。集合投影可接下文的 ICV。 |
| 标准页面新增、修改、删除，沿用框架请求反馈 | `backendService.invoke({appName, commandName, params})` | 该方法委托给 `commandService.invoke`。包装层按配置显示忙碌指示，并在请求被拒绝时处理错误弹层。页面仍须判断业务结果。 |
| 侧栏或嵌入组件自行管理提交锁、局部忙碌状态及错误提示 | `commandService.invoke({appName, commandName, params})` | 直接使用命令服务，页面负责反馈和解锁。返回结构沿用同一套命令结果处理。 |

**放在 `ReasonScreen-srv.js`。** 下例使用 `common.base` 提供的运行时服务。也可按注册名 `common.services.runtime.backendService` 或 `common.services.runtime.commandService` 直接注入。给 `invoke` 的 `params` 传业务字段，框架会将它包进 POST 请求体的 `command`。

```js
angular.module('Demo.ReasonApp.ReasonModule')
  .service('Demo.ReasonApp.ReasonModule.ReasonScreen.service', ReasonService);

ReasonService.$inject = ['common.base'];
function ReasonService(base) {
  var api = base.services.runtime.backendService;
  this.getAll = function (options) {
    return api.findAll({appName: 'ReasonApp', entityName: 'Reason', options: options});
  };
  function write(name, params) {
    return api.invoke({appName: 'ReasonApp', commandName: name, params: params});
  }
  this.create = function (params) { return write('AddReason', params); };
  this.update = function (params) { return write('EditReason', params); };
  this.delete = function (params) { return write('RemoveReason', params); };
}
```

### 用 Reading Function 给列表供数

仅当需求指定公开读取函数时，才额外增加远程调用。假设 ReasonApp 发布了 ReadReasonsByGroup(GroupNId)。分组选择和参数校验放在列表控制器，服务只透传已构造的参数与查询选项。

```js
this.findGroupPage = function (params, options) {
  return api.read({
    appName: 'ReasonApp',
    functionName: 'ReadReasonsByGroup',
    params: params,
    options: options
  });
};
```

接入读取函数时，控制器先检查分组已选，再用 dataService.findGroupPage({GroupNId: groupNId}, request.options) 取数。保留分页、结果校验和错误处理。切换分组后从第一页查询，快速切换时只采纳最新结果。

当前页读取成功且 `value: []` 表示没有匹配记录。对接服务端分页时，按筛选后的 `count` 计算总页数。函数若只支持一次返回有界小集合，可在成功后将 `result.value` 绑定到本地列表；大集合需要有总数的分页契约。部署时分别核对服务短名、函数公开名和入参。

模型驱动页可在内容的数据源里选 Reading Function。示例使用 ReasonApp 的 ReadReasonsByGroup，绑定 GroupNId，保留编辑器生成的 fullInfo。按函数返回字段配置列。手写 JS 的 appName 在清单中对应 app。

### 侧栏自行反馈时改用 commandService

在 `ReasonService` 内将原有 `write` 函数替换成下段即可。列表读取继续使用 `api.findAll` 或 `api.read`。

```js
function write(name, params) {
  var commandService = base.services.runtime.commandService;
  return commandService.invoke({
    appName: 'ReasonApp', commandName: name, params: params
  });
}
```

点击保存只走一个入口。沿用下文表单的 `vm.busy`、`then` 和 `finally`：从 `result.data.Succeeded` 判断命令是否成功；已声明的输出参数从 `result.data` 按契约取。业务拒绝时保留草稿，连接中断且结果未知时先回读再决定是否重试。两种服务都使用目标 App 的公开命令和服务端授权。使用包装层且已启用错误弹层时，侧栏可保留行内状态，同一错误只弹一次。

### 模型驱动按钮怎样打开自定义 AngularJS 侧栏

若字段可直接映射到一个命令，优先用后面的 `behavior.type: "command"`。若要读文件、按用户输入选择不同命令，或复用现有 AngularJS 表单，在对应 content 的 `actions` 中配置 `type: "view"`。运行时对 `action.params` 中的表达式求值，将结果放入子状态的 `$stateParams`，再加载蓝图。控制器注册在该 UI 包已有的 AngularJS 模块上，模板通过 `vm` 访问控制器。打开蓝图这一步只负责呈现侧栏，写操作放在确认按钮的处理函数中。

**新增和编辑共用一份模板。** `FilterElementConfigurationModule` 的 Add 无入参，Edit 传 `contents.FilterElementConfigurationPage.selectedItem`，都打开 `widgets/filter-element-config-setting.html`。控制器调用 `AddFilterRule` 或 `EditFilterRule`，两者都传 `{Items: [row]}`，更新时把所选记录的 Id 放到 `Items[0].Id`。开发同类页时可在两个动作的 `params` 中分别增加 `"mode": "'create'"`、`"mode": "'edit'"`（内层引号表示表达式中的字符串常量）。控制器按 mode 选命令；编辑入口缺 Id、详情已删除或无权读取时停止提交，避免丢失上下文后意外新增。

例如在宿主扩展配置的 ConfigurationKeys.actions 添加导入动作。下面的控制器名、路径和入参须与当前工程实际注册项匹配。若已有同名动作，直接编辑该项。

```json
{
  "change": "added",
  "id": "LoadSettings",
  "title": "Demo_ConfigEx_DemoConfigExApp.LoadSettings",
  "params": {"selectedItem": "contents.Master.selectedItem"},
  "show": {"expression": "activeContent === 'ConfigurationKeys' && contents.Master.selectedItem"},
  "behavior": {
    "type": "view",
    "displayMode": "sidePanel",
    "blueprint": {
      "controller": "Configuration_LoadSettingsController",
      "url": "Demo.ConfigEx.DemoConfigExApp/widgets/import-configurationKeys.html"
    },
    "onExit": {"refreshAndSelectContents": [{"content": "ConfigurationKeys"}]}
  }
}
```

在 `widgets/import-configurationKeys-ctrl.js` 打开侧栏时复制 `$stateParams.selectedItem` 作为本次导入的配置域。文件控件的 `fileVal.contents` 是 Base64；命令的 `JsonResult` 要 UTF-8 解码后的原始 JSON 字符串。下面的方法只组装参数，抛出的错误由表单转为本地化提示，保留用户选择。

```js
function buildImportParams(domain, fileVal) {
  if (!domain || !/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i.test(domain.Id))
    throw new Error('SelectConfigurationDomain');
  if (!fileVal || !fileVal.contents) throw new Error('SelectImportFile');
  var binary = atob(fileVal.contents);
  var bytes = new Uint8Array(binary.length);
  for (var i = 0; i < binary.length; i++) bytes[i] = binary.charCodeAt(i);
  var json = new TextDecoder('utf-8', {fatal: true}).decode(bytes);
  var data = JSON.parse(json);
  if (!data || !data.Key || typeof data.Key.NId !== 'string' || !data.Key.NId.trim())
    throw new Error('MissingConfigurationKey');
  return {ConfigurationAppDomainId: domain.Id, JsonResult: json};
}
```

确认时先组参；缺父项、缺文件、解码或校验失败均留在侧栏。再通过同一提交锁调用 `backendService.invoke({appName: 'Configuration', commandName: 'DemoConfigExApp_LoadSettings', params: params})`。服务端按配置域 Id 和 Key.NId 判重，同域重复时显示业务错误。这个命令未返回新配置键 Id，因此成功后保持父域选择，刷新 `ConfigurationKeys` 集合即可。

**采用上面的定向刷新时，同步改控制器成功分支。** 注入 `common.services.modelDriven.runtimeService`，初始化时保存 `var action = mdRuntimeSvc.initCustomAction();`。只有确认 `res.data.Succeeded === true` 后才关闭显式打开的侧栏。若取得运行时上下文，调用一次 `action.onExit()`，由框架按清单刷新并返回；若初始化返回 null，成功后用 `$state.go('^', {}, {reload: true})` 回退。取消只关闭并返回。只有命令返回可供该集合定位的键，才把键传给 `action.onExit(id)`。

若支持导出，查清选中项的 Id 或业务键及其唯一范围。跨域重名时使用已公开的复合键或唯一标识。只读导出成功无需刷新列表。

复用侧栏时，在各入口分别指定父项参数和成功后要刷新的 content。缺少父项时禁止提交。每个入口都要验证选中项与回读范围。

## Demo：把按钮、列名和提示做成多语言

先构建一次 UI 工程，在 Solution Studio 为 UI 应用启用目标语言。在前述业务目录的 `resources/` 中准备下面三个 UTF-8 JSON 文件。已有清单时合并条目，保留其他模块。核对这些文件已作为 Content 收入 UI 工程。

**`resources.json`** 将唯一资源名映射到文件前缀。值省略语言代码和扩展名。

```json
{"Demo_ReasonApp_ReasonModule": "Demo.ReasonApp.ReasonModule"}
```

**`Demo.ReasonApp.ReasonModule.en-US.json`**

```json
{
  "Demo_ReasonApp_ReasonModule": {
    "NId": "Code", "Name": "Name", "SearchCode": "Enter a code",
    "ListTitle": "Reason codes", "Id": "Record ID", "Save": "Save", "Cancel": "Cancel",
    "Refresh": "Refresh", "Add": "Add", "Details": "Details", "Edit": "Edit",
    "Delete": "Delete", "ConfirmDelete": "Delete the selected reason code?",
    "RefreshTip": "Reload the current list", "AddTip": "Add a reason code",
    "DetailsTip": "View the selected record", "EditTip": "Edit the selected record",
    "LoadFailed": "Could not load the list. Refresh to try again."
  }
}
```

**`Demo.ReasonApp.ReasonModule.zh-CN.json`**

```json
{
  "Demo_ReasonApp_ReasonModule": {
    "NId": "代码", "Name": "名称", "SearchCode": "输入代码",
    "ListTitle": "原因代码", "Id": "记录标识", "Save": "保存", "Cancel": "取消",
    "Refresh": "刷新", "Add": "新增", "Details": "详情", "Edit": "编辑",
    "Delete": "删除", "ConfirmDelete": "确认删除选中的原因代码吗？",
    "RefreshTip": "重新读取当前列表", "AddTip": "新增原因代码",
    "DetailsTip": "查看所选记录", "EditTip": "编辑所选记录",
    "LoadFailed": "列表读取失败，请刷新重试。"
  }
}
```

语言后缀与应用启用的语言代码完全一致。AngularJS 列表模板 把完整资源键交给 `translate` 过滤器；JS 用 `$translate.instant` 填充 ICV 的 `displayName` 和搜索提示。模型驱动页则在编辑器的屏幕、内容、动作或字段标签里直接填写键，如 `Demo_ReasonApp_ReasonModule.Name`。翻译范围是界面文案；OData 字段 `Name`、路由 Id、命令参数以及用户输入值继续使用原值。按钮之外的校验、确认、结果未知等提示也按相同方式补键。

如果宿主允许页面打开期间切换语言，`instant` 已写入配置的是当时的文本。切换完成后重新进入列表，或监听 `common.services.globalization.globalizationService.setLanguage` 重建显示配置并保留当前筛选；编辑页同时保留草稿。日期、数值的显示格式取当前 locale；`locales/locales.json` 管理区域格式脚本，业务译文放在 `resources/`。验收时分别以两种语言打开页面：出现完整键时先查清单、文件名和资源是否加载；部分文字仍为英文时再查该语言的叶子键和回退语言。

## Demo：列表、操作按钮和详情

**列表模板 `ReasonScreen-list.html`。** 给 ICV 一个有高度的容器。列表读取交给 `serverDataOptions`，因此模板只绑定 `sit-options`。在同一 `sit-command-bar` 内，每加一个动作就增加一个 `sit-command`，并在列表控制器上提供同名回调。这里演示刷新、新增、详情和编辑。

```html
<div class="content-area content-area-relative">
  <sit-command-bar sit-type="action" sit-layout="vertical">
    <sit-command sit-name="demo.reason.refresh" sit-icon="fa-refresh" sit-type="main"
                 sit-label="{{'Demo_ReasonApp_ReasonModule.Refresh' | translate}}"
                 sit-tooltip="{{'Demo_ReasonApp_ReasonModule.RefreshTip' | translate}}" ng-click="vm.refresh"></sit-command>
    <sit-command sit-name="demo.reason.add" sit-icon="fa-plus" sit-type="main"
                 sit-label="{{'Demo_ReasonApp_ReasonModule.Add' | translate}}"
                 sit-tooltip="{{'Demo_ReasonApp_ReasonModule.AddTip' | translate}}" ng-click="vm.openAdd"></sit-command>
    <sit-command sit-name="demo.reason.details" sit-icon="fa-list-alt" sit-type="main"
                 sit-label="{{'Demo_ReasonApp_ReasonModule.Details' | translate}}"
                 sit-tooltip="{{'Demo_ReasonApp_ReasonModule.DetailsTip' | translate}}" ng-show="!!vm.selectedId"
                 ng-click="vm.openDetails"></sit-command>
    <sit-command sit-name="demo.reason.edit" sit-icon="fa-edit" sit-type="main"
                 sit-label="{{'Demo_ReasonApp_ReasonModule.Edit' | translate}}"
                 sit-tooltip="{{'Demo_ReasonApp_ReasonModule.EditTip' | translate}}" ng-show="!!vm.selectedId"
                 ng-click="vm.openEdit"></sit-command>
  </sit-command-bar>
  <p role="alert">{{vm.error}}</p>
  <div ng-attr-id="{{vm.viewerOptions.containerID}}" style="height: 420px">
    <sit-item-collection-viewer sit-options="vm.viewerOptions"></sit-item-collection-viewer>
  </div>
</div>
```

**列表控制器 `ReasonScreen-list-ctrl.js`。** 将以下函数用于生成路由的 `controller`，保留 `controllerAs: 'vm'`。筛选栏的 `s/q/f` 分别启用排序、快速搜索和条件筛选。默认按唯一业务键 NId 排序，使页边界稳定。请求开始时清掉旧选择，用户选中当前页的行后再开放详情和编辑。

```js
ListScreenController.$inject = ['$scope', '$state', 'Demo.ReasonApp.ReasonModule.ReasonScreen.service', '$translate'];
function ListScreenController($scope, $state, dataService, $translate) {
  var vm = this;
  var root = 'home.Demo_ReasonApp_ReasonModule_ReasonScreen';
  var pageRows = [];
  function label(key) { return $translate.instant('Demo_ReasonApp_ReasonModule.' + key); }
  vm.selectedId = null;
  vm.viewerOptions = {
    containerID: 'reasonList' + $scope.$id,
    viewOptions: 'g',
    selectionMode: 'single',
    uniqueID: 'Id',
    tileConfig: {titleField: 'NId'},
    gridConfig: {columnDefs: [
      {field: 'NId', displayName: label('NId')},
      {field: 'Name', displayName: label('Name')}
    ]},
    filterBarOptions: 'sqf',
    filterFields: [
      {field: 'NId', displayName: label('NId'), type: 'string', widget: 'sit-text', default: true},
      {field: 'Name', displayName: label('Name'), type: 'string', widget: 'sit-text'}
    ],
    quickSearchOptions: {enabled: true, field: 'NId', placeholderText: label('SearchCode')},
    sortInfo: {field: 'NId', direction: 'asc', fields: [{field: 'NId', displayName: label('NId')}]},
    enablePaging: true,
    pagingOptions: {pageSize: 25},
    serverDataOptions: {
      appName: 'ReasonApp', dataEntity: 'Reason',
      optionsString: '$select=Id,NId,Name', dataService: {findAll: findPage}
    },
    onSelectionChangeCallback: function (items) {
      var row = items && items[0];
      vm.selectedId = row && pageRows.some(function (x) { return x.Id === row.Id; })
        ? row.Id : null;
    }
  };

  function findPage(request) {
    vm.error = '';
    vm.selectedId = null;
    pageRows = [];
    return dataService.getAll(request.options).then(function (result) {
      if (!result || result.succeeded !== true || !Array.isArray(result.value) || result.count == null)
        throw new Error('缺少有效的列表数据或总数');
      pageRows = result.value;
      return result;
    }).catch(function (error) {
      vm.error = label('LoadFailed');
      throw error;
    });
  }

  vm.refresh = function () {
    vm.selectedId = null;
    if (vm.viewerOptions.refresh) vm.viewerOptions.refresh();
  };
  vm.openAdd = function () { return $state.go(root + '.add'); };
  vm.openDetails = function () {
    if (vm.selectedId) return $state.go(root + '.select', {id: vm.selectedId});
  };
  vm.openEdit = function () {
    if (vm.selectedId) return $state.go(root + '.edit', {id: vm.selectedId});
  };
}
```

每页 25 条时第二页应带 $top=25&$skip=25。ICV 将排序、筛选和 $count=true 等选项传入 findPage，控制器将 request.options 原样交给服务。核对返回的 value 与 count 分别为当页记录和筛选后的总数。

**放在 `ReasonScreen-select-ctrl.js`。** 详情路由读取 `$stateParams.id`。将下段放在详情控制器内，注入 `$stateParams` 和上述屏幕服务 `dataService`。在 `ReasonScreen-select.html` 中用 `{{vm.row.NId}}`、`{{vm.row.Name}}` 显示记录，用 `role="alert"` 显示错误。直接访问带 Id 的链接也会查询详情。 在详情和编辑控制器中分别放入下方 readOne，并注入 $q。实际生成时由随包的 read-one.js.tpl 展开。

```js
function readOne(id) {
  if (typeof id !== 'string' || !/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i.test(id))
    return $q.reject(new Error('记录标识无效'));
  return dataService.getAll('$select=Id,NId,Name&$filter=Id eq ' + id + '&$top=2').then(function (r) {
    if (!r || r.succeeded === false || !Array.isArray(r.value) || r.value.length !== 1 ||
        !r.value[0] || String(r.value[0].Id).toLowerCase() !== id.toLowerCase())
      throw new Error('详情未唯一命中');
    return r.value[0];
  });
}

var vm = this;
vm.row = null;
readOne($stateParams.id).then(function (row) {
  vm.row = row;
}, function (error) {
  vm.error = (error && error.message) || '无法读取所选记录';
});
```

## 普通 AngularJS 页面如何使用内置模板

以随包的 [目录条目规格](../assets/crud.example.json) 为例。新建页面时替换命名空间、应用名、服务地址、模块、实体、字段与命令名，再按[生成步骤](screen-style.md)预览。没有目标工程时，运行脚本目录中的 test_registration.py 即可在独立临时目录生成两种示例并完成静态验收。

| 操作 | 对应模板和检查 |
| --- | --- |
| 列表 | [控制器](../assets/screen/Screen-list-ctrl.js.tpl)中的 initGridOptions 组装列、过滤、排序和分页。[列表 HTML](../assets/screen/Screen-list.html.tpl) 绑定命令栏与 ICV。保留控件传入的 $filter、$orderby、$skip、$top、$count。切换筛选后复查总数和第二页。 |
| 详情 | [只读控制器](../assets/screen/Screen-select-ctrl.js.tpl)直接用路由 Id 构造 GET，检查唯一命中并映射显示值。直接导航也要能打开。 |
| 新增 | [新增控制器](../assets/screen/Screen-add-ctrl.js.tpl)创建草稿并加载本页选项。选择控件映射为命令需要的原始类型。提交成功按返回的 Id 回读。 |
| 编辑和停用 | [编辑控制器](../assets/screen/Screen-edit-ctrl.js.tpl)校验可写状态、标识和版本。停用语义需要业务确认。保留原始时间精度，不能把 false、零和空值混为一谈。 |
| 请求 | [服务](../assets/screen/Screen-srv.js.tpl)仅转发 OData GET 和三个公开写命令。结果校验、错误提示和重查由发起页处理。 |

**扩展场景。** 只有明确要求文件导入时才增加文件选择与专用公开命令。确认允许的文件格式、大小、工作表、表头、空数据含义、重复键和精度。解析与行校验在侧栏控制器完成。多字段分组用结构化键，数值不得超出可表示精度。服务仅转发已组装的请求。无返回 Id 时按已确认的业务键或任务状态查询，禁止因回读失败重复写入。

## Demo：新增与编辑表单

**模板。** 将下面的输入区用于 `ReasonScreen-add.html` 和 `ReasonScreen-edit.html`。新增时可填写 NId，编辑时由路由 Id 加载记录，代码只读。表单校验由 AngularJS 汇总，命令成功后回父列表刷新。

```html
<form name="vm.entryForm" ng-submit="vm.save()" novalidate>
  <fieldset ng-if="vm.draft" ng-disabled="vm.busy || vm.saved || vm.uncertain">
    <label>代码 <sit-text sit-value="vm.draft.NId" ng-readonly="!!vm.draft.Id"
                         sit-validation="{required: true, maxlength: 64}"></sit-text></label>
    <label>名称 <sit-text sit-value="vm.draft.Name"
                         sit-validation="{required: true, maxlength: 128}"></sit-text></label>
    <button type="submit" ng-disabled="vm.entryForm.$invalid">保存</button>
  </fieldset>
  <button type="button" ng-click="vm.cancel()" ng-disabled="vm.busy">取消</button>
  <p role="alert">{{vm.error}}</p>
</form>
```

**控制器。** 在生成的新增 state 上加 `resolve: {editing: function () { return false; }}`，编辑 state 上对应返回 `true`。在两个控制器的 `$inject` 和形参中按相同顺序接入 `editing`、`$scope`、`$state`、`$stateParams` 和屏幕服务（形参 `dataService`）。下段是共用的函数体。即使编辑链接缺失 Id，控制器仍走详情校验；只有按键查询成功才创建编辑草稿。

```js
var vm = this;
var active = true;
$scope.$on('$destroy', function () { active = false; });
vm.draft = editing ? null : {NId: '', Name: ''};
if (editing) {
  readOne($stateParams.id).then(function (row) {
    if (active) vm.draft = angular.copy(row);
  }, function (error) {
    if (active) vm.error = (error && error.message) || '无法读取待编辑记录';
  });
}
vm.busy = false;
vm.uncertain = false;
vm.saved = false;
vm.returnToList = function (reload) { return $state.go('^', {}, {reload: reload}); };
vm.cancel = function () {
  if (!vm.busy) return vm.returnToList(vm.saved || vm.uncertain);
};
vm.save = function () {
  if (vm.busy || vm.uncertain || vm.saved || !vm.draft || !vm.entryForm || !vm.entryForm.$valid) return;
  vm.busy = true;
  vm.error = '';
  function report(result) {
    if (!active) return;
    var data = result && result.data;
    if (result && result.status === 403) {
      vm.error = '当前账号无权执行此操作。';
    } else if (data && data.Succeeded === false) {
      vm.error = (data.Error && data.Error.ErrorMessage) || '保存被拒绝';
    } else {
      vm.uncertain = true;
      vm.error = '提交结果待核对，请返回列表查询。';
    }
  }
  var params = editing ? {Id: vm.draft.Id, Name: vm.draft.Name} : {NId: vm.draft.NId, Name: vm.draft.Name};
  var request = editing ? dataService.update(params) : dataService.create(params);
  return request.then(function (result) {
    if (!active) return;
    if (result && result.data && result.data.Succeeded === true) {
      vm.saved = true;
      return vm.returnToList(true).catch(function () {
        vm.error = '已保存。返回列表失败，请再次返回并刷新。';
      });
    }
    report(result);
  }, report).finally(function () { vm.busy = false; });
};
```

用户可能在请求进行中用菜单或浏览器后退离开。上例通过作用域的销毁事件停止旧回调驱动导航，已发出的命令仍由服务端处理。再次进入时按记录键回读。若业务要求保留未提交输入，还需覆盖菜单、浏览器后退和切换父记录等实际离开路径；有修改时提供继续编辑或放弃的选择。按钮禁用只覆盖当前屏幕上的重复点击。

### 侧栏的保存、取消与关闭

若表单显示在侧栏中，把下方 `sit-side-panel` 用作新增或编辑模板，底部用 `sit-actions` 提供按钮。下面的 JS 接在表单控制器的 `vm.save`、`vm.cancel` 定义后，复用已有的 `$scope`，再注入 `common.base`（形参 base）。

```html
<sit-side-panel sit-title="原因代码" sit-actions="vm.actions" sit-close="vm.closeButton">
  <ng-form name="vm.entryForm" ng-if="vm.draft">
    <label>名称
      <sit-text sit-value="vm.draft.Name" sit-validation="{required: true, maxlength: 128}"></sit-text>
    </label>
    <label>代码 <sit-text sit-value="vm.draft.NId" ng-readonly="!!vm.draft.Id"
                         sit-validation="{required: true, maxlength: 64}"></sit-text></label>
  </ng-form>
  <p role="alert">{{vm.error}}</p>
</sit-side-panel>
```

```js
var saveButton = {label: '保存', visible: true, enabled: false, onClick: vm.save};
var cancelButton = {label: '取消', visible: true, enabled: true, onClick: vm.cancel};
vm.actions = [saveButton, cancelButton];
vm.closeButton = {onClick: vm.cancel};
// base 是注入的 common.base。此布局进入时打开侧栏，离开时关闭。
var panel = base.services.sidePanel.service;
panel.open({mode: 'e', size: 'large'});
vm.returnToList = function (reload) {
  return $state.go('^', {}, {reload: reload}).then(function (state) {
    panel.close();
    return state;
  });
};
$scope.$watchGroup(['vm.entryForm.$valid', 'vm.busy', 'vm.uncertain', 'vm.saved'], function (state) {
  saveButton.enabled = !!state[0] && !state[1] && !state[2] && !state[3];
  cancelButton.enabled = !state[1];
});
```

## 主从页面：树选节点，明细表换行集

例如给模块增加 `RecordScreen`，将 HTML 放在 `RecordScreen-select.html`，在 `RecordScreen-select-ctrl.js` 中把下方函数绑定为该 state 的控制器，保留 `controllerAs: 'vm'`。示例用内存草稿演示“记录 → 行 → 明细”：选择表头列出各行的明细，选择某一行只显示该行的明细，取消选择即清空表格。在已有详情页中，将 `draft` 替换为按已发布契约读取的完整数据；分页读取子项时，按当前父 Id 另发请求，只接纳仍属于当前选中节点的响应。

```html
<div class="content-area">
  <sit-command-bar sit-type="action" sit-layout="vertical">
    <sit-command sit-name="demo.record.expand" sit-icon="fa-folder-open" sit-type="main"
                 sit-label="展开记录" sit-tooltip="展开表头下的记录行"
                 ng-click="vm.expandRecord"></sit-command>
  </sit-command-bar>
  <sit-tree sit-options="vm.treeOptions"></sit-tree>
  <h3>{{vm.heading}}</h3>
  <table sit-table="recordDetails" sit-config="vm.tableConfig" class="table">
    <thead><tr>
      <th sit-field="RowCode">记录行</th>
      <th sit-field="NId">明细编号</th>
      <th sit-field="Val">值</th>
    </tr></thead>
    <tbody><tr ng-repeat="detail in vm.tableConfig.data">
      <td sit-field="RowCode">{{detail.RowCode}}</td>
      <td sit-field="NId">{{detail.NId}}</td>
      <td sit-field="Val">{{detail.Val}}</td>
    </tr></tbody>
  </table>
  <p ng-if="!vm.tableConfig.data.length">当前没有可显示的明细。</p>
</div>
```

```js
function RecordDetailController() {
  var vm = this;
  var draft = {Id: 'head-1', NId: '记录 A', Items: [
    {Id: 'row-1', NId: '行 A', Items: [{NId: 'D01', Val: '10'}]},
    {Id: 'row-2', NId: '行 B', Items: [{NId: 'D02', Val: '20'}]}
  ]};
  vm.heading = '请选择记录或记录行';
  vm.tableConfig = {
    selectionMode: 'none', data: [],
    fields: {
      RowCode: {displayName: '记录行'},
      NId: {displayName: '明细编号'},
      Val: {displayName: '值'}
    }
  };
  vm.treeOptions = {
    enableMultiselection: false,
    data: [{
      id: draft.Id, label: draft.NId, expanded: true,
      children: draft.Items.map(function (row) { return {id: row.Id, label: row.NId}; })
    }],
    $init: function () {
      this.$subscribe('onNodeSelected', function (eventArgs) {
        var node = eventArgs.node;
        vm.heading = node.selected ? node.label : '请选择记录或记录行';
        vm.tableConfig.data = [];
        if (!node.selected) return;
        var rows = node.id === draft.Id ? draft.Items :
          draft.Items.filter(function (row) { return row.Id === node.id; });
        rows.forEach(function (row) {
          row.Items.forEach(function (detail) {
            vm.tableConfig.data.push({RowCode: row.NId, NId: detail.NId, Val: detail.Val});
          });
        });
      });
    }
  };
  vm.expandRecord = function () {
    var api = vm.treeOptions.api;
    if (api && api.expandNodes) api.expandNodes(vm.treeOptions.data[0], true);
  };
}
```

 `sit-tree` 按节点 id 识别选择和展开，`onNodeSelected` 在取消选择时也会触发。不同层级应使用互不冲突的节点键。`sit-table` 在原生 table 上读取 `sit-config`、表头和行模板；`th` 与 `td` 的 `sit-field` 一一对应。这张表只展示已加载明细；需要服务端筛选与分页的主列表使用上面的 ICV 配置。

## 内置单文件示例：在已有页面挂载原因代码编辑器

将以下组件代码放入 UIComponent 的 JS 文件。示例假设宿主已加载 AngularJS 模块 `Demo.ReasonApp`、`common.base`、ICV 和文本控件。本例用 ICV 显示可一次读完的小型原因表。选中记录后点击“编辑所选”，把行复制到草稿，两个 `sit-text` 绑定代码和名称。查询入口是 `ReasonApp / Reason`，教学写入口分别是 `AddReason(NId,Name)`、`EditReason(Id,Name)`、`RemoveReason(Id)`。改名只需要 Id、Name，列表投影包含这个表单的全部字段。此例使用内联模板，适合已有页面只嵌入一块编辑区的场景；使用 UIComponent 向导时可把模板移至生成的 HTML。命令响应从 `data.Succeeded` 读取业务结果。

```javascript
angular.module('Demo.ReasonApp').component('reasonEditor', {
  template: [
    '<section><p role="alert">{{$ctrl.error}}</p><p role="status">{{$ctrl.status}}</p>',
    '<fieldset ng-disabled="$ctrl.busy">',
    '<button ng-click="$ctrl.refresh()">刷新列表</button>',
    '<button ng-if="$ctrl.uncertain" ng-click="$ctrl.reconciled()">已核对服务端结果，结束本次操作</button>',
    '<fieldset ng-disabled="$ctrl.uncertain || !$ctrl.loaded">',
    '<div ng-attr-id="{{$ctrl.viewerOptions.containerID}}" style="height: 260px">',
    '<sit-item-collection-viewer sit-data="$ctrl.rows" sit-options="$ctrl.viewerOptions"></sit-item-collection-viewer></div>',
    '<button ng-disabled="!$ctrl.selected" ng-click="$ctrl.select($ctrl.selected)">编辑所选</button>',
    '<form name="reasonForm" ng-submit="reasonForm.$valid && $ctrl.save()">',
    '<label>代码 <sit-text sit-value="$ctrl.edit.NId" ng-readonly="!!$ctrl.edit.Id"',
    ' sit-validation="{required: true, maxlength: 64}"></sit-text></label>',
    '<label>名称 <sit-text sit-value="$ctrl.edit.Name"',
    ' sit-validation="{required: true, maxlength: 128}"></sit-text></label>',
    '<button type="submit">保存</button></form>',
    '<button ng-click="$ctrl.select({})">新建 / 取消</button>',
    '<button ng-disabled="!$ctrl.edit.Id" ng-click="$ctrl.askDelete=true">删除</button>',
    '<button ng-if="$ctrl.askDelete" ng-click="$ctrl.remove()">确认删除 {{$ctrl.edit.NId}}</button>',
    '</fieldset></fieldset></section>'
  ].join(''),
  controller: ['common.base', '$q', '$scope', function (base, $q, $scope) {
    var vm = this;
    var api = base.services.runtime.backendService;
    vm.edit = {};
    vm.rows = [];
    vm.viewerOptions = {
      containerID: 'reasonList' + $scope.$id,
      tileConfig: {titleField: 'NId'},
      viewOptions: 'g',
      selectionMode: 'single',
      gridConfig: {columnDefs: [
        {field: 'NId', displayName: '代码'},
        {field: 'Name', displayName: '名称'}
      ]},
      onSelectionChangeCallback: function (items) {
        vm.selected = items.length ? items[0] : null;
      }
    };
    function load() {
      vm.loaded = false;
      vm.selected = null;
      return api.findAll({appName:'ReasonApp', entityName:'Reason',
        options:'$select=Id,NId,Name&$orderby=NId,Id'}).then(function (result) {
        if (!result || !result.succeeded || !Array.isArray(result.value))
          throw new Error('列表读取失败');
        vm.rows = result.value;
        vm.loaded = true;
      });
    }
    function run(action) {
      if (vm.busy) return;
      vm.busy = true;
      vm.error = '';
      return $q.when().then(action).catch(function (err) {
        var detail = err && err.data && err.data.error;
        vm.error = (detail && detail.errorMessage) || (err && err.message) || '服务调用失败';
      }).finally(function () { vm.busy = false; });
    }
    vm.select = function (row) { vm.edit = angular.copy(row); vm.askDelete = false; };
    function write(commandName, params) {
      if (vm.uncertain || !vm.loaded) return;
      return run(function () {
        vm.status = '';
        function unknown() {
          vm.uncertain = true;
          vm.status = '提交结果待核对。请刷新列表，按所选 Id 或代码核对后再操作。';
        }
        return api.invoke({appName:'ReasonApp', commandName:commandName, params:params})
          .then(function (result) {
            var data = result && result.data;
            if (data && data.Succeeded === false)
              throw new Error((data.Error && data.Error.ErrorMessage) || '命令被拒绝');
            if (!data || data.Succeeded !== true) return unknown();
            vm.status = '命令已成功。';
            vm.select({});
            return load();
          }, function (err) {
            var data = err && err.data;
            if (err && err.status === 403) throw new Error('当前账号无权执行此操作。');
            if (data && data.Succeeded === false)
              throw new Error((data.Error && data.Error.ErrorMessage) || '命令被拒绝');
            unknown();
            throw err;
          });
      });
    }
    vm.refresh = function () { return run(load); };
    vm.reconciled = function () {
      return run(function () {
        return load().then(function () {
          vm.uncertain = false;
          vm.status = '';
          vm.select({});
        });
      });
    };
    vm.$onInit = vm.refresh;
    vm.save = function () {
      var x = vm.edit;
      if (x.Id) return write('EditReason', {Id:x.Id, Name:x.Name});
      return write('AddReason', {NId:x.NId, Name:x.Name});
    };
    vm.remove = function () {
      if (vm.askDelete && vm.edit.Id) return write('RemoveReason', {Id:vm.edit.Id});
    };
  }]
});
```

在宿主内容区挂载 `<reason-editor></reason-editor>`。用专用代码 R01 新建、改名、确认删除。改名被拒绝时应保留输入；写成功后列表读取失败时应同时看到成功状态和查询错误，刷新只发读请求。若提交结果未知，核实服务端结果后再结束本次操作。
