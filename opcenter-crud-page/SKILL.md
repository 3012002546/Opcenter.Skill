---
name: opcenter-crud-page
description: 为 Opcenter 独立 App 或扩展宿主开发 CRUD 页面。用于创建 .mdui 或 AngularJS 页面，选用 OP 表单与列表控件，接通查询、详情和公开命令，并验证单表或主从操作。
---

# 开发 Opcenter CRUD 页面

## 协作约定

本 Skill 负责菜单、Screen、普通 UIComponent、控件、草稿和公开服务调用。任务清单打开的执行组件由交互 Task 负责注册、实例参数、暂停和完成，本 Skill 只提供所需的界面片段。独立做普通页面时直接从目标 POM、服务配置和环境元数据取得契约。

先确定入口所在包、宿主、服务短名、发布名、请求和响应字段及回读键。源命令与页面公开名分开记录，缺少整单命令时交回后台。用 `result.data.Succeeded` 判断命令结果，读取集合取 `result.value`。按需交付 UI 工程项和待构建的解决方案，实际构建、部署按请求执行。自定义包、路径和业务操作使用教学名，接入时逐项替换为同一版本工程的真实值。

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

## 先决定“保存”要完成哪件事

从操作者的动作倒推页面结构。先说清点哪一次按钮会写哪些数据、允许什么状态、失败后应看到什么，再选控件。同一张主从表可以有两种完全不同的保存方式。

| 业务动作 | 页面如何组织 | 后端需要提供什么 |
|---|---|---|
| 修改一条配置 | 单页列表选中 Id，打开侧栏取得可编辑详情，保留只读字段，按命令字段组包。 | 目标服务上的实体集或详情函数、单条更新命令、必需字段，以及缺失和清空的含义。若要求防止覆盖他人的修改，还须有可校验的预期版本。 |
| 给已有物料增加或修改一条规格 | 用主从 `.mdui`。父 Id 限定当前明细集合，每次写一行，成功后刷新该父项下的明细。 | 可按父键查询的明细，以及独立增改删命令。若父项状态限制写入或禁止跨父移动，由服务端校验状态、权限和归属。 |
| 填完多行记录后完成一个任务 | 暂存在同一份草稿里，增行、删行、翻页属于本地操作。最后一次提交传任务键和嵌套行。退出前若有未提交修改，按业务要求保留草稿或提示放弃。 | 能承接整次提交的公开入口。需要全部成功或全部回滚时，由拥有这些数据的功能块根命令控制事务。页面连续调用多个根命令时要能表示部分成功。 |

开发前用一个实际动作写出这条对应关系：**可见入口和所选键 → 从哪个服务读取哪些字段 → 哪些字段进入草稿 → 调哪个公开命令、以什么状态或版本为前提 → 用哪个响应键回读哪一层**。UI 负责选择、输入、暂存和展示结果；屏幕服务负责请求和响应映射；校验业务状态、授权和持久化由服务端完成。只有读模型时可以交付只读页；缺少整单命令时先列清缺口，逐行动作仅适用于允许逐行提交的业务。

## 项目位置与要开发的文件

以原因代码管理为例。App 短名为 `ReasonApp`，UI 命名空间为 `Demo.ReasonApp`。在解决方案中展开 **ReasonApp.UserInterface → Demo.ReasonApp**；下文的 `components/`、`modules/`、`resources/` 都从这里算起。

第一次做模型驱动页，可沿下面两条路径从文件走到请求。建好文件后，先用“模型驱动页从哪里注册”核对入口，再填写业务字段。

| 要做的页面 | 从哪个文件开始 | 接下来照哪一节做 |
|---|---|---|
| 独立 App 中的一张配置表 | 在 AdapterApp 的 UI 业务目录 `modules/` 新建 **UI Model-Driven Module**，用自己的模块名和 Screen id。已有对照模块名为 `InteroperationConfigurationDrivenModule`，布局选 `singleEntity`。 | “从空模块建到可导航的 Screen”给出完整清单；“对照教学版 InteroperationConfiguration 单页”给出服务、字段、请求和返回键。 |
| 物料主表下的规格标签 | 交付单独入口时新建 `MaterialSpecsDemo.mdui`（完整文件名含 UI 命名空间）。交付到宿主原有物料页时，打开扩展工程已有的 `MaterialEngineering.ext`，定位物料 Screen 后加明细 content。 | “模型驱动主从页”给出两种入口的 state、明细完整清单，以及从父物料到一条规格写入的请求顺序。 |

### 在 Project Studio 中选创建方式

| 要交付什么 | 在哪里点“添加 → 新项”（Visual C# → Web） | 会创建什么，接下来改哪里 |
|---|---|---|
| 嵌入已有页面的一块编辑区 | 右键 `components/`，选 **UIComponent**，命名为 `ReasonEditor`。在向导中填写标题、尺寸及需要的方法、事件和属性。 | `components/ReasonEditor/ReasonEditor.html` 写模板，`ReasonEditor.js` 写注册与控制器。同级 `components/<组件注册名>.json` 保存组件清单。用清单的 `identity.source` 挂载，核对 `uiComponent.identity.name` 与 JS 注册名、`templateUrl` 与 HTML 路径。修改向导契约后同步修改 JS。 |
| 可导航的 AngularJS 管理页 | 右键 `modules/` 添加 **UI Module**，命名为 `ReasonModule`。再右键新建的 `modules/ReasonModule/` 添加 **UI Module Screen**，命名为 `ReasonScreen`。 | 第一步生成模块清单与模块目录里的 `module.js`。第二步在该目录直接生成下面四对 HTML/控制器和一个屏幕服务。 |
| 标准模型驱动列表和动作 | 构建包含目标实体的 POM，在 UI 工程启动 **Start UI Model-Driven Server**。右键 `modules/` 添加 **UI Model-Driven Module**，例如命名为 `UIModelDrivenModule1`。 | 生成 `modules/Demo.ReasonApp.UIModelDrivenModule1.mdui`。右键打开 **Open UI Model-Driven Module Editor**，点 **+ → Screen**，在同一清单配置布局、内容和动作。更新 POM 后重新构建并重启编辑服务。 |

### 标准管理页的文件分工

| 位置 | 开发内容 |
|---|---|
| 业务目录根部的 `module.js` | App 的 AngularJS 模块。沿用现有模块加载方式，确保子模块参与初始化。 |
| `modules/Demo.ReasonApp.ReasonModule.json` | 模块清单。列表 state id 要和列表控制器文件注册的 state 对上。 |
| `modules/ReasonModule/module.js` | 定义页面模块 `Demo.ReasonApp.ReasonModule`。其他 JS 用 `angular.module('Demo.ReasonApp.ReasonModule')` 取回它。 |
| `ReasonScreen-list.html`、`ReasonScreen-list-ctrl.js` | 列表、命令栏、列、筛选、分页、选中键和跳转。列表路由将模板挂在 `Canvas@`。 |
| `ReasonScreen-select.html`、`ReasonScreen-select-ctrl.js` | `.select` 详情子状态。路由声明 `/select/:id`，控制器按 Id 查详情，模板只读展示。 |
| `ReasonScreen-add.html`、`ReasonScreen-add-ctrl.js` | `.add` 子状态。初始化空草稿，校验后调用新增命令。 |
| `ReasonScreen-edit.html`、`ReasonScreen-edit-ctrl.js` | `.edit` 子状态。路由声明 `/edit/:id`，加载并复制详情，按选中 Id 提交修改。 |
| `ReasonScreen-srv.js` | 注册屏幕服务，负责列表查询、按键查询、命令公开名、请求映射。四个屏幕共用。 |
| `resources/Demo.ReasonApp.ReasonModule.zh-CN.json`、同名 `.en-US.json` | 放列表标题、列名和按钮翻译键，由模板或 `$translate` 取用。 |

表中 `ReasonScreen-*` 均在 `modules/ReasonModule/`。子状态通过 `property-area-container@` 挂载侧栏模板。新增文件后，在 UI 工程的 `.csproj` 核对 Content 项。若选择 .mdui，在 `states[].contents` 绑定实体集或读取函数，用 `actions[].behavior.commandRef` 和 `fields[].parameterRef` 映射命令与输入，使用 `onExit` 配置成功后的刷新。

### 从入口反查文件是否接通

**标准 AngularJS 屏幕。** 以 `InventoryContrast` 为参照，先找 `modules/<模块名>.json` 的 `states[].id`。它应等于列表控制器向 `$stateProvider` 注册的 state 名。该 state 的 `views['Canvas@'].templateUrl` 应指向列表 HTML；子状态 `.edit` 的 URL 携带 `:id`，在 `property-area-container@` 装入编辑模板。传递的 `selectedItem` 只可优化显示，刷新浏览器或从收藏链接进入时，应能仅凭 URL 的 Id 读到详情。临时筛选条件、业务标识与含凭据的编辑草稿应分别管理，凭据只留在需要它的表单内。

再沿加载方向核对一次：这个工程的 UI 入口 `app.js` 将页面模块列入应用依赖，`config.js` 中可核对屏幕 id 和 `applicationServiceUrls`。检查当前配置及生成结果，修正在工程中维护的清单、路由或模块注册源。屏幕 JS 用 `angular.module(name)` 取回已定义的模块；重复用 `angular.module(name, [])` 定义同名模块会丢失先前注册。核对 HTML、JS 和语言资源的工程项及加载路径。发现菜单可见但画布为空时先查 state、视图名、模板加载和注入错误；页面已显示但列表取数失败时再查读服务、请求和响应。

**在已有宿主页加内容。** `MaterialExApp/modules` 同时包含两条开发路径。先确认用户要从哪个菜单或原有标签进入。

| 要交付的入口 | 要维护的源文件 | 改完从哪里验收 |
|---|---|---|
| 在宿主原有 Material Engineering 页加规格标签或动作 | 打开 `MaterialEngineering.ext`（文件名前有扩展命名空间）。`baseAppName`、`baseAppModuleName`、`baseAppVersion` 指定基线；在宿主原 state id 下扩展相应 content/action。升级宿主时重新核对版本和被引用的 state、content、字段与动作。 | 打开原宿主入口，确认原标签、原动作和新增内容可同时使用。 |
| 在扩展包内交付一个单独的模型驱动页面 | 维护具有独立模块名、state id 和导航配置的 `.mdui`。后面的物料规格 Demo 走这条路径，读写仍指向宿主 `Material`。 | 打开新入口并试一次直接导航；另查原宿主页是否仍能正常使用。 |

参考工程的 `.csproj` 收入了 `MaterialEngineering.ext` 和 `MaterialEngineeringEx.mdui`。同目录的 `MaterialEngineering.json` 带有 `extendedModuleName`、`extendedModuleVersion`，可用于对照合并结果。复制模型驱动模块时，若动作引用自定义蓝图，还要核对 `behavior.blueprint.controller`、模板 URL 和相应 JS/HTML 的工程项，否则列表可打开，点击该动作时才会失败。

### 模型驱动页从哪里注册

以下文件以 `<App>.UserInterface/` 为根。用 **N** 表示业务命名空间，例如 `Demo.Integration.AdapterApp`，用 **M** 表示模块全名，例如 `N.InteroperationConfigurationDrivenModule`（将 N 展开）。模块的点分全名、以 `home.` 开头的 Screen id、Screen 内的 content id 分别用于加载模块、导航和绑定选中项。

| 顺序 | 开发时填什么 | 在本地 UI 工程或运行输出中怎样检查 |
|---|---|---|
| 1. 建源文件 | 新建独立模块后维护 `N/modules/M.mdui` 的 `name`、`states[].id`、布局和内容。新文案放 `N/resources/M.zh-CN.json` 和 `M.en-US.json`，并在同目录 `resources.json` 登记文件前缀。 | UI 工程的 `.csproj` 中能找到该清单与新增语言文件的 `Content Include`。标准模型驱动屏幕使用平台蓝图，无需再建 `*-list-ctrl.js` 或手工注册同名路由。 |
| 2. 注册 Screen | 保存模块，在 OP 开发工具中构建 UI 工程，并在目标 UI 应用的导航配置选择该 Screen。新独立模块用新 id；给原宿主加标签沿用原 state。 | 两个样本的测试壳 `app.js` 都将 M 加入应用依赖和模块初始化列表，并调用 `mdService.initStates()`。在 UI 根目录 `allStates.json` 查**完整** Screen id，核对 `module === M`、布局和面板动作。运行库据此注册 Screen 与动作子状态；确认删除在当前页执行，无需单独的 Delete 子状态。 |
| 3. 接菜单与权限 | 独立单页选 Screen，多屏模块选分组下实际要打开的子 Screen。让目标角色具备这张屏幕及相应命令的权限。 | 样本测试壳的 `config.js` 中，单页在 `CONFIG.menu[].id`，物料多屏入口在 `menu[].contents[].id`。在 `screens.json → screens[].id` 核对屏幕标识。能显示菜单、能进入 state、能调用命令要分别验证。正式部署以目标 UI 应用的导航与授权配置为准。 |
| 4. 看首个请求 | 在刚建的入口打开页面，先看模块加载，再看 OData。 | 此版本按 `allStates.json` 中的模块全名请求 `N/modules/M.json`。这里的 JSON 是供运行时加载的模块清单。出现 404 或旧动作时，先核对源文件的工程项、构建输出和当前加载的 UI 版本；只改菜单或把源 `.ext` 改后缀都无法完成注册。清单已加载、实体查询仍失败时，再核对 `applicationServiceUrls[服务短名]` 和该地址的 `$metadata`。 |

注册链以这两个工程的 UI 测试壳为例。开发时维护向导源文件、资源和目标 UI 配置，生成结果用于核对。对接已有模块时保留其他 Screen 和动作；同一 Screen 内让不同 content 的动作 id 唯一，运行库按 Screen id 与动作 id 生成子状态和命令方法。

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

| 从示例屏幕追到调用处 | 开发同类页面时怎么写 |
|---|---|
| 独立页 `InventoryContrastScreen-srv.js` 用 `AdapterApp / InventoryContrast` 查列表，脚手架的 `create` 实际调用 `BuildInventoryComparison`。同一服务暴露了 `update/delete` 方法，但常量里只配置了新增的公开名。 | 依次对上按钮的业务含义、服务方法、已配置的公开名和命令参数，再启用该按钮。刷新列表走读取方法；生成对比数据是另一次显式操作。 |
| PICore 扩展的预混工序侧栏用 `commandService.invoke` 调 `PICore / OrderExApp_GetStepQuantity` 取得数量，用 `Material` 查物料标识，最后向 `TaskDeskApp` 提交。 | 即使命名以 Get 开头，也按发布类型选 `invoke` 或 `read`。按 MTU 提交用 `AddStepByUnit({WorkOrderNId, MTUNId})`；按容器提交用 `AddStepByContainer({WOrderNId, MTUANId, MTUAVolume})`。两个命令的工单参数拼写不同，分别映射。 |
| 物料扩展 `MaterialRuntimeEx` 的 `PrintUnit` 把 `contents.Master.selectedItems` 传入侧栏，侧栏从 `Label` 取选项，再调用 `TaskDeskApp / PrintUnitLabels`。 | 打开面板时复制本次选中的行，参数传 `{MTUNIds: rows.map(function (r) { return r.NId; }), Print, PrintCount, Template}`。列表分页或筛选不能扩大打印范围；回包丢失先核对打印作业，只有取得设备侧回执才显示已实际打印。 |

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

ReasonService.$inject = ['common.base', '$q'];
function ReasonService(base, $q) {
  var api = base.services.runtime.backendService;
  this.findPage = function (request) { return api.findAll(request); };
  this.getById = function (id) {
    if (typeof id !== 'string' || !/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i.test(id))
      return $q.reject(new Error('记录标识无效'));
    return api.findAll({
      appName: 'ReasonApp', entityName: 'Reason',
      options: '$select=Id,NId,Name&$filter=Id eq ' + id + '&$top=1'
    }).then(function (r) {
      if (!r || r.succeeded !== true || !Array.isArray(r.value)) throw new Error('详情读取失败');
      if (!r.value.length) throw new Error('记录不存在或不可见');
      if (!r.value[0] || String(r.value[0].Id).toLowerCase() !== id.toLowerCase())
        throw new Error('返回的详情与请求的记录标识不一致');
      return r.value[0];
    });
  };
  function write(name, params) {
    return api.invoke({appName: 'ReasonApp', commandName: name, params: params});
  }
  this.create = function (x) { return write('AddReason', {NId: x.NId, Name: x.Name}); };
  this.update = function (x) { return write('EditReason', {Id: x.Id, Name: x.Name}); };
  this.remove = function (id) { return write('RemoveReason', {Id: id}); };
}
```

### 用 Reading Function 给列表供数

假设在 `ReasonApp` 另行发布了 `ReadReasonsByGroup(GroupNId)`，返回含 `Id,NId,Name` 的集合，支持列表用到的筛选、排序、分页和总数。把下面的方法加在上面的 `ReasonService` 内。业务分组传给函数的 `params`，ICV 针对返回集合生成的 OData 查询串传给 `options`。

```js
this.findGroupPage = function (groupNId, request) {
  if (!groupNId) return $q.reject(new Error('请选择原因分组'));
  return api.read({
    appName: 'ReasonApp',
    functionName: 'ReadReasonsByGroup',
    params: {GroupNId: groupNId},
    options: request.options
  });
};
```

接到后文 AngularJS 列表时，把控制器 `findPage(request)` 内的 `dataService.findPage(request)` 换成 `dataService.findGroupPage('QUALITY', request)`，保留后面的结果校验和错误处理。这就能运行固定分组的示例。若分组来自选择器，改传选中分组的业务键，选定后调用 `vm.viewerOptions.refresh(true)` 从第一页查起；允许快速切换时，只采纳最新请求的选择状态。函数参数按生成契约保留类型。无业务入参时传 `params: {}`；此版本的运行库会序列化对象并编码到 GET 的 `(function=@x)` 参数中。`options` 从 `$select=...` 等查询项开始。

当前页读取成功且 `value: []` 表示没有匹配记录。对接服务端分页时，按筛选后的 `count` 计算总页数。函数若只支持一次返回有界小集合，可在成功后将 `result.value` 绑定到本地列表；大集合需要有总数的分页契约。已有调用可对照 `StepMaterials` 组件：它在 `PICore` 上以 `WorkOrderOperationId` 调用 `OrderExApp_ReadStepMaterials`，再按返回行的物料字段展示结果。部署时分别核对服务短名、函数公开名和入参。

模型驱动页可在内容的数据源里选 **Reading Function**。例如盘点列表的 `readingFunctionRef` 使用 `app: "AdapterApp"`、`functionName: "ReadCountSheets"`、`params.WorkOrderNId`，并保留编辑器生成的 `fullInfo`。为新页面选自己的公开函数，绑定当前工单号，按函数返回字段配置列；手写 JS 的 `appName` 在这段清单中对应 `app`。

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

例如在 `SetConfiguration.ext` 的 `ConfigurationKeys.actions` 添加导入动作。下段沿用现有蓝图的注册名、模板和入参，示范增加父选择条件及成功后的定向刷新。若工程已有同名动作，直接编辑该项。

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

原导入控制器成功后关闭侧栏并返回父状态。**采用上面的定向刷新时，同步改控制器成功分支。** 注入 `common.services.modelDriven.runtimeService`，初始化时保存 `var action = mdRuntimeSvc.initCustomAction();`。只有确认 `res.data.Succeeded === true` 后才关闭显式打开的侧栏。若取得运行时上下文，调用一次 `action.onExit()`，由框架按清单刷新并返回；若初始化返回 null，成功后用 `$state.go('^', {}, {reload: true})` 回退。取消只关闭并返回。只有命令返回可供该集合定位的键，才把键传给 `action.onExit(id)`。

同一内容上的 **导出** 动作取 `contents.ConfigurationKeys.selectedItem`，控制器调用 `DemoConfigExApp_DownloadSettings({Id: selectedItem.NId})`，从 `res.data.JsonResult` 取得文件内容。这里名为 Id 的参数实际收子项 NId，导入收的是父项 Guid。现有导出 Handler 仅按 NId 取首条，尚未确认跨域唯一性；若需区分不同域下的同名键，先补域与键的联合查询或唯一 Id 契约，再开放该场景。导出成功无需回读列表。

复用同一侧栏时，把参数和刷新目标配在各自的入口。例如 `WorkOrderConfigurationEx` 的 `DemoCreateOperation` 传 `contents.WorkOrderTile.selectedItem`，`DemoCreatePremixOperation` 传 `contents.Master.selectedItem`，两者都加载 `operation-create-premix.html`。现有控制器仅在找到 `WorkOrderOperation` 视图时刷新它。接新入口时，分别核对哪个 content 展示了受影响的数据，按入口设置成功回读，并用两个入口各走一次；缺失工单上下文时禁止提交。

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

## 模型驱动 Demo：在同一页查询、新增、修改和删除

参照 `Demo.Integration.AdapterApp.InteroperationConfigurationDrivenModule` 的单页结构：一个 `singleEntity` Screen、一块单选列表、列表内的 Add / Edit / Delete 三个动作。查询发生在打开列表、筛选、翻页和刷新时。下面用较少字段的原因代码表把四条路径写在一份清单里，实际配置页的字段和命令见后面的对照表。

教学服务 `ReasonApp` 公开实体集 `Reason(Id: Guid, NId: String, Name: String)`，NId 唯一。新增 `AddReason(NId,Name)` 返回新 Id，修改 `EditReason(Id,Name)`、删除 `RemoveReason(Id)` 允许成功响应不带 Id。编辑时只读展示业务代码，以技术主键 Id 定位记录。替换 Demo 时，从目标 App 或扩展宿主的公开契约选择实体和命令。

### 从空模块建到可导航的 Screen

1. 构建 POM，在 UI 工程启动 **Start UI Model-Driven Server**。在业务目录 `Demo.ReasonApp/modules/` 添加 **UI Model-Driven Module**，命名 `ReasonListMD`。右键生成的 `Demo.ReasonApp.ReasonListMD.mdui`，选择 **Open UI Model-Driven Module Editor**。
2. 在模块节点点 **+ → Screen**，输入屏幕标识 `ReasonList`，选择单内容布局（`singleEntity`）。添加主内容 `Reasons`，设为多个（`many`），设为活动内容。在内容的数据源选择实体 `ReasonApp / Reason`。保留编辑器生成的 `entityRef` 和各属性的 `propertyRef`。
3. 在内容的属性中保留 Id、NId、Name，再在表格列里依次选 NId、Name。启用 NId 排序、快速搜索，添加 Name 文本筛选。在常规设置中选表格、服务端取数、启用分页；高级设置中把每页条数设为 25，默认按唯一的 NId 升序。关闭多选。
4. 在 **Reasons → Actions** 添加 `Add`、`Edit` 两个 Command 动作，显示模式选右侧面板。新增为主按钮，编辑仅在选中行时显示。再添加 `Delete`，行为选 Confirm，填写确认文案、选中行 Id 的取值表达式和退出后的刷新目标。保存模块，在 UI 工程核对该文件的 Content 项，在目标 UI 应用配置此屏幕的导航入口和访问权限。

### 完整清单 `modules/Demo.ReasonApp.ReasonListMD.mdui`

以下是同一文件的完整 JSON。用编辑器建立实际页面时，保留它为该工程生成的 `manifestVersion`、`id`、`functionalBlock`、`fullInfo`、`fullName` 和类型信息。本例复用上一节的模块翻译资源。模型驱动标准列表和命令面板由这份清单生成，无需为它另建列表 HTML 和控制器。

```json
{
  "name": "Demo.ReasonApp.ReasonListMD",
  "type": "model-driven",
  "manifestVersion": "02.01.00",
  "title": "ReasonListMD",
  "header": "Demo_ReasonApp_ReasonModule.ListTitle",
  "icon": "fa-folder",
  "functionalBlock": "Demo.ReasonApp",
  "dependencies": [],
  "states": [{
    "appName": "ReasonApp",
    "appPrefix": "Demo.",
    "id": "home.Demo_ReasonApp_ReasonListMD_ReasonList",
    "urlPrefix": "ReasonList",
    "title": "ReasonList",
    "header": "Demo_ReasonApp_ReasonModule.ListTitle",
    "layoutTemplate": "singleEntity",
    "activeContent": "Reasons",
    "securable": true,
    "params": [],
    "autoGenerate": true,
    "contents": {
      "Reasons": {
        "id": "Reasons",
        "title": "Demo_ReasonApp_ReasonModule.ListTitle",
        "master": true,
        "multiplicity": "many",
        "enableMultiSelection": false,
        "entityRef": {
          "app": "ReasonApp", "entity": "Reason",
          "fullInfo": "Demo.ReasonApp.ReasonApp.POMModel.DataModel.Reason"
        },
        "query": "",
        "properties": [
          {
            "name": "Id", "type": "Guid", "label": "Demo_ReasonApp_ReasonModule.Id",
            "propertyRef": {"app": "Demo", "entity": "Reason", "property": "Id"},
            "sortable": false, "searchable": false
          },
          {
            "name": "NId", "type": "String", "label": "Demo_ReasonApp_ReasonModule.NId",
            "propertyRef": {"app": "Demo", "entity": "Reason", "property": "NId"},
            "sortable": true, "searchable": true
          },
          {
            "name": "Name", "type": "String", "label": "Demo_ReasonApp_ReasonModule.Name",
            "propertyRef": {"app": "Demo", "entity": "Reason", "property": "Name"},
            "sortable": false, "searchable": false
          }
        ],
        "blueprintSettings": {
          "viewMode": "g", "viewOptions": "g",
          "tileConfig": {"titleField": "NId", "propertyFields": [], "commands": [], "indicators": []},
          "gridConfig": {
            "commands": [],
            "columnDefs": [
              {"field": "NId", "type": "String", "displayName": "Demo_ReasonApp_ReasonModule.NId"},
              {"field": "Name", "type": "String", "displayName": "Demo_ReasonApp_ReasonModule.Name"}
            ]
          },
          "filterBarOptions": "sqf", "filterEnabled": true,
          "filterOptions": {"showDefaultClause": true, "showMatchCase": false, "groupEnabled": false},
          "filterFields": [{
            "field": "Name", "displayName": "Demo_ReasonApp_ReasonModule.Name",
            "type": "string", "widget": "sit-text", "default": true,
            "allowedCompareOperators": [], "dataSource": {}, "entityPickerConfig": {}, "validation": {}
          }],
          "defaultSortingField": "NId", "sortingDirection": "asc",
          "serverSidePagination": true, "enablePaging": true,
          "pagingOptions": {"pageSizes": [10, 25, 50], "pageSize": 25, "currentPage": 1}
        },
        "actions": [{
          "id": "Add", "main": true, "icon": "svg cmdAdd24", "params": {},
          "title": "Demo_ReasonApp_ReasonModule.Add", "tooltip": "Demo_ReasonApp_ReasonModule.AddTip",
          "behavior": {
            "type": "command",
            "commandRef": {
              "app": "ReasonApp", "command": "AddReason",
              "fullName": "Demo.ReasonApp.ReasonApp.POMModel.Commands.Published.AddReason"
            },
            "entityRef": {"app": "ReasonApp", "entity": "Reason", "fullInfo": "Demo.ReasonApp.ReasonApp.POMModel.DataModel.Reason"},
            "query": "",
            "displayMode": "sidePanel",
            "sidePanelProperties": {"mode": "modal", "size": "large", "position": "right", "autoClose": false},
            "panelTitle": "Demo_ReasonApp_ReasonModule.Add",
            "shortTitle": "Demo_ReasonApp_ReasonModule.Save", "cancelTitle": "Demo_ReasonApp_ReasonModule.Cancel",
            "disableWhen": {"expression": ""},
            "fields": [
              {"name": "NId", "type": "String", "label": "Demo_ReasonApp_ReasonModule.NId",
               "parameterRef": {"parameter": "NId"}, "inputMode": "inputText", "validation": {"required": true}},
              {"name": "Name", "type": "String", "label": "Demo_ReasonApp_ReasonModule.Name",
               "parameterRef": {"parameter": "Name"}, "inputMode": "inputText", "validation": {"required": true}}
            ],
            "onExit": {"refreshAndSelectContents": [{"content": "Reasons", "key": "Id"}]}
          }
        }, {
          "id": "Edit", "main": false, "icon": "svg cmdEdit24", "params": {},
          "title": "Demo_ReasonApp_ReasonModule.Edit", "tooltip": "Demo_ReasonApp_ReasonModule.EditTip",
          "show": {"expression": "contents.Reasons.selectedItem"},
          "behavior": {
            "type": "command",
            "commandRef": {
              "app": "ReasonApp", "command": "EditReason",
              "fullName": "Demo.ReasonApp.ReasonApp.POMModel.Commands.Published.EditReason"
            },
            "entityRef": {"app": "ReasonApp", "entity": "Reason", "fullInfo": "Demo.ReasonApp.ReasonApp.POMModel.DataModel.Reason"},
            "query": "",
            "displayMode": "sidePanel",
            "sidePanelProperties": {"mode": "modal", "size": "large", "position": "right", "autoClose": false},
            "panelTitle": "Demo_ReasonApp_ReasonModule.Edit", "panelTitleField": "NId",
            "shortTitle": "Demo_ReasonApp_ReasonModule.Save", "cancelTitle": "Demo_ReasonApp_ReasonModule.Cancel",
            "disableWhen": {"expression": ""},
            "fields": [
              {
                "name": "Id", "type": "Guid", "label": "Demo_ReasonApp_ReasonModule.Id",
                "parameterRef": {"parameter": "Id"}, "hidden": true, "inputMode": "inputText",
                "default": {"expression": "contents.Reasons.selectedItem.Id"}
              },
              {
                "name": "NId", "type": "String", "label": "Demo_ReasonApp_ReasonModule.NId",
                "parameterRef": {"parameter": ""}, "readOnly": true, "inputMode": "inputText",
                "default": {"expression": "contents.Reasons.selectedItem.NId"}
              },
              {
                "name": "Name", "type": "String", "label": "Demo_ReasonApp_ReasonModule.Name",
                "parameterRef": {"parameter": "Name"}, "hidden": false, "readOnly": false,
                "inputMode": "inputText", "validation": {"required": true},
                "default": {"expression": "contents.Reasons.selectedItem.Name"}
              }
            ],
            "onExit": {"refreshAndSelectContents": [{"content": "Reasons", "key": "Id"}]}
          }
        }, {
          "id": "Delete", "main": false, "icon": "svg cmdDelete24", "params": {},
          "title": "Demo_ReasonApp_ReasonModule.Delete",
          "show": {"expression": "contents.Reasons.selectedItem"},
          "behavior": {
            "type": "confirm",
            "commandRef": {
              "app": "ReasonApp", "command": "RemoveReason",
              "fullName": "Demo.ReasonApp.ReasonApp.POMModel.Commands.Published.RemoveReason"
            },
            "confirmTitle": "Demo_ReasonApp_ReasonModule.Delete",
            "confirm": "Demo_ReasonApp_ReasonModule.ConfirmDelete",
            "confirmYes": "Demo_ReasonApp_ReasonModule.Delete", "confirmNo": "Demo_ReasonApp_ReasonModule.Cancel",
            "fields": [
              {"name": "Id", "type": "Guid", "label": "Demo_ReasonApp_ReasonModule.Id",
               "parameterRef": {"parameter": "Id"}, "inputMode": "inputText",
               "value": {"expression": "contents.Reasons.selectedItem.Id"}}
            ],
            "onExit": {"refreshAndSelectContents": [{"content": "Reasons", "key": "Id"}]}
          }
        }]
      }
    }
  }]
}
```

### 从清单核对运行结果

| 操作 | 在页面与请求中核对什么 |
|---|---|
| 打开、筛选、翻到第二页 | 初次读取 `ReasonApp / Reason` 实体集。快速搜索作用于 `searchable` 的 NId；筛选栏根据 `filterFields` 生成 Name 条件。改变条件后检查当前页与总数一起更新。若筛选后仍超过 25 行，第二页应取下一批（`$skip=25`、`$top=25`），保留筛选和排序。总数来自筛选后的整个集合。 |
| 新增 | 未选行或已选行时均可打开独立的空表单。保存调用 `AddReason`，只传新填的 NId、Name。取消时应无写请求。成功回读并用返回的 Id 尝试回选；受当前筛选与排序影响，新记录可能在另一页。 |
| 选行、编辑、取消 | `activeContent`、`contents.Reasons`、选中表达式和刷新目标都使用同一内容 Id。初始无选择时编辑和删除按钮隐藏。选第二页任一行，面板用该行的 Name 预填；Id 留在属性与命令字段中，默认表格只展示代码和名称。取消后检查未发送写请求。 |
| 保存、刷新、回选 | 提交时，`fields[].default` 提供初值，`parameterRef.parameter` 决定提交的参数名。例如将 Name 改为“来料抽检”，命令体只含 `{"command":{"Id":"<选中行的 Guid>","Name":"来料抽检"}}`。成功退出时按 `content: "Reasons"` 重查列表，优先取响应 Id；此版本的模型驱动运行库在编辑响应未带 Id 时，还会尝试使用输入 Id。改名后若已不满足当前筛选、或该行在其他页，按回读结果显示；不要依赖第二页仍保持选中。 |
| 删除、确认与刷新 | 选中行后点删除，先显示确认框。取消时不发命令；确认时 `fields[].value.expression` 取选中行的 Id，发 `RemoveReason(Id)`。表单初值使用的 `default.expression` 不能替代确认动作的 `value.expression`。删除成功后核对记录消失、旧选中项清除，并测试删除末页最后一行后能否返回有效页；不以回选已删除的键作为成功条件。 |
| 拒绝与结果未知 | 用只读账号分别验证页面可见性和命令权限；`show` 只控制按钮显示。同时验证 HTTP 拒绝及 HTTP 成功但业务响应 `Succeeded: false`：该版本的模型驱动动作路径会处理已完成的 promise，面板退出或列表刷新本身不能证明保存成功。若目标命令通过这种响应拒绝写入，且页面必须保留草稿，采用前文自定义屏幕的显式结果判断。回包丢失先查记录，再决定是否重试。 |
| 切换中英文 | 模块与屏幕页头填 `header`，内容标题填 `title`，属性与面板字段填 `label`，列和筛选字段填 `displayName`。按钮用 `title/tooltip`，面板用 `panelTitle/shortTitle/cancelTitle`。这里直接填资源键；只翻译显示文案，`Reasons`、`Id`、`Name`、服务名和表达式保持契约拼写。 |

### 对照教学版 InteroperationConfiguration 单页

在 `InteroperationConfigurationDrivenModule.mdui` 中展开 `states[0].contents.InteroperationConfigurationPage`。列表查询和三个写动作都走 `AdapterApp` 的公开服务，增删改由 `ProductionData` 的单条命令处理器执行。

在已有样本中，菜单和 `allStates.json` 的 id 都是 `home.Demo_Integration_AdapterApp_InteroperationConfigurationDrivenModule_InteroperationConfiguration`。最后一段是 Screen，Screen 的 `activeContent` 才填 `InteroperationConfigurationPage`。新建同类页时，先用自己的 id 打开一个只有列表的 Screen，看到首个 GET 返回预期行，再在列表 content 下接三个动作。

| 路径 | 示例配置与契约 |
|---|---|
| 查 | `entityRef.app = AdapterApp`，`entityRef.entity = InteroperationConfiguration`。列表单选，默认表格视图，每页 25 行，服务端按字符串 Sequence 升序；Provider 用于快速搜索，NId、Provider、Name 可作条件筛选。若 Sequence 存在重复，核对跨页排序的稳定性。 |
| 增 | `actions` 数组里 id 为 `Add` 的主按钮打开右侧模态表单，调用 `AddConfiguration`。NId 必填，Provider 是带固定选项的字符串，Sequence 为字符串，Timeout 为 Int64 数值。新增处理器在保存后返回实体 Id。 |
| 改 | `Edit` 依赖 `contents.InteroperationConfigurationPage.selectedItem`。表单的 `query` 为空，用选中行逐项预填。NId 只读且参数名为空，隐藏的 Id 绑定命令 Id。调用 `EditConfigurationEntry` 时，其余写入字段是 Provider、Sequence、Name、Direction、Url、Description、MockUrl、MockStatus、LogLevel、UserName、Password、Timeout、HttpMethod。旧处理器逐项赋值；单改成功响应不显式返回 Id。 |
| 删 | `Delete` 的 `behavior.type` 是 `confirm`。确认参数取 `contents.InteroperationConfigurationPage.selectedItem.Id`，调用 `RemoveConfigurationEntry(Id)`。处理器按 Id 查找，存在才删除；成功响应不显式返回 Id。三个写动作的 `onExit` 均指向 `InteroperationConfigurationPage`，键为 Id。 |

迁移这张表时，先核对**默认可见列、实际查询投影、更新参数**三份字段清单。UserName、Password 出现在内容属性和编辑字段里，默认列中没有这两项。不要通过在列表里回传密码来补全编辑草稿。只有服务端能区分“保留原值、更换、清空”，页面才应开放相应操作；掩码、缺失值和空串都不能替用户表达保留。普通字段也要逐个保留契约允许的空值。参考页的删除标题、确认正文直接写中文；开发双语页时使用上例的资源键。

**从一次查询走到一次保存。** 用无凭据的专用测试配置 `DEMO_IF_01` 演练。以下请求均相对于 `/sit-svc/Application/AdapterApp/odata/`；直接看网络请求时，POST 正文有一层 `command`，调用前端 `invoke` 时只把内层对象交给 `params`。

1. 在精简列表只保留 NId、Provider、Sequence、Name 四个显示字段，content 的 `query` 填 `$select=Id,NId,Provider,Sequence,Name`。检查 GET `InteroperationConfiguration` 的响应含选行所需的 Id，且无用户名、密码。分页器负责 `$top`、`$skip`、`$count`；缩小投影后同步更换原 Edit 的预填方式。列表投影仅限制本次响应，敏感字段的读取权限仍由服务端控制。
2. 点新增，填 NId、Provider、Sequence。可核对的请求形状为 `POST AddConfiguration`，正文例如 `{"command":{"NId":"DEMO_IF_01","Provider":"MES","Sequence":"001"}}`。精简版新增入口还可传 Name 和 Timeout。下列选项只在完整模型已声明对应字段时使用。参考页 Add 的固定选项为 Provider＝MES/WMS/LIMS、Direction＝Outbound/Inbound、MockStatus＝None/Normal/Exception、LogLevel＝Summary/Verbose/None、HttpMethod＝GET/POST。这些是 UI 选项；Edit 中 Provider 和 HttpMethod 使用文本输入，已有值须可无损回填。业务成功后记下响应 Id，按 Id 核对回读行；筛选隐藏了新行时也可这样确认。
3. 编辑时用该 Id 回读全部**允许编辑和必须保留的普通字段**。标准面板可在 `Edit.params` 配 `{"Id":"contents.InteroperationConfigurationPage.selectedItem.Id"}`，在 `behavior.entityRef` 指向配置实体，并给 `behavior.query` 填 `$filter=Id eq {{params.Id}}&$select=Id,NId,Provider,Sequence,Name,Direction,Url,Description,MockUrl,MockStatus,LogLevel,Timeout,HttpMethod`。移除普通字段指向旧 `selectedItem` 的 `default`，保留 `name` 与读字段同名及正确的 `parameterRef`：模板会优先求已有 default，缺省时才取回读行的同名值。用 `disableWhen.expression` 检查 `!action.queryResult.Id`，查无记录时停在面板。这个查询解决普通字段的回填；若现有凭据状态未知、又要求保持旧值，停用该更新动作，直至服务端提供保持语义。在可明确提交完整值的场景，用 `EditConfigurationEntry` 传 Id 和上表的全部写入字段；NId 只展示。
4. 改名成功后以原 Id 核对 Name、Sequence 和未修改字段。删除确认只发 `RemoveConfigurationEntry` 和 `{"command":{"Id":"<选中行 Guid>"}}`，成功后刷新同一列表，按 Id 查询应返回零行。写入已成功而刷新失败时，保留这次 Id，仅重试 GET。

### 同一单页改接 Reading Function

如果查询改为前文的 `ReadReasonsByGroup(GroupNId)`，保留三项动作和分页配置。在编辑器把 **Reasons 内容**的数据源从实体切到读取函数，由编辑器重建各列的属性引用。下面是替换后内容节点中的数据源字段：

```json
{
  "readingFunctionRef": {
    "app": "ReasonApp", "functionName": "ReadReasonsByGroup",
    "fullInfo": "Demo.ReasonApp.ReasonApp.POMModel.ReadingFunctions.ReadReasonsByGroup",
    "params": {"GroupNId": "'QUALITY'"}
  },
  "mappingKey": "Id"
}
```

移除该内容原来的 `entityRef`；例如 NId 的 `propertyRef` 变为 `{"app":"Demo","readingFunction":"ReadReasonsByGroup","property":"NId"}`，Id、Name 同样引用函数输出。函数应返回稳定的实体 Id、NId、Name，并支持筛选、排序、分页和总数。新增能否出现在 QUALITY 分组取决于写契约；若分组由创建参数决定，在正式发布的新增命令和表单中显式映射该参数。读函数的 GroupNId 不会自动进入新增请求。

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
    return dataService.findPage(request).then(function (result) {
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

分页器按页生成查询条件。例如每页 25 条时，第二页带 `$top=25&$skip=25`。分页器还传入排序、当前筛选和 `$count=true`，然后调用 `dataService.findAll({appName, entityName, options, ...})`。`findPage` 原样传递请求，返回的 `value` 是当前页，`count` 是筛选后的总数。只返回数组、把 count 改为本页长度、再次切片或在 optionsString 中重复添加分页参数，都会使翻页结果失真。普通刷新调用 `viewerOptions.refresh()`；要显式重置列表并回第一页时，才传 `true`。

**放在 `ReasonScreen-select-ctrl.js`。** 详情路由读取 `$stateParams.id`。将下段放在详情控制器内，注入 `$stateParams` 和上述屏幕服务 `dataService`。在 `ReasonScreen-select.html` 中用 `{{vm.row.NId}}`、`{{vm.row.Name}}` 显示记录，用 `role="alert"` 显示错误。直接访问带 Id 的链接也会查询详情。

```js
var vm = this;
vm.row = null;
dataService.getById($stateParams.id).then(function (row) {
  vm.row = row;
}, function (error) {
  vm.error = (error && error.message) || '无法读取所选记录';
});
```

## 普通 AngularJS 页实作：库存对比 InventoryContrast

这张页面有两个入口动作。打开列表、翻页和刷新只读 `AdapterApp / InventoryContrast`；点击“同步库存”进入 `.add` 侧栏，确认后才调用 `BuildInventoryComparison`。命令用传入的 ERP 明细和后台读取的 MES 库存生成对比结果，底层 `StoreComparisonRows` 在结果非空时删除已有对比记录再插入新记录。当前页、选中的一行和筛选范围都不限定这次写入。确认按钮应写明“重新生成库存对比”。

### 从向导文件接到可打开的列表和侧栏

以下以 `N = Demo.Integration.AdapterApp` 代指 UI 业务目录和命名空间；文件名里的 N 要展开。复现已有页时直接打开这些文件，新建同类页时在向导中换成自己的模块和 Screen 名。

| 在哪里做 | 具体填什么 | 第一次打开时核对什么 |
|---|---|---|
| UI 工程 → `N/modules` → 添加 **UI Module**，命名 `InventoryContrast` | 生成 `modules/N.InventoryContrast.json` 和 `modules/InventoryContrast/module.js`。清单 `type` 为 `standard`，JS 定义模块 `N.InventoryContrast`。 | 模块级 `StateConfig` 中示范 state 的代码是注释。实际页由 Screen 的路由注册。 |
| 右键 `modules/InventoryContrast/` → 添加 **UI Module Screen**，命名 `InventoryContrastScreen` | 该目录生成 `InventoryContrastScreen-{list,add,select,edit}.html`、对应的四个 `-ctrl.js` 和 `InventoryContrastScreen-srv.js`。清单 `states[].id` 填列表 state 的完整 name。 | 本用例开发 list、add 两对文件和 srv。原列表模板只挂“同步库存”，没有配置逐行更新或删除的公开名。 |
| 注册列表和侧栏 | `InventoryContrastScreen-list-ctrl.js` 用 `angular.module('N.InventoryContrast').config(ListScreenRouteConfig)`，在该 config 内调 `$stateProvider.state(state)`。`-add-ctrl.js` 同样注册其子 state。两份配置都注入 `$stateProvider`。 | 两个控制器都是文件内的函数，路由的 `controller` 直接传函数，两个视图均设 `controllerAs: 'vm'`。服务用 `.service('N.InventoryContrast.InventoryContrastScreen.service', ScreenService)` 单独注册；注入数组中的全名必须一致。 |
| 加入 UI 加载与导航 | 核对 UI 工程 `.csproj` 的 Content 项、`app.js` 的模块依赖和 `config.js` 菜单。`default.html` 与 `default-debug.html` 要加载模块定义、屏幕脚本；此项目的 Excel 库在 `N/scripts/xlsx/xlsx.core.min.js`，两种入口都加载它。 | 菜单 id 对应下表的列表 name；先确认进入列表发出 GET，再点同步确认载入 add 模板。若只有读取文件时报 `XLSX is not defined`，检查实际入口的脚本请求及工程项。新文案加入 `N/resources/N.InventoryContrast.{zh-CN,en-US}.json` 的模块键。 |

用 `root = 'home.Demo_Integration_AdapterApp_InventoryContrast_InventoryContrastScreen'`、`folder = 'Demo.Integration.AdapterApp/modules/InventoryContrast'` 对照两个 state。列表 URL 中保留向导生成的点和下划线。

| 配置 | 列表 state | 生成侧栏 state |
|---|---|---|
| `name` / `url` | `root` / `/Demo.Integration_AdapterApp_InventoryContrast_InventoryContrastScreen` | `root + '.add'` / `/add` |
| `views` 的键 | `Canvas@` | `property-area-container@` |
| `templateUrl` / `controller` | `folder + '/InventoryContrastScreen-list.html'` / `ListScreenController` | `folder + '/InventoryContrastScreen-add.html'` / `AddScreenController` |

### 列表模板和服务端筛选分页

在 `-list.html` 放命令栏和 ICV。下段沿用原注册名；`SyncInventory` 是新增的中英文资源键。“同步库存”不依赖选行，控制器的 `addButtonHandler` 只做 `return $state.go(root + '.add');`。要增加只读刷新按钮时，让它调 `vm.viewerOptions.refresh()`。

```html
<div id="itemlist" class="content-area content-area-relative" style="height: 100%">
  <sit-command-bar sit-type="action" sit-layout="vertical">
    <sit-command sit-name="com.siemens.customcommand.add" sit-type="main" svg-icon="cmdRefresh24"
                 sit-label="{{'Demo_Integration_AdapterApp_InventoryContrast.SyncInventory' | translate}}"
                 ng-click="vm.addButtonHandler"></sit-command>
  </sit-command-bar>
  <sit-item-collection-viewer sit-data="vm.viewerData" sit-options="vm.viewerOptions"></sit-item-collection-viewer>
</div>
```

在 `-list-ctrl.js` 的 `ListScreenController` 中配置下段。`findPage` 接收分页器传来的请求对象，样本屏幕服务的 `getAll` 接收其中的 **options 字符串**。直接返回 promise；样本的 `$q.defer()` 在查询失败时只调用错误提示，没有 reject，分页器可能一直等上一次请求结束。

```js
var vm = this;
var labels = 'Demo_Integration_AdapterApp_InventoryContrast.';
var root = 'home.Demo_Integration_AdapterApp_InventoryContrast_InventoryContrastScreen';
vm.addButtonHandler = function () { return $state.go(root + '.add'); };
function column(field) { return {field: field, displayName: $translate.instant(labels + field)}; }
var columns = ['MaterialNId', 'MaterialName', 'MaterialLotNumber', 'MESQuantity',
  'ERPQuantity', 'UnpostedQuantity', 'UoMNId', 'WarehouseNId', 'WarehouseName', 'CreatedOn'].map(column);
var kinds = [{id: 'a', name: 'MES 有、ERP 无'}, {id: 'b', name: 'MES 无、ERP 有'},
  {id: 'c', name: '库存不一致'}, {id: 'd', name: '库存一致'}];
var textFilters = ['MaterialNId', 'MaterialLotNumber', 'WarehouseNId'].map(function (field) {
  return angular.extend(column(field), {type: 'string', widget: 'sit-text'});
});
vm.viewerData = [];
vm.viewerOptions = {
  containerID: 'itemlist', viewOptions: 'g', selectionMode: 'single', uniqueID: 'Id',
  userPrefId: 'InventoryContrastList', gridConfig: {columnDefs: columns}, tileConfig: {titleField: 'Id'},
  filterBarOptions: 'sqgf', quickSearchOptions: {enabled: true, field: 'MaterialNId'},
  filterFields: [{field: 'MESQuantity', displayName: '对比类型', widget: 'sit-select',
    type: 'string', selectValues: kinds, allowedCompareOperators: ['=']}].concat(textFilters),
  sortInfo: {field: 'MaterialNId', direction: 'desc', fields: columns},
  enablePaging: true, pagingOptions: {pageSize: 25},
  serverDataOptions: {appName: 'AdapterApp', dataEntity: 'InventoryContrast',
    optionsString: '', dataService: {findAll: findPage}}
};

function findPage(request) {
  return dataService.getAll(contrastOptions(request.options)).then(function (result) {
    if (!result || result.succeeded !== true || !Array.isArray(result.value) || result.count == null)
      throw new Error('库存对比查询缺少数据或总数');
    return result;
  });
}
```

对比类型借用 `MESQuantity` 生成选择条件，真实实体的这个字段是 Decimal。把下面函数放在同一列表文件。它只在分页器生成的 `$filter` 内展开固定选项，保留文本字面量、外层分组和其余查询参数；给排序追加 Id 作为同一批结果内的稳定次序。新模块使用自己的 `userPrefId`，避免加载其他列表保存的列和旧筛选。

```js
function contrastOptions(options) {
  var mes = 'MESQuantity', erp = 'ERPQuantity';
  function present(f) { return '(' + f + ' ne 0 and ' + f + ' ne null)'; }
  function absent(f) { return '(' + f + ' eq 0 or ' + f + ' eq null)'; }
  var tests = {
    a: present(mes) + ' and ' + absent(erp),
    b: absent(mes) + ' and ' + present(erp),
    c: mes + ' ne ' + erp,
    d: mes + ' eq ' + erp
  };
  return (options || '').split('&').map(function (part) {
    if (/^\$orderby=/.test(part) && !/\bId\b/.test(part)) return part + ',Id asc';
    if (part.indexOf('$filter=') !== 0) return part;
    var filter = part.slice(8);
    return '$filter=' + filter.replace(/'(?:''|[^'])*'|\bMESQuantity eq '([abcd])'/g,
      function (match, code) { return code ? '(' + tests[code] + ')' : match; });
  }).join('&');
}
```

原页 c、d 在列间比较后还拼了 `(数量 ne 0 or 数量 ne null)`，这不能排除零值。上例按生成处理器写出的非空数量直接比较，c 包含单边有量的行。若业务要求四类互斥，先确认两边均有量才参与 c、d，再给这两项分别加上 `present(mes)` 和 `present(erp)`。验证时同时选“MES 有、ERP 无”和仓库条件，再查第二页：一次 GET 应同时保留数量条件、仓库条件、`$top=25`、`$skip=25` 和 `$count=true`，画面总数取响应的 `count`。

### 文件侧栏、生成命令与成功回读

`-add.html` 用 `sit-side-panel` 把 `sit-actions`、`sit-close` 分别绑到 `vm.sidePanelConfig.actionButtons`、`vm.sidePanelConfig.closeButton`。面板内放 `sit-property-grid`，文件字段如下。`-add-ctrl.js` 在初始化时配置按钮、监听 `sit-property-grid.validity-changed` 读取第二个参数的 `validity`，并调用一次 `common.services.sidePanel.service.open({mode: 'e', size: 'large'})`。确认按钮在文件解析及命令执行期间禁用。

```html
<sit-property sit-id="fileUploader_id" sit-widget="sit-file-uploader"
              sit-value="vm.fileVal" sit-widget-attributes="vm.widgetAttributes"
              sit-validation="{required: true}">ERP 库存文件</sit-property>
```

样本允许 .xls/.xlsx，设置 `1KB` 到 `10MB`，从 `vm.fileVal.contents` 读取 Base64。**选择是否允许空 ERP 输入会改变整次生成的含义。** 原控件允许空文件选择，未选择文件时显式提交 `{Items: []}`；后台仍计算 MES 数据，若合成结果为空，底层命令在删除前返回错误。上面的导入入口选择必填文件。若要保留只用 MES 生成的能力，设置单独的明确选项，确认后才传空数组。文件损坏、缺列或只有表头应留在侧栏，不能转为空输入生成。

| 从首个工作表读取 | 写入 `BuildInventoryComparisonParam` |
|---|---|
| 物料编码 / 批次编码 / 存储库编码 | `MaterialNId` / `MaterialLotNumber` / `WarehouseNId`，均为字符串；保留编码前导零。 |
| 可处理量 | `Quantity` 为 Decimal。零是有效数量。空值或带非数值后缀的字符串应报告工作表行号。 |

在确认回调中用 `XLSX.read(vm.fileVal.contents, {type: 'base64'})` 读工作簿，将 `workbook.Sheets[workbook.SheetNames[0]]` 交给 `XLSX.utils.sheet_to_json(sheet, {header: 1, defval: ''})`。第 1 行按上表的列名定位，可调整列顺序；检查必需列缺失或重名，跳过全空数据行，逐行检查三个编码和数量后再发命令。编码列按文本制作；若文件依赖单元格显示格式保留前导零，读取该格显示文本核对。数量校验整个单元格，避免 `parseFloat('12件')` 被当作 12。

参考页将同一 `(MaterialNId, MaterialLotNumber, WarehouseNId)` 下的可处理量相加。组键可用 `JSON.stringify([material, lot, warehouse])`，避免编码本身含连字符时发生碰撞。超过 JavaScript 可无损表示范围的数量需要使用与目标 Decimal 契约匹配的解析和求和方式。用两行物料 `0007`、批次 `L1`、仓库 `W1` 的 1.25 和 2 演练，`-srv.js` 的 `dataService.create({Items: items})` 已封装 `backendService.invoke`，只调用一次。网络请求相对于 `/sit-svc/Application/AdapterApp/odata/`：

```json
{"command":{"Items":[{"MaterialNId":"0007","MaterialLotNumber":"L1","WarehouseNId":"W1","Quantity":3.25}]}}
```

把下面的 `submitItems` 放在 `InventoryContrastScreen-add-ctrl.js` 的 `AddScreenController` 内，用它替换 `save()` 中直接调用 `dataService.create(result)` 的地方。此版本对应“必须选择文件”的入口；在原按钮配置中把确认回调接到解析文件的 `save`，解析成功才执行 `return submitItems(items)`。模板中用 `<p role="alert">{{vm.error}}</p>` 显示结果。`vm` 指该控制器实例，若保留向导变量 `self`，统一使用同一个别名。

```js
var vm = this, active = true;
var panel = common.services.sidePanel.service;
vm.widgetAttributes = {
  accept: 'application/vnd.ms-excel,application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  'sit-min-size': '1KB', 'sit-max-size': '10MB'
};
$scope.$on('$destroy', function () { active = false; });

function submitItems(items) {
  if (vm.busy || vm.generated || vm.uncertain) return;
  if (!Array.isArray(items) || !items.length) { vm.error = '文件中没有可提交的数据行'; return; }
  vm.busy = true;
  vm.error = '';
  return dataService.create({Items: items}).then(function (result) {
    if (!active) return;
    var data = result && result.data;
    if (data && data.Succeeded === false) {
      vm.error = (data.Error && data.Error.ErrorMessage) || '生成被拒绝';
      return;
    }
    if (!data || data.Succeeded !== true) {
      vm.uncertain = true;
      vm.error = '生成结果待核对，请返回列表查询';
      return;
    }
    vm.generated = true;
    return $state.go('^', {}, {reload: true}).then(function () {
      panel.close();
    }, function () {
      if (active) vm.error = '已生成，请返回并重新读取列表';
    });
  }, function (error) {
    if (!active) return;
    if (error && error.status === 403) { vm.error = '没有同步库存的权限'; return; }
    vm.uncertain = true;
    vm.error = '未确认生成结果，请先查询库存对比';
  }).finally(function () { vm.busy = false; });
}
```

表单有效性事件和提交状态共同决定确认按钮的 `enabled`，可在 `$scope.$watchGroup(['vm.validInputs','vm.busy','vm.generated','vm.uncertain'], ...)` 中设置为 `vm.validInputs && !vm.busy && !vm.generated && !vm.uncertain`。取消与面板关闭共用一个处理函数，提交中直接返回。若 `vm.generated` 或 `vm.uncertain` 已置位，返回列表时使用 `{reload: true}` 重新查询。教学代码在父状态切换成功后关窗，使导航失败时用户仍能看到提示并再次返回。

| 提交结果 | 侧栏和父列表怎样处理 |
|---|---|
| `POST BuildInventoryComparison` 返回 `result.data.Succeeded === true` | 命令无返回行 Id。标记已生成，关闭侧栏，按原页 `$state.go('^', {}, {reload: true})` 重建父列表，由 ICV 发 GET。清除旧选中 Id；需要定位时按物料、批次和仓库回读。后台按物料主数据匹配 ERP 输入、去掉 MES 和 ERP 数量均为零的行，上传行数与列表总数可能不同。 |
| 校验失败、权限拒绝或业务失败 | 校验失败不 POST；确认收到业务拒绝时显示 `Error.ErrorMessage` 或本地化提示，保留文件，解除提交锁。原页的 `onSaveSuccess` 对 resolved promise 直接关窗，二开时在关窗**之前**检查业务结果。保存前点取消或关闭只执行 `panel.close()` 和 `$state.go('^')`。 |
| 请求失联，或成功后返回列表失败 | 失联时保留结果未知状态，先查询结果；后台未返回批次号，单凭同样的行无法判断是哪一次生成。已收到成功时只重试返回父页或列表 GET。两个用户同时生成涉及服务端并发控制，按钮锁只覆盖当前侧栏。 |

从普通菜单进入，用专用测试数据核对：首次显示只发 GET；打开或取消侧栏没有 POST；缺表头不提交；重复点击只发一次 POST；成功返回只刷新一次列表；让 GET 失败后仍能重新查询。把只读刷新与同步按钮分别测试，避免刷新时再次重建对比数据。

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
  dataService.getById($stateParams.id).then(function (row) {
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
  var request = editing ? dataService.update(vm.draft) : dataService.create(vm.draft);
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

## 模型驱动主从页：物料 → 规格明细

在 `MaterialExApp` 的 `modules/…MaterialEngineeringEx.mdui` 中找到以 `_Mat_Material` 结尾的 Screen。它的 `layoutTemplate` 是 `masterDetails`。主内容 `Master` 查物料，明细标签 `SpecificationLines` 查所选物料的规格。宿主服务短名是 `Material`。扩展的 POM 通过实体链接公开 `MaterialExApp_MaterialSpecificationExpand`，并将 `BasicData` 的三个单条命令发布到宿主服务。下面抽取这两个内容做成一个独立 Screen，沿用公开名称和已有资源键。

**先打开正确的物料页。** 从 `MaterialEngineeringEx.mdui` 的 `MaterialTile` 进入时，选中物料后点 `Master.actions.open`，行为是 `drill-down`。其 `destination` 填 `Demo_MaterialEx_MaterialExApp_MaterialEngineeringEx_Mat_Material`，菜单与状态注册使用带 `home.` 的完整 id。该动作的 `navigationParams.matId` 取 `contents['Master'].selectedItem.Id`；卡片或表格行上的打开图标使用 `drillDownParams.Id = "tileContent.Id"`。两条入口的表达式作用域不同。到达主从页后从**当前页**的 `contents.Master.selectedItem.Id` 取父键。独立 Demo 也可直接打开，再在左侧选物料。

**改宿主原页时怎样落文件。** 打开 `MaterialEngineering.ext`，核对 `baseAppModuleName = Siemens.SimaticIT.Material.MaterialEngineering`（样本基线 `05.07.00`），定位 `states[id = home.Siemens_SimaticIT_Material_Material_Engineering_Material].contents`。复用宿主的 Master，把下方清单的 `SpecificationLines` 整个内容节点放在这里，并为新 content 加 `"change": "added"`；三个动作随新 content 一起定义。工程已有这个标签时修改原节点。保留宿主其他内容和扩展顶层的基线信息，从**原物料页**验收。若建独立入口，则用下面整个 `.mdui` 和它自己的 Screen id 注册。

### 先在编辑器连好主键、外键和明细键

1. 在扩展 UI 的业务目录 `modules/` 添加 **UI Model-Driven Module**，命名为 `MaterialSpecsDemo`。打开编辑器，添加 Screen `MaterialSpecs`，布局选 **Master Details**。已有 Screen 可直接在它的 **Contents** 下添加明细标签。
2. 新建主内容 `Master`，勾选 Master，设为 Many、单选，选宿主 `Material` 的实体 `Material`。列表至少取回物料的 `Id`、`NId` 和本例判断锁定所需的 `IsLocked`。NId 用来显示，关联用 Guid 类型的 Id。
3. 新建明细内容 `SpecificationLines`，设为 Many、单选，选同一宿主的规格实体集。在该内容的 **OData Query** 填 `$filter=MaterialId eq {{contents['Master'].selectedItem.Id}}`，再配置排序。左侧 MaterialId 是**规格行的外键**，右侧表达式取**所选物料的 Id**。Guid 直接插值。规格行自己的 Id 留给编辑和删除。
4. 在**明细内容**的常规设置里选表格、服务端取数、启用分页，在高级设置里指定每页 25 行。主表切换选中项时，标准主从模板重新求值明细 query，把它交给明细分页器并刷新；取消主表选择时模板清空明细。每次翻页仍在当前父键的条件内查询。
5. 在**明细内容的 Actions** 下配置新增、修改和确认删除。新增只需选中物料；修改、删除还要选中属于该物料的一条规格。保存后把 `onExit` 的 content 指向明细内容 id。下面清单可对照编辑器生成的文件逐项检查。

### 完整清单 `modules/Demo.MaterialEx.MaterialExApp.MaterialSpecsDemo.mdui`

本例保留规格命令的全部输入字段，包括编辑时需要回填的隐藏字段。独立 Demo 的主内容只用物料基本属性，主表 `query` 留空，由列表按 NId 排序；原物料模块还展开了 `SegregationTags`。规格同名时再按 Id 排序，编辑回读同时限定规格 Id 和物料 Id，写按钮等到父行明确返回 `IsLocked === false` 才开放。新增按创建响应中的字段回选。规格值按实体与命令的 Decimal 类型配置，迁移时以目标服务的读写类型为准。保留向导为当前工程生成的模块名和 state id。

```json
{
  "name": "Demo.MaterialEx.MaterialExApp.MaterialSpecsDemo", "type": "model-driven",
  "manifestVersion": "02.01.00", "title": "MaterialSpecsDemo",
  "header": "Demo_MaterialEx_MaterialExApp_MaterialEngineeringEx.Material",
  "icon": "svg typePartRevision48", "functionalBlock": "Demo.MaterialEx.MaterialExApp",
  "dependencies": [],
  "states": [
    {
      "id": "home.Demo_MaterialEx_MaterialExApp_MaterialSpecsDemo_MaterialSpecs",
      "appName": "Material", "appPrefix": "Siemens.SimaticIT.", "urlPrefix": "MaterialSpecsDemo", "title": "MaterialSpecs",
      "header": "Demo_MaterialEx_MaterialExApp_MaterialEngineeringEx.Material",
      "layoutTemplate": "masterDetails", "activeContent": "", "params": [], "autoGenerate": true, "securable": true,
      "contents": {
        "Master": {
          "id": "Master", "title": "Siemens_SimaticIT_Material.Master", "master": true, "multiplicity": "many",
          "enableMultiSelection": false, "entityRef": {"entity": "Material", "app": "Material", "fullInfo": ""},
          "query": "",
          "properties": [
            {
              "propertyRef": {"entity": "Material", "app": "Siemens.SimaticIT.Material", "property": "NId"}, "name": "NId",
              "type": "String", "label": "Siemens_SimaticIT_Material.NId", "sortable": true
            },
            {
              "propertyRef": {"entity": "Material", "app": "Siemens.SimaticIT.Material", "property": "Name"},
              "name": "Name", "type": "String", "label": "Siemens_SimaticIT_Material.Name"
            },
            {
              "propertyRef": {"entity": "Material", "app": "Siemens.SimaticIT.Material", "property": "Id"}, "name": "Id",
              "type": "Guid", "label": "Siemens_SimaticIT_Material.Id"
            },
            {
              "propertyRef": {"entity": "Material", "app": "Siemens.SimaticIT.Material", "property": "IsLocked"},
              "name": "IsLocked", "type": "Boolean", "label": "Siemens_SimaticIT_Material.IsLocked"
            }
          ],
          "blueprintSettings": {
            "viewMode": "c", "viewOptions": "c",
            "tileConfig": {"titleField": "NId", "propertyFields": [], "indicators": [], "commands": []},
            "gridConfig": {
              "commands": [],
              "columnDefs": [
                {"field": "NId", "displayName": "Siemens_SimaticIT_Material.NId", "type": "String"},
                {"field": "Name", "displayName": "Siemens_SimaticIT_Material.Name", "type": "String"}
              ]
            },
            "serverSidePagination": true, "enablePaging": false, "filterBarOptions": "s", "defaultSortingField": "NId",
            "sortingDirection": "asc"
          },
          "actions": []
        },
        "SpecificationLines": {
          "id": "SpecificationLines",
          "title": "Demo_MaterialEx_MaterialExApp_MaterialEngineeringEx.SpecificationLines",
          "master": false, "multiplicity": "many", "enableMultiSelection": false,
          "entityRef": {
            "entity": "MaterialExApp_MaterialSpecificationExpand", "app": "Material",
            "fullInfo": "Demo.MaterialEx.Material.MaterialExApp.POMModel.DataModel.MaterialExApp_MaterialSpecificationExpand"
          },
          "query": "$filter=MaterialId eq {{contents['Master'].selectedItem.Id}}&$orderby=SpecName01 asc,Id asc",
          "properties": [
            {
              "propertyRef": {
                "entity": "MaterialExApp_MaterialSpecificationExpand", "app": "Demo.MaterialEx",
                "property": "SDId"
              },
              "name": "SDId", "type": "String", "label": "SDId"
            },
            {
              "propertyRef": {
                "entity": "MaterialExApp_MaterialSpecificationExpand", "app": "Demo.MaterialEx",
                "property": "SpecCount"
              },
              "name": "SpecCount", "type": "Decimal", "label": "SpecCount"
            },
            {
              "propertyRef": {
                "entity": "MaterialExApp_MaterialSpecificationExpand", "app": "Demo.MaterialEx",
                "property": "SpecName01"
              },
              "name": "SpecName01", "type": "String", "label": "SpecName01"
            },
            {
              "propertyRef": {
                "entity": "MaterialExApp_MaterialSpecificationExpand", "app": "Demo.MaterialEx",
                "property": "SpecValue01"
              },
              "name": "SpecValue01", "type": "Decimal", "label": "SpecValue01"
            },
            {
              "propertyRef": {
                "entity": "MaterialExApp_MaterialSpecificationExpand", "app": "Demo.MaterialEx",
                "property": "SpecName02"
              },
              "name": "SpecName02", "type": "String", "label": "SpecName02"
            },
            {
              "propertyRef": {
                "entity": "MaterialExApp_MaterialSpecificationExpand", "app": "Demo.MaterialEx",
                "property": "SpecValue02"
              },
              "name": "SpecValue02", "type": "Decimal", "label": "SpecValue02"
            },
            {
              "propertyRef": {
                "entity": "MaterialExApp_MaterialSpecificationExpand", "app": "Demo.MaterialEx",
                "property": "SpecNo"
              },
              "name": "SpecNo", "type": "String", "label": "SpecNo"
            },
            {
              "propertyRef": {
                "entity": "MaterialExApp_MaterialSpecificationExpand", "app": "Demo.MaterialEx",
                "property": "MaterialId"
              },
              "name": "MaterialId", "type": "Guid", "label": "MaterialId"
            },
            {
              "propertyRef": {
                "entity": "MaterialExApp_MaterialSpecificationExpand", "app": "Demo.MaterialEx",
                "property": "Id"
              },
              "name": "Id", "type": "Guid", "label": "Id"
            }
          ],
          "blueprintSettings": {
            "viewMode": "g", "viewOptions": "g",
            "tileConfig": {"titleField": "SpecName01", "propertyFields": [], "indicators": [], "commands": []},
            "gridConfig": {
              "commands": [],
              "columnDefs": [
                {"field": "SpecName01", "displayName": "SpecName01", "type": "String"},
                {"field": "SpecValue01", "displayName": "SpecValue01", "type": "Decimal"},
                {"field": "SpecName02", "displayName": "SpecName02", "type": "String"},
                {"field": "SpecValue02", "displayName": "SpecValue02", "type": "Decimal"}
              ]
            },
            "serverSidePagination": true, "enablePaging": true,
            "pagingOptions": {"pageSizes": [10, 25, 50], "pageSize": 25, "currentPage": 1}
          },
          "actions": [
            {
              "id": "SpecAdd",
              "title": "Demo_MaterialEx_MaterialExApp_MaterialEngineeringEx.SpecAdd",
              "main": true, "icon": "svg cmdAdd24", "params": {},
              "show": {
                "expression": "activeContent === 'SpecificationLines' && contents.Master.selectedItem && contents.Master.selectedItem.IsLocked === false"
              },
              "behavior": {
                "type": "command",
                "commandRef": {
                  "command": "MaterialExApp_CreateMaterialSpecificationExpandSingle", "app": "Material",
                  "fullName": "Demo.MaterialEx.Material.MaterialExApp.POMModel.Commands.Published.MaterialExApp_CreateMaterialSpecificationExpandSingle"
                },
                "displayMode": "sidePanel",
                "sidePanelProperties": {"mode": "modal", "size": "small", "position": "right", "autoClose": false, "showConfirmation": false},
                "panelTitle": "Demo_MaterialEx_MaterialExApp_MaterialEngineeringEx.SpecAdd",
                "entityRef": {
                  "entity": "MaterialExApp_MaterialSpecificationExpand", "app": "Material",
                  "fullInfo": "Demo.MaterialEx.Material.MaterialExApp.POMModel.DataModel.MaterialExApp_MaterialSpecificationExpand"
                },
                "query": "",
                "disableWhen": {
                  "expression": "!action.fields.MaterialId || action.fields.MaterialId !== contents.Master.selectedItem.Id || contents.Master.selectedItem.IsLocked !== false"
                },
                "fields": [
                  {
                    "name": "SDId", "type": "String", "label": "SDId", "parameterRef": {"parameter": "SDId"},
                    "inputMode": "inputText", "hidden": true
                  },
                  {
                    "name": "SpecCount", "type": "Int32", "label": "SpecCount", "parameterRef": {"parameter": "SpecCount"},
                    "inputMode": "numeric", "hidden": true
                  },
                  {
                    "name": "SpecName01", "type": "String",
                    "label": "Demo_MaterialEx_MaterialExApp.SpecName01",
                    "parameterRef": {"parameter": "SpecName01"}, "inputMode": "inputText"
                  },
                  {
                    "name": "SpecValue01", "type": "Decimal",
                    "label": "Demo_MaterialEx_MaterialExApp.SpecValue01",
                    "parameterRef": {"parameter": "SpecValue01"}, "inputMode": "numeric"
                  },
                  {
                    "name": "SpecName02", "type": "String",
                    "label": "Demo_MaterialEx_MaterialExApp.SpecName02",
                    "parameterRef": {"parameter": "SpecName02"}, "inputMode": "inputText"
                  },
                  {
                    "name": "SpecValue02", "type": "Decimal",
                    "label": "Demo_MaterialEx_MaterialExApp.SpecValue02",
                    "parameterRef": {"parameter": "SpecValue02"}, "inputMode": "numeric"
                  },
                  {
                    "name": "SpecNo", "type": "String", "label": "SpecNo", "parameterRef": {"parameter": "SpecNo"},
                    "inputMode": "inputText", "hidden": true
                  },
                  {
                    "name": "MaterialId", "type": "Guid", "label": "MaterialId",
                    "parameterRef": {"parameter": "MaterialId"}, "inputMode": "inputText", "hidden": true,
                    "value": {"expression": "contents['Master'].selectedItem.Id"}
                  }
                ],
                "onExit": {"refreshAndSelectContents": [{"content": "SpecificationLines", "key": "MaterialSpecificationExpandId"}]}
              }
            },
            {
              "id": "SpecUpdate",
              "title": "Demo_MaterialEx_MaterialExApp_MaterialEngineeringEx.SpecUpdate",
              "main": false, "icon": "svg cmdEdit24",
              "params": {"Id": "contents.SpecificationLines.selectedItem.Id", "MaterialId": "contents.Master.selectedItem.Id"},
              "show": {
                "expression": "activeContent === 'SpecificationLines' && contents.Master.selectedItem && contents.Master.selectedItem.IsLocked === false && contents.SpecificationLines.selectedItem && contents.SpecificationLines.selectedItem.MaterialId === contents.Master.selectedItem.Id"
              },
              "behavior": {
                "type": "command",
                "commandRef": {
                  "command": "MaterialExApp_UpdateMaterialSpecificationExpandSingle", "app": "Material",
                  "fullName": "Demo.MaterialEx.Material.MaterialExApp.POMModel.Commands.Published.MaterialExApp_UpdateMaterialSpecificationExpandSingle"
                },
                "displayMode": "sidePanel",
                "sidePanelProperties": {"mode": "modal", "size": "small", "position": "right", "autoClose": false, "showConfirmation": false},
                "panelTitle": "Demo_MaterialEx_MaterialExApp_MaterialEngineeringEx.SpecUpdate",
                "entityRef": {
                  "entity": "MaterialExApp_MaterialSpecificationExpand", "app": "Material",
                  "fullInfo": "Demo.MaterialEx.Material.MaterialExApp.POMModel.DataModel.MaterialExApp_MaterialSpecificationExpand"
                },
                "query": "$filter=Id eq {{params.Id}} and MaterialId eq {{params.MaterialId}}",
                "disableWhen": {
                  "expression": "!action.queryResult.Id || params.MaterialId !== contents.Master.selectedItem.Id || contents.Master.selectedItem.IsLocked !== false || (action.queryResult.SpecCount != null && (action.queryResult.SpecCount % 1 !== 0 || action.queryResult.SpecCount < -2147483648 || action.queryResult.SpecCount > 2147483647))"
                },
                "fields": [
                  {
                    "name": "Id", "type": "Guid", "label": "Id", "parameterRef": {"parameter": "Id"},
                    "inputMode": "inputText", "hidden": true
                  },
                  {
                    "name": "SDId", "type": "String", "label": "SDId", "parameterRef": {"parameter": "SDId"},
                    "inputMode": "inputText", "hidden": true
                  },
                  {
                    "name": "SpecCount", "type": "Int32", "label": "SpecCount", "parameterRef": {"parameter": "SpecCount"},
                    "inputMode": "numeric", "hidden": true
                  },
                  {
                    "name": "SpecName01", "type": "String",
                    "label": "Demo_MaterialEx_MaterialExApp.SpecName01",
                    "parameterRef": {"parameter": "SpecName01"}, "inputMode": "inputText"
                  },
                  {
                    "name": "SpecValue01", "type": "Decimal",
                    "label": "Demo_MaterialEx_MaterialExApp.SpecValue01",
                    "parameterRef": {"parameter": "SpecValue01"}, "inputMode": "numeric"
                  },
                  {
                    "name": "SpecName02", "type": "String",
                    "label": "Demo_MaterialEx_MaterialExApp.SpecName02",
                    "parameterRef": {"parameter": "SpecName02"}, "inputMode": "inputText"
                  },
                  {
                    "name": "SpecValue02", "type": "Decimal",
                    "label": "Demo_MaterialEx_MaterialExApp.SpecValue02",
                    "parameterRef": {"parameter": "SpecValue02"}, "inputMode": "numeric"
                  },
                  {
                    "name": "SpecNo", "type": "String", "label": "SpecNo", "parameterRef": {"parameter": "SpecNo"},
                    "inputMode": "inputText", "hidden": true
                  },
                  {
                    "name": "MaterialId", "type": "Guid", "label": "MaterialId",
                    "parameterRef": {"parameter": "MaterialId"}, "inputMode": "inputText", "hidden": true
                  }
                ],
                "onExit": {"refreshAndSelectContents": [{"content": "SpecificationLines", "key": "Id"}]}
              }
            },
            {
              "id": "SpecDelete",
              "title": "Demo_MaterialEx_MaterialExApp_MaterialEngineeringEx.SpecDelete",
              "main": false, "icon": "svg cmdTrash24", "params": {},
              "show": {
                "expression": "activeContent === 'SpecificationLines' && contents.Master.selectedItem && contents.Master.selectedItem.IsLocked === false && contents.SpecificationLines.selectedItem && contents.SpecificationLines.selectedItem.MaterialId === contents.Master.selectedItem.Id"
              },
              "behavior": {
                "type": "confirm",
                "commandRef": {
                  "command": "MaterialExApp_DeleteMaterialSpecificationExpandSingle", "app": "Material",
                  "fullName": "Demo.MaterialEx.Material.MaterialExApp.POMModel.Commands.Published.MaterialExApp_DeleteMaterialSpecificationExpandSingle"
                },
                "confirm": "Demo_MaterialEx_MaterialExApp_MaterialEngineeringEx.SpecDeleteConfirm",
                "fields": [
                  {
                    "name": "Id", "type": "Guid", "label": "Id", "parameterRef": {"parameter": "Id"},
                    "inputMode": "inputText",
                    "value": {"expression": "contents['SpecificationLines'].selectedItem.Id"}
                  }
                ],
                "onExit": {"refreshAndSelectContents": [{"content": "SpecificationLines", "key": "Id"}]}
              }
            }
          ]
        }
      }
    }
  ]
}
```

### 跟一次查询和一次写入

假设主表选中物料 A，明细第二页选中规格 X。A、X 分别代表两个不同的 Guid。

第一次联调可在**测试物料**上先新增一行，按以下顺序在网络面板核对。以下路径均相对于 `/sit-svc/Application/Material/odata/`。将 A、X 换成实际 Guid。

1. 打开物料 Screen 后查 `GET Material`。选中 A、打开规格标签，核对目标实体集为 `MaterialExApp_MaterialSpecificationExpand`。第二页应带 `$filter=MaterialId eq A`、`$top=25`、`$skip=25`、`$count=true`；父条件放在明细 content 的 query，页码与总数由分页器生成。新建模块时保持明细查询只由一个地方指定默认排序，检查最终 URL 中的 `$orderby`。
2. 只选 A，点规格新增。在 `POST MaterialExApp_CreateMaterialSpecificationExpandSingle` 的正文中应能找到 `{"command":{"MaterialId":"<A>","SpecName01":"长度","SpecValue01":12.5}}` 所示的业务字段。其它可选字段随表单取值。响应中的 `MaterialSpecificationExpandId` 是新规格 X。随后重查的集合仍受 A 限定；若当前页看不到 X，可在该实体集按 `Id eq X and MaterialId eq A` 回读。
3. 编辑 X 时，先从规格实体集 GET 限定 X 与 A 的详情。确认保存才发 `POST MaterialExApp_UpdateMaterialSpecificationExpandSingle`，正文使用技术主键 `Id=X` 和父键 `MaterialId=A`，同时带回详情中需要保留的 SDId、SpecCount、SpecNo 及两组规格名称和值。详情零行或隐藏字段不能无损转换时，阻止提交。删除确认发 `POST MaterialExApp_DeleteMaterialSpecificationExpandSingle`，正文只需要 `{"command":{"Id":"<X>"}}`。打开面板、取消或仅切换标签均不应产生写请求。

| 操作 | 参数从哪里来 | 请求完成后检查什么 |
|---|---|---|
| 看 A 的第二页规格 | 查询规格实体集，过滤条件为 `MaterialId eq A`。每页 25 条时，第二页带 `$skip=25`、`$top=25`；总数应是筛选后属于 A 的行数。按名称排序时用明细 Id 打破同名并列。 | 切到物料 B，后续查询带 B，只允许操作 B 的规格。验收切主后页码与总数，特别测试从 A 的第二页切到只有一页或零行的 B。 |
| 新增 | 只选 A 也可打开面板。隐藏字段 `MaterialId.value.expression` 从 Master 取 A，`parameterRef.parameter` 将其写入创建命令；两组名称与数值取自表单。明细查询的 `$filter` 本身不会向命令传参。 | 创建处理器返回 `MaterialSpecificationExpandId`。原模块的回选键填 `Id`，本例显式取实际响应字段。重查 A 的明细，若新增行仍可见则尝试回选。 |
| 修改 | 点击编辑时，`actions[].params` 保存 X 与 A，`behavior.query` 以这两个键回读完整规格；字段按名称从回读结果预填。提交时 `Id=X` 定位明细，`MaterialId=A` 随其他写入字段提交。路由参数与命令字段各有自己的映射。 | 修改处理器逐项赋值，成功响应未显式返回 Id。运行库可用输入 X 尝试回选。旧数据若缺失、已移到别的物料或隐藏字段不能无损回填，应停在面板核对。SpecCount 在实体中为 Decimal、在命令中为 Int32，本例会拦下无法无损转换的值。 |
| 删除 | 点击删除时 `fields[].value.expression` 从明细取 X，确认后只提交 `Id=X`。取消确认应无写请求。 | 删除成功后重查 A 的明细，核对 X 消失、旧选择清除；删除末页唯一一行时检查能否回到有效页。 |
| 刷新与失败 | 三项动作的 `refreshAndSelectContents[].content` 都填 `SpecificationLines`。本例的三个处理器只写规格，选中的物料仍为 A。 | 若实际命令还改变主表展示的状态或汇总值，再安排按 A 回读主表并保留父选择。权限拒绝、业务失败和结果未知分别验收；回包丢失先按父键和业务标识回读，避免重复新增。 |

参考模块的新增按钮检查主表锁定，编辑和删除各有自己的显示条件。本例统一收紧了按钮条件。服务端仍须校验权限、归属和允许的状态：现有更新处理器按规格 Id 查找并写入传入的 MaterialId，删除处理器也按规格 Id 查找。若业务禁止跨物料操作，要由后端验证。这个两层示例依赖已经公开的实体与单条写入口；用于任务记录等其他模型时，先逐层核对它们自己的发布契约。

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

## 接实际业务时怎样调整 Demo

| 场景 | 页面怎样处理 |
|---|---|
| 单表配置 `InteroperationConfiguration` | `AdapterApp` 有实体链接及单条、批量增删改别名。列表仅读必要列。单增返回 Id，单改按 Id 逐字段赋值，包含 UserName 和 Password。要保留旧密码时，先确认服务端能明确区分保持、替换、清空。列表投影、掩码和半张表单都不适合作为更新请求。Sequence 保留字符串形式，Timeout 保留数值语义。 |
| 批量与部分成功 | 批量新增、修改传 Items，批删传 Ids，批增返回 Ids。旧批改跳过未找到的 Id，批删处理查到的记录。按选中的键逐项核对。连续调用多个根命令时，前一项可已提交，重试前先区分成功项、失败项和结果未知项。 |
| 任务记录 `RecordMain → RecordRow → RecordRowDetail` | 用一份草稿编辑行与明细，提交时交给任务组件调用 `TaskDeskApp / AddTaskRows`，入参为 `{TaskId, Items:[{NId, Sequence, Items:[{NId, Val, Sequence}]}]}`。功能块根命令 `SubmitTaskRecord` 创建记录并请求完成，无返回头 Id。按原 TaskId 核对记录和任务状态。 |
| 任务清单中的 UIComponent | 只提供控件及输出草稿。任务组件从宿主取得 TaskId 并读取实例参数，独占提交锁、动作回查和退出暂停。仅保存参数时走 `TaskDeskApp / SaveTaskOutputs({TaskId, IsComplete:false, Parameters:[{Id, ParameterNId, ParameterValue}]})`，每项 Id 取实例参数行 Id。整单操作已经请求完成时禁止再发完成命令。 |
| 宿主扩展 | `OrderExApp` 自己发布的扩展契约挂在 `PICore`。现有扩展引用了 `TaskRules.OPModel`，未见上述三层链接、任务别名或 `ProductionData.OPModel` 引用。若方案要求从宿主读取或执行，先核对宿主已有读模型与公开动作，缺哪项就将对应动作列为待发布。若明确要消费 `TaskDeskApp` 已发布的任务写入口，则按该服务的授权和任务参数调用；这条调用路径不会给宿主增加三层实体链接。 |
| 分页子项、版本与重试 | 用头 Id 查行、行 Id 查明细，按稳定键跟踪显式增改删。翻页保留未加载子项。需拒绝过期写入时，由命令接收预期版本并在服务端原子校验。提交中锁定操作，业务拒绝保留草稿；回包丢失先核对记录与任务状态，写成功但回读失败只重试查询。 |

### 从正常入口做联调验收

静态阶段核对工程项、清单与路由 id、资源键、目标 POM 的实体链接与发布别名、参数类型和回读键。在目标 OP 环境使用专用测试数据验证下面的行为；记录入口、账号角色、业务 Id、动作名、业务结果以及回读结果。诊断信息只保留定位请求所需字段，避免保存含密码或令牌的请求正文。

| 场景 | 验收时看什么 |
|---|---|
| 能看、能读、能写 | 从真实菜单和直接链接分别进入，用只读与可写账号试同一条记录。核对导航或屏幕授权、读模型可见范围、命令执行授权这三项；`securable`、按钮 `show` 及禁用状态只描述界面，命令仍要由服务端授权。 |
| 共享侧栏及跨 App 授权 | 用能读宿主工单、无权执行目标 App 命令的账号打开预混侧栏，确认提交被拒后草稿仍在。再用已获授权的账号从工单列表和工序标签分别操作，核对请求中的工单号、命令参数及回读位置。从编辑链接直接进入且丢失所选行时，检查网络记录中没有新增请求。 |
| 两个会话编辑同一行 | A、B 先读取同一版本，A 保存后 B 再提交。若要求保护 A 的修改，命令必须在同一事务内校验预期版本，冲突时页面保留 B 的输入并重新读取供核对。示例的 `EditReason(Id,Name)` 和现有配置单改没有预期版本参数；单靠页面比较时间戳无法满足这个要求。 |
| 提交成功、拒绝或失联 | 成功后只重试失败的回读；业务拒绝保留草稿并显示原因；回包丢失按稳定业务标识或任务状态核对。若要求可安全重放，必须有服务端幂等键和可查询的处理结果，同一次逻辑提交的重试复用原键。核实前不重新触发完成任务、批量新增等动作。 |
| 主从分页及离开页面 | 从 A 的第二页切到无明细的 B，再取消选择；旧行不能继续被编辑或删除。保存开始后导航到另一个屏幕，旧回包不能跳走新页面。若页面逐项写入，模拟中间一项失败并核对已提交项；若承诺整单回滚，要在事务外同时核对表头、各级明细与任务状态。 |
