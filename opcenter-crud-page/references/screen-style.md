# 通用 OP 单表 CRUD 模板与验收

**通用规则：** 模板、控制器片段与测试用的最小 UI 骨架均在 Skill 内。离线生成回归只需 Python 3.9+。对真实工程做构建和浏览器验收时使用目标环境自己的平台、控件和契约。

**通用规则：** 从目标工程读取公开模型、服务名和现有入口，再把映射传给生成器。目标工程没有同类页面也可以开始。生成器用相对自身路径定位模板，允许从任意工作目录调用。

## 先核对契约

从实际发布的 POM、UI 配置、元数据和后端验收记录确定功能块全名、模块、主状态、App 短名、实体集、Id 类型、公开命令、字段、并发和删除语义。保留已有主状态、功能块及菜单入口，避免把工程目录名当成服务名。

| 通用规格项 | 从哪里取值 | 模板使用方式 |
| --- | --- | --- |
| functionalBlock、module、state | 目标 UI 功能块根目录、业务模块名、已有主状态 | 生成模块名、路由、服务名和脚本路径。state 可省略，新建时自动派生 |
| appName、serviceUrl、entity | 目标 App 的服务配置及 OData 实体集 | 列表 ICV 服务端分页和详情 GET，服务 URL 采用已确认的同源地址 |
| commands.create / update / delete | 目标 POM 发布别名 | 仅用于写入。列表、详情、写后回读都用 OData |
| fields、labels、search | 实际字段、可写范围、双语显示名和检索键 | 自动生成表格列、表单、翻译、控件选项和写入映射 |
| enabled、reason、version | 实际停用、审计和并发契约 | 指明布尔字段、原因参数、时间戳字段、写入参数及格式前缀。不要在页面强行补造后端字段 |

[通用示例](../assets/crud.example.json)使用虚构的 CatalogEntry，演示模块名与实体名不同、公开命令改名和自定义字段映射。示例用于说明模板参数，不代表项目业务规则。

[样例参数](../assets/TestEquipment.json) 对应测试工程的 13 个业务字段、必填原因、可编辑编码、停用标记和时间戳版本。现成生成器支持 Guid Id、写后返回 Id、全量更新、布尔停用、操作原因及时间戳并发的单表。普通实体不应凭此模板新增字段。复制规格到工程外，再替换 functionalBlock、appName、module、entity、commands、search、fields、labels、version 等。可用 state 保留已发布的 home.* 主状态。serviceUrl 仅使用核实过的同源路径，已有映射时可省略。若宿主运行时提供地址，核实后用 runtimeProvidesUrl=true。不可在配置中保存令牌。

- 控件用 sit-text、sit-numeric、sit-textarea、sit-select 和 sit-date-time-picker。choices 为值、中、英三元组。标为 width 的字段进入 ICV 列，文本列可筛选。样例 numeric 对应 Int32，decimal 用文本输入保护 decimal(18,6) 的原始值，无法确保 JS 数值精度时阻断提交。其他精度、局部更新、复合键、硬删除、不同并发或归档语义需适配模板、服务和测试。
- 生成目录已有手工修改时，先在隔离副本生成基线再按文件合并。生成器拒绝覆盖不同的页面文件。旧版合并侧栏迁移时先保留原入口，替换旧注册和资源，不并排注册两个同名 state。不要直接用示例向现有业务工程追加重复台账。

## 运行

Python 3.9+ 标准库即可生成及验收。使用目标 App 自己的标准 Project Studio UI 外壳。遇到未知菜单、依赖声明、脚本入口或条件 Content 先核对实际宿主。

```powershell
$tool = './scripts/screen_crud.py'
# 将通用样例复制到工程外并按目标契约填好后使用该副本
$spec = $targetSpec
# $project 是目标 *.UserInterface.csproj 的实际路径
python $tool --project $project --spec $spec
python $tool --project $project --spec $spec --apply
python $tool --project $project --spec $spec --check
# 在请求了构建并生成 Installer ZIP 后
python $tool --project $project --spec $spec --zip $installerZip
```

默认预览。执行 --apply 后原文件保存在 UI 目录旁的 op-ui-before-*，脚本按原编码标记及换行写入，检测并发改动并复查。--check 严格比较生成模板及登记。--zip 另逐个比较 ui/ 下的资源与源码字节。遇到已有定制页面，不应以覆盖源码来消除差异，应人工按下列规则核验定制部分。

## 必过项

| 项目 | 核对内容 |
| --- | --- |
| 文件与路由 | [十文件模板](../assets/screen) 中 module.js 定义模块、Screen-srv.js 共享服务、Screen-list/select/add/edit 各有独立 HTML 和控制器。各控制器文件 .config 注册自己的状态，controllerAs 为 vm。list 挂 Canvas@，.select、.add、.edit 挂 property-area-container@。按 Id 重读，直接链接不依赖 selectedItem。 |
| 工程 | 新增模板、JS、模块清单、双语资源、resources.json 和项目新增的样式都要登记一次 Content。样例沿用 OP 样式，无独立 CSS。检查真实加载的 app.js、两套启动页、config.js、菜单 id、模块清单、根依赖和引用顺序。核对已有 .csproj 的条件及通配符。 |
| 列表 | itemlist、sit-command-bar、sit-command、sit-item-collection-viewer，使用 viewerData、viewerOptions、单选回调与按钮可见性。ICV 的 findAll(opt) 将 opt.options 交给 Screen.service.getAll，保留 $filter、$orderby、$top、$skip、$count。集合取 result.value，保留 result.count。 |
| 表格配置归属 | Screen-list-ctrl.js 的 initGridOptions 内直接生成 columns 和 filterFields 数组，sortInfo 与 gridConfig 复用本页列。表头翻译、列宽、cellFilter、cellTemplate、筛选、快搜、排序、分页、选中及刷新都由页面控制。其他含表格的页面同理。 |
| 服务边界 | Screen-srv.js 仅注册远程调用。getAll(options) 原样透传 OData 条件，create(params)、update(params)、delete(params) 透传命令参数，直接返回 findAll 或 invoke 的 Promise。不得暴露 columns、filters、detail、verify、options、draft、display、ensureWritable 或引入翻译、表单和页面状态。 |
| 页面分工 | list 的 initGridData 传入 opt.options，处理分页结果与读取错误。select 按 Id 查询并映射只读显示。add、edit 在各自控制器中显式初始化 currentItem 和下拉选项，校验输入、构造参数、判断回执并核对回读。edit 还负责版本检查及停用确认。HTML 只绑定本页 vm，不能直接调用服务。 |
| 复用方式 | [控制器片段](../assets/partials) 仅供生成器展开。按字段类型生成映射和控件绑定，不向 App 拷贝片段或引入额外 JS。修改片段后用两套规格重新生成并验收。 |
| 侧栏 | sidePanelManager 设置标题并打开。command-bar-side-panel 与 side-panel-property-area-body 分区，按钮沿用 btn side-panel-button。详情必须 sit-mode="view"，不显示必填标记。新增、编辑各自初始化 currentItem 草稿，监听 sit-property-grid.validity-changed。用模块翻译键和 $translate.instant。 |
| 写入与回读 | 在控制器按 result.data.Succeeded 判断结果。保留 false、零、null、原日期偏移及精度。设备样例在编辑子状态确认停用，填写原因后调用删除命令。提交结果不明时锁定表单，仅重试 GET 核对，不重放写请求。 |
| 验收 | 列表、详情、筛选、分页、回读只走 GET。写入一次，成功后按 Id 回读再刷新。业务错误保留输入，结果不明先核对，回读失败只重试读取。检查权限、隔离和两会话冲突。切换语言验证标题、按钮、列、枚举及提示。 |

## 项目成员验收

**通用规则：** 项目树的虚线文件可能只存在于磁盘。以下各项分别报告。编译、ZIP 和文件存在不能证明已纳入正在使用的 VS 项目。

1. 传统显式工程的每个文件都要有一个无条件、可见的 Content 项。优先与模块的 module.js 放在同一组，或放在第一条 .targets 导入和 ProjectExtensions 之前。对隐藏、条件、其他类型、错误位置及重复项先核对并修复。不要重写无关 XML，也不要在旧登记之外再次追加。
2. 对可信工程在匹配版本的 VS PowerShell 中运行 [成员检查脚本](../scripts/Test-OpScreenMembership.ps1)。使用与构建一致的 Configuration 和 Platform。-MSBuildBin 指向 MSBuild.exe 所在目录，确认十个实际 Content 项均唯一且可见。
3. 工程已在 VS 打开时，核对解决方案和项目完整路径。通过已连接的 DTE 检查 Solution.FindProjectItem(path).ContainingProject.FullName。若未纳入，先备份 .csproj，核对未保存修改，使用正确父节点的 ProjectItems.AddFromFile(path)，只保存目标项目。不能强制重新加载丢弃用户改动。再次检查十个成员、项目保存状态和磁盘登记。SSH 会话与 VS 桌面可能隔离，未连接时如实报告 NotChecked。
4. 对照 --zip 检查最终安装包。旧项目及定制 targets 的可见性以 VS 和实际 MSBuild 为准，本静态规则只约束模板所支持的标准工程。

```powershell
& ./scripts/Test-OpScreenMembership.ps1 -Project $project -Spec $spec -MSBuildBin $msbuildDir
# 已连接目标 VS 实例时，在相应会话再核对
& ./scripts/Test-OpScreenMembership.ps1 -Project $project -Spec $spec -Dte $dte
```

## 可复现测试

登记测试须校验服务公开方法、各页面允许的调用、下拉控件绑定及表格配置归属。浏览器测试须通过页面触发特殊字符查询、失败重查，并确认写入次数不变。

- [登记回归](../scripts/test_registration.py) 默认只需要 Python。执行 `python ./scripts/test_registration.py`，脚本在临时目录创建最小 UI 外壳，独立生成两套不同模块，检查十文件、服务地址、命令、占位符、不同规格之间的名称泄漏、重复登记、过期 ZIP 和手工改动。检测到 Node 时附加 JS 语法检查。也可传入干净的目标 UI 骨架作为可选参数。
- [设备台账浏览器回归](../scripts/test_screen.cjs) 需要 Node、Playwright、Chromium 和目标 App 的 `common/`。运行 `node ./scripts/test_screen.cjs $generatedUi`，默认使用该 UI 自带控件。可追加控件所在的 UI 根目录、功能块全名、模块名和 App 服务短名。测试页单独声明 Permissions-Policy 以兼容在启动时注册 `unload` 的 UI 运行时，无需修改目标工程。CHROME_BIN 可指定浏览器，PREVIEW_DIR 可指定截图目录。测试业务为 TestEquipment，其他业务需按实际契约替换 HTTP 数据和断言。此项不验证在线服务和真实权限。
- 报告须列出文件对照、路由与资源、GET/POST、构建与 ZIP、服务器验证五类结果。没有实际部署时明确标出未测的权限、服务端与数据库行为。
