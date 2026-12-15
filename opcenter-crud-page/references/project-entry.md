## 项目位置与要开发的文件

以原因代码管理为例。App 短名为 `ReasonApp`，UI 命名空间为 `Demo.ReasonApp`。在解决方案中展开 **ReasonApp.UserInterface → Demo.ReasonApp**；下文的 `components/`、`modules/`、`resources/` 都从这里算起。

### 在 Project Studio 中选创建方式

| 要交付什么 | 在哪里点“添加 → 新项”（Visual C# → Web） | 会创建什么，接下来改哪里 |
|---|---|---|
| 嵌入已有页面的一块编辑区 | 右键 `components/`，选 **UIComponent**，命名为 `ReasonEditor`。在向导中填写标题、尺寸及需要的方法、事件和属性。 | `components/ReasonEditor/ReasonEditor.html` 写模板，`ReasonEditor.js` 写注册与控制器。同级 `components/<组件注册名>.json` 保存组件清单。用清单的 `identity.source` 挂载，核对 `uiComponent.identity.name` 与 JS 注册名、`templateUrl` 与 HTML 路径。修改向导契约后同步修改 JS。 |
| 可导航的 AngularJS 管理页 | 右键 `modules/` 添加 **UI Module**，命名为 `ReasonModule`。再右键新建的 `modules/ReasonModule/` 添加 **UI Module Screen**，命名为 `ReasonScreen`。 | 第一步生成模块清单与模块目录里的 `module.js`。第二步在该目录直接生成下面四对 HTML/控制器和一个屏幕服务。 |
| 标准模型驱动列表和动作 | 构建包含目标实体的 POM，在 UI 工程启动 **Start UI Model-Driven Server**。右键 `modules/` 添加 **UI Model-Driven Module**，例如命名为 `UIModelDrivenModule1`。 | 生成 `modules/Demo.ReasonApp.UIModelDrivenModule1.mdui`。右键打开 **Open UI Model-Driven Module Editor**，点 **+ → Screen**，在同一清单配置布局、内容和动作。更新 POM 后重新构建并重启编辑服务。 |

### 模型驱动工程成员

**通用规则：** 新建、合并回写或改名时，逐项核对最终模块和所有正式资源。拆分目录不进工程。运行时 JSON 可访问、构建通过或 ZIP 有文件，都无法证明当前 VS 已加载项目项。

1. 先定位打开目标解决方案和 UI 工程的 VS 实例。已打开时，对缺项优先使用对应模块或资源文件夹的 `ProjectItems.AddFromFile`，只保存目标工程。先检查未保存修改并保护工程 XML，沿用[项目成员验收](screen-style.md#项目成员验收)的操作约束。不要强制重载、重复追加 Include 或保存其他工程。
2. 检查磁盘上每个文件恰有一个可见的无条件 Content，并用[成员检查脚本](../scripts/Test-OpScreenMembership.ps1)分别验证 MSBuild 和当前 VS。传入实际工程、最终模块路径、匹配的 MSBuild 目录及已连接的 DTE。默认检查同名前缀的 zh-CN 和 en-US 资源，命名或语言不同用 `-ResourceFiles` 明确传入完整路径数组。

```powershell
& ./scripts/Test-OpScreenMembership.ps1 -Project $project -ModelDrivenModule $modulePath -MSBuildBin $msbuildDir -Dte $dte
```

3. 对每个文件核对 `MSBuildContent` 和 `VisualStudioMember`。若 VS 为 False 而磁盘已有登记，修复当前实例里的缺项，再复查项目已保存、磁盘无重复且原项目项无丢失。SSH 与桌面会话隔离时可分开运行两个检查，缺少结果的一列为 NotChecked，须单独报告未验证。

离线运行 [Test-OpScreenMembershipRules.ps1](../scripts/Test-OpScreenMembershipRules.ps1) 可复现模块存在于磁盘但未进入 VS、语言文件漏项、归属错误工程等情况。模拟 DTE 仅测试检查器，实机仍需核对已打开的实例。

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
| ReasonScreen-srv.js | 注册屏幕服务，公开 getAll、create、update、delete。请求参数组装与回读校验在对应控制器处理。 |
| `resources/Demo.ReasonApp.ReasonModule.zh-CN.json`、同名 `.en-US.json` | 放列表标题、列名和按钮翻译键，由模板或 `$translate` 取用。 |

表中 `ReasonScreen-*` 均在 `modules/ReasonModule/`。子状态通过 `property-area-container@` 挂载侧栏模板。新增文件后，在 UI 工程的 `.csproj` 核对 Content 项。若选择 .mdui，在 `states[].contents` 绑定实体集或读取函数，用 `actions[].behavior.commandRef` 和 `fields[].parameterRef` 映射命令与输入，使用 `onExit` 配置成功后的刷新。

### 从入口反查文件是否接通

**标准 AngularJS 屏幕。** 先找 `modules/<模块名>.json` 的 `states[].id`。它应等于列表控制器向 `$stateProvider` 注册的 state 名。该 state 的 `views['Canvas@'].templateUrl` 应指向列表 HTML；子状态 `.edit` 的 URL 携带 `:id`，在 `property-area-container@` 装入编辑模板。传递的 `selectedItem` 只可优化显示，刷新浏览器或从收藏链接进入时，应能仅凭 URL 的 Id 读到详情。临时筛选条件、业务标识与含凭据的编辑草稿应分别管理，凭据只留在需要它的表单内。

再沿加载方向核对一次：这个工程的 UI 入口 `app.js` 将页面模块列入应用依赖，`config.js` 中可核对屏幕 id 和 `applicationServiceUrls`。检查当前配置及生成结果，修正在工程中维护的清单、路由或模块注册源。屏幕 JS 用 `angular.module(name)` 取回已定义的模块；重复用 `angular.module(name, [])` 定义同名模块会丢失先前注册。核对 HTML、JS 和语言资源的工程项及加载路径。发现菜单可见但画布为空时先查 state、视图名、模板加载和注入错误；页面已显示但列表取数失败时再查读服务、请求和响应。

**在已有宿主页加内容。** 先确认从原有标签进入还是创建独立菜单，再选择扩展文件或独立清单。

| 要交付的入口 | 要维护的源文件 | 改完从哪里验收 |
|---|---|---|
| 在宿主原有 Material Engineering 页加规格标签或动作 | 打开或创建目标模块对应的 .ext。`baseAppName`、`baseAppModuleName`、`baseAppVersion` 指定基线；在宿主原 state id 下扩展相应 content/action。升级宿主时重新核对版本和被引用的 state、content、字段与动作。 | 打开原宿主入口，确认原标签、原动作和新增内容可同时使用。 |
| 在扩展包内交付一个单独的模型驱动页面 | 维护具有独立模块名、state id 和导航配置的 `.mdui`。[物料规格 Demo](mdui-specifications.md) 走这条路径，读写仍指向宿主 `Material`。 | 打开新入口并试一次直接导航；另查原宿主页是否仍能正常使用。 |

检查目标 UI 工程，将本次新增的 .ext、.mdui 和实际由工程管理的模块清单登记到 .csproj。扩展时核对 extendedModuleName、extendedModuleVersion 与目标宿主，避免覆盖宿主文件。

### 模型驱动页从哪里注册

以下文件以 `<App>.UserInterface/` 为根。用 **N** 表示业务命名空间，例如 `Demo.ReasonApp`，用 **M** 表示模块全名，例如 `N.ReasonListMD`（将 N 展开）。模块的点分全名、以 `home.` 开头的 Screen id、Screen 内的 content id 分别用于加载模块、导航和绑定选中项。

| 顺序 | 开发时填什么 | 在本地 UI 工程或运行输出中怎样检查 |
|---|---|---|
| 1. 建源文件 | 新建独立模块后维护 `N/modules/M.mdui` 的 `name`、`states[].id`、布局和内容。新文案放 `N/resources/M.zh-CN.json` 和 `M.en-US.json`，并在同目录 `resources.json` 登记文件前缀。 | UI 工程的 `.csproj` 中能找到该清单与新增语言文件的 `Content Include`。标准模型驱动屏幕使用平台蓝图，无需再建 `*-list-ctrl.js` 或手工注册同名路由。 |
| 2. 注册 Screen | 保存模块，在 OP 开发工具中构建 UI 工程，并在目标 UI 应用的导航配置选择该 Screen。新独立模块用新 id；给原宿主加标签沿用原 state。 | 核对目标应用的 `app.js` 已将 M 加入应用依赖和模块初始化列表，并调用 `mdService.initStates()`。在 UI 根目录 `allStates.json` 查**完整** Screen id，核对 `module === M`、布局和面板动作。运行库据此注册 Screen 与动作子状态；确认删除在当前页执行，无需单独的 Delete 子状态。 |
| 3. 接菜单与权限 | 独立单页选 Screen，多屏模块选分组下实际要打开的子 Screen。让目标角色具备这张屏幕及相应命令的权限。 | 目标 UI 的 `config.js` 中，单页在 `CONFIG.menu[].id`，物料多屏入口在 `menu[].contents[].id`。在 `screens.json → screens[].id` 核对屏幕标识。能显示菜单、能进入 state、能调用命令要分别验证。正式部署以目标 UI 应用的导航与授权配置为准。 |
| 4. 看首个请求 | 在刚建的入口打开页面，先看模块加载，再看 OData。 | 此版本按 `allStates.json` 中的模块全名请求 `N/modules/M.json`。这里的 JSON 是供运行时加载的模块清单。出现 404 或旧动作时，先核对源文件的工程项、构建输出和当前加载的 UI 版本；只改菜单或把源 `.ext` 改后缀都无法完成注册。清单已加载、实体查询仍失败时，再核对 `applicationServiceUrls[服务短名]` 和该地址的 `$metadata`。 |

开发时维护向导源文件、资源和目标 UI 配置，生成结果用于核对。对接已有模块时保留其他 Screen 和动作；同一 Screen 内让不同 content 的动作 id 唯一，运行库按 Screen id 与动作 id 生成子状态和命令方法。
