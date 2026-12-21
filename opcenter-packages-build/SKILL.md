---
name: opcenter-packages-build
description: 用于 Siemens Opcenter EX FN/PR 的 Library、App、EApp 初始化、依赖修复、安装、Restore、编译、检查 Copy to Engineering Target Folder 和发布。用户说“部署到 OP”“发布到 OP”“更新 OP Solution”时，按依赖顺序完成构建、重载、打包、停服、部署、更新数据库和启动。
---

# OP 工程初始化、编译与发布

## “部署到 OP”的默认入口

**默认本机执行。** 从已安装 Opcenter 管理工具的 Windows 主机打开 PowerShell，直接调用本 Skill 的脚本。本机执行无需 SSH。先核对当前主机、站点清单和目标 Solution，缺少工具或目标不符时报告差异，不自动连接其他主机。仅在用户指定远程执行时使用[可选的 SSH 入口](references/publish.md#可选的-ssh-入口)。

**新增菜单或 Model-Driven 模块。** 先查[正式 UI 关联和异常恢复](references/ui-release.md)。明确工厂、UI 应用短名、模块全名和可见入口 Screen 后，按 App 标签配置 `uiModules`。在应用刷新后、打包前核实关联，仅补缺项。未配置时保留原流程，单独报告正式菜单未验证。数据库步骤异常时先停，核对本次事件和状态。不要根据退出码直接启动、重发或自动回收应用池。

**固定入口。** 按[本机执行与站点配置](references/publish.md#本机执行与站点配置)设置工程根目录和发布清单。从 `scripts` 目录用 `.\Update-OpSolution.ps1 -App $appName` 预览，明确部署后加 `-Apply`。已授权同版覆盖才另加 `-AllowReplace`。单个应用传 `-App $appName`，指定多个应用传 `-Include $appNames` 字符串数组。精确匹配请求的应用名，禁止硬编码、按前缀批量匹配或找不到时退回全量。新应用在站点清单登记相对路径即可。真实站点配置、凭据和原始执行日志留在仓库外。

**预检与验收。** 入口自动执行 [Test-OpEnvironment.ps1](scripts/Test-OpEnvironment.ps1) 和 [Test-OpDeployment.ps1](scripts/Test-OpDeployment.ps1)。预检确认管理机、活动 Solution 与已配置的服务和注册信息。启动后复查配置的 HTTP、数据库列等。验收失败且 Applied=true 时仅复查，不自动重发。未配置的检查、真实业务访问和运行版本单独报告。

**发布默认不备份。** 仅按用户本次明确要求的范围备份。单 App、多包、全流程发布、同版覆盖、实体变更和 updatedb 都不自动备份旧 ZIP、Solution 或数据库，也不例行询问是否备份。完整备份必须由用户明确提出，按本次指定清单单独调用 [Backup-OpSolution.ps1](scripts/Backup-OpSolution.ps1)。沿用发布范围时不要沿用以前的备份授权。无需提供恢复点。保留现有备份。

**通用规则：** 开发完成后说“部署到 OP”“发布到 OP”“把这次改动部署上去”时，走 [Update-OpSolution.ps1](scripts/Update-OpSolution.ps1) 的完整流程。先读 [执行与验收](references/publish.md)，按当前任务、现有配置和引用关系确定管理机、活动 Solution、改动的包和消费 App。只在缺少必要信息、范围冲突或无法确认目标时补问。不要默认发布示例的全部项目。

| 发布请求 | 选择方式 | 应用刷新与后续操作 |
| --- | --- | --- |
| “发布 SampleApp 到 OP”或当前上下文只涉及一个 App | `-App SampleApp` | 只编译复制该 App，只 reloadapp 一次，随后执行完整的五个公共步骤 |
| “部署 SampleExtension” | `-App SampleExtension` | 只编译复制该扩展，只 reloadextensionapp 一次，随后执行完整的五个公共步骤 |
| “把这次改的库和指定应用部署到 OP” | `-Include` 列出本次相关工程 | 只刷新选中的应用，公共步骤合并执行一次 |
| “全流程发布 / 全量发布所有包” | `-Full` | 按目标清单处理全部工程，先刷新扩展再刷新各 App，公共步骤合并执行一次 |
| “只刷新某个 App，刷新完就停” | 单应用脚本的 Reload | 到刷新为止。只有明确要求仅重载时才这样做 |

**通用规则：** 单个 App 发布仍需打包、停服、部署、更新数据库和启动。范围只影响编译复制和应用刷新。仅明确要求全量时才选择所有包。没有目标或上下文涉及多个不确定的 App 时，先确定范围，不推断为全量。

1. **编译并复制。** 按清单依次处理 Library → App → 扩展 App。每个工程独立 Restore、Rebuild，核验 Installer ZIP 与 Engineering 一致，再处理下一个。已在本次任务完成并核验的同批包可用真实哈希复用，避免重复编译。只有代码完成时仍须编译。
2. **刷新已注册应用。** 进入 SITUnifiedVSToolingPlatformBin。SITUASolutionConf 按清单先 reloadextensionapp，再 reloadapp。使用应用全名，Library 不单独 reload。按已选择的普通 App 复查站点声明的 UI 关联，已有正确入口时跳过，缺少关联才运行精确的 adduimodules。菜单异常或新增范围不符时停在打包前。
3. **整套发布。** 所有刷新成功后仅执行一次 buildsolutionpackage，再由 SITUASolutionAdmin 串行执行 stop → deploy → updatedb → start，每步 timeout 为 3600 秒。不得按 App 重复停服、跳过 updatedb 或在复制到 Engineering 后结束。Include 和 Exclude 只筛包，整套发布作用于当前 Solution。
4. **验证。** 任一步失败立即停止，记录错误、未执行阶段和当前服务状态。启动后核对主机、版本和业务访问。只编译、只刷新、只生成包、明确不部署时遵守用户限定，不扩大操作范围。

## 每次先区分工程勾选、本次复制和运行环境发布

1. 初始化、检查、构建前读取 Installer 的 Copy to Engineering Target Folder，输出 `CopyToEngineering.Stored`。同时报告选定配置、平台、MSBuild 求值及本次覆盖参数。缺失、未知、未勾选应分别说明。仅初始化时沿用原勾选状态，完成依赖和 BeforeBuild 修复后回报。用户要求持久勾选时使用 `-EngineeringCopy Enable`，明确要求取消时使用 Disable。
2. 普通编译固定覆盖为 false。仅本次复制可以单独指定 `-PublishTags`，避免把下游 App 一同发布。核对目标全名、版本、类型与 ZIP 哈希。发布前必须阅读[执行与验收](references/publish.md)。脚本互相引用，首次安装时整目录复制 scripts，包含 [Engineering.ps1](scripts/Engineering.ps1)。
3. “公开实体、发布 Command”属于 App 的 POM 修改。“发布到 Engineering”是写共享包库。“部署到 OP”按上节执行。用户明确限定为只重载、只打包或旧版定向流程时才使用 [Publish-OpApplication.ps1](scripts/Publish-OpApplication.ps1)。不要从编译、Skill 验证或新增引用推断停服、更新数据库或部署授权。

用户在 Visual Studio / Project Studio 中手动创建项目。技能从已有的 `.sln` 开始。根据本次请求选择操作，只执行用户要求的部分。

## 协作约定

独立使用时从现有解决方案、包清单和用户指定范围开始。协作时接收上游和下游的解决方案路径、配置、包全名与版本、变更的模型和类库、应进入 Installer 的资源。先核对真实 `ProjectReference`、程序集和编译项。解决方案依赖只约束构建顺序，缺少源文件、Handler、模型导入或 UI 资源时把缺项交回对应开发者。

后台及页面示例中的构建、引用和部署描述依赖关系。按本次请求分别执行初始化、安装或升级、恢复、编译、写入 Engineering 和服务端部署。只有源码修改时报告尚待生成和验证的内容。多 Skill 共用一份构建清单，每个选中解决方案仅安排一次独立恢复及一次目标编译。模型构建需要的内部刷新照常执行。对照清单和引用版本，区分构建成功、包库已更新和服务已部署。

| 用户请求 | 执行范围 |
|---|---|
| “我手动建好了项目，初始化一下” | 自动修复项目依赖、配置 BeforeBuild 自动刷新，复查后结束。跳过安装、恢复和编译 |
| “安装指定的引用包” | 仅处理用户点名的包或指定的 ZIP。完成后核对引用，默认到此结束 |
| “编译这个解决方案” | 先单独执行一次 Restore Packages，成功后再编译并核对产物。保留模型的 BeforeBuild 自动刷新。缺包时报告，不新增或升级引用 |
| “只检查”或“推演一下” | 修复预览省略 `-Apply`，编译推演指定 `-PlanOnly`。不写工程、不恢复、不编译 |
| “只恢复已引用的包” | 仅执行独立恢复，保留清单和版本 |
| “发布到 Engineering” | 先检查目标和覆盖范围，再按指定包复制并验证。已有同名同版包需要明确的替换授权。覆盖授权不包含备份 |
| “部署到 OP / 发布 OP Solution” | 使用 Update-OpSolution。指定单个 App 用 -App，仅全流程发布用 -Full。两者都要打包、停服、部署、更新数据库、启动并验收 |
| “只重载应用 / 只生成解决方案包” | 单应用使用 Publish-OpApplication 的 Reload 或 BuildPackage，止于指定阶段 |

同时要求多项操作时，先完成请求中的初始化，再处理明确指定的包，最后按需编译。未提安装时直接跳过，不询问要装什么，也不从其他工程、包库或缺失 DLL 猜测包名。原生恢复以 `packages.reference` 的登记项和版本为依据，由 Siemens 解析所需依赖。

以下命令从技能目录执行。将 `SampleLibrary`、`SampleApp` 和 `SampleExtension` 的示例路径替换为目标工作区中的实际路径。初始化只需定位目标 `.sln` 及其项目文件。

## 新建工程后自动修复

[修复脚本](scripts/Repair-OpProjectSetup.ps1) 每次处理一个解决方案，同时检查项目依赖和模型刷新配置。默认只返回计划，查看 `Changes` 和 `Files` 确定影响范围。

```powershell
$root = $codeRoot  # 已核实的工程根目录
$solution = Join-Path $root 'FunctionalBlocks\SampleLibrary\SampleLibrary.sln'
$repair = '.\scripts\Repair-OpProjectSetup.ps1'
$preview = & $repair -Solution $solution
$preview.Changes
$preview.Files
```

用户要求初始化或修复时，确认工程已保存，预览无冲突就继续执行以下命令。仅要求检查、推演或编写脚本时跳过这一步。

```powershell
$result = & $repair -Solution $solution -Apply
$result | Format-List Status, Changes, Backups
$check = & .\scripts\Test-OpProjectSetup.ps1 -Solution $solution -Detailed
$check.Dependencies
$check.Issues
```

- `Preview` 表示有待写入的改动，`-Apply -WhatIf` 同样只预览。`Applied` 表示已写入并通过静态复查。`Unchanged` 表示没有要补的配置，重复运行不会新增备份。VS 已打开工程时按提示重新加载。
- 仅修改缺项所在的 `.sln`、`.umproj` 或 `.pmproj`。保留 UTF-8 或带 BOM 的 UTF-16 编码和原有统一换行。变更前的原文件保存在同目录 `.bak` 文件中，写入或复查失败会尝试回滚。若提示手动恢复，先检查后续编辑，再按提示从备份恢复。备份无需提交。
- 遇到潜在循环、GUID 冲突、条件引用、重复刷新配置或可能覆盖 BeforeBuild 的后续导入时停止，核对 `-Detailed` 返回的 `Blockers`。修复不会运行 MSBuild、安装或恢复包，也不改 `packages.reference`。

### 依赖规则

按下表核对 Library 的直接依赖。左列项目需要等右列项目构建完成。模型项目可能名为 `MSModel`，可通过 `.umproj` 扩展名识别。

| 项目 | 直接依赖 |
|---|---|
| Model | 无 |
| RemoteArtifacts | Model |
| CommandHandler | Model、RemoteArtifacts |
| EventHandler | Model、CommandHandler、RemoteArtifacts |
| Installer | Model、CommandHandler、EventHandler、RemoteArtifacts |

App / EApp 模板将 `.pmproj` 视作 Model。RemoteArtifacts 依赖 Model，CommandHandler、EventHandler、ReadingFunctionHandler 分别依赖 Model 和 RemoteArtifacts。Installer 依赖 Model、RemoteArtifacts、上述 Handler 和 UserInterface。仅 Library 自动补 EventHandler 对 CommandHandler 的依赖。

[只读检查脚本](scripts/Test-OpProjectSetup.ps1) 按路径和 GUID 合并 `.sln` 的 `ProjectDependencies` 与项目文件中的 `ProjectReference`。修复只为已识别且存在的角色补齐 `.sln` 中缺少的直接依赖，不删除已有依赖，不新增 DLL 引用或项目。自定义角色名、实际程序集引用和当前配置的 `Build.0` 需另行核对，特别留意 Model 和 Installer。

### 初始化时配置 BeforeBuild

修复脚本在 Model 的 `.umproj` 或 `.pmproj` 中补齐以下配置。新建目标位于 DSL 导入之后、`</Project>` 之前。已有 BeforeBuild 时保留其中的任务，缺少恢复调用时将它插在任务前面。

```xml
<Import Project="$(SITUnifiedVSToolingPlatformBin)\Siemens.SimaticIt.ReferenceManager.targets" />
<Target Name="BeforeBuild">
  <CallTarget Targets="RestoreSimaticITUAFPackage" />
</Target>
```

配置时先读有效 XML，忽略模板注释。复用现有 Import 和 BeforeBuild，保留原任务，将恢复放在使用包的任务之前。检查条件及后续导入是否覆盖该目标。重跑检查，确认只有一处导入、一个有效目标和一次恢复调用。不要顺带重写 `packages.reference` 或升级版本。

初始化到这里结束。仅初始化时报告依赖修复和刷新配置的结果，不访问包库。该刷新调用随模型构建触发，独立于解决方案编译前的 Restore Packages。

## 按需安装用户指定的引用包

仅在用户明确要求安装时进入本节。没有指定包或出现多个无法确定的候选版本时，先确认包名、版本或 ZIP。对照现有清单，同名同版本已登记就跳过，不重复安装。版本不同时，只有用户明确要求升级才在 Installed 中使用 Update。基础 App ZIP 需先核对 EApp 宿主绑定，切换宿主单独处理。补丁版工程先核对目标版本对新增引用的限制，遇到主版本冲突时列明双方包名和版本，保留原版本。

1. 读取 ZIP 根目录 `Manifest.xml` 的 `projectmanifest/header`，核对 `name`、`version`、`type`。工程站的包库通常是 `%SITUnifiedSystemData%\Engineering\Packages`，默认位于 `%ProgramData%\Siemens\SimaticIT\Unified\Engineering\Packages`。Library 及依赖 ZIP 放 `FunctionalBlocks`，宿主 Project 放 `Projects`。保留 ZIP 原件。仅向获准写入的包库添加文件，同名不同内容应先确认。
2. 用配套 Visual Studio 打开解决方案，双击 **Solution Items → packages.reference**。进入 **Browse**，选中指定包及版本，检查 **Dependencies**。如果需要额外添加用户未指定的引用，先列明并确认范围。点 **Install**，完成后保存并按提示重新加载。安装阶段不额外运行全量恢复。
3. 对照 **Installed**、清单新增项、模型工程引用、处理程序的 `HintPath` 和 Installer 的 `Config/*.References.xml`。核对实际域和项目类型，避免给全部 Handler 添加同一组 DLL。保留用户的其他改动。

`ReferenceResolver.AddReference()` 负责解析、解压并返回 XML。VS 插件的 `ReferenceManagerEditorPane.OnPackageInstalled` 还会通过 DTE 和 DSL 服务写入模型与各子项目。只改清单或解压不足以完成安装。首次安装需要可操作的 Project Studio，会话没有该环境时明确指出待执行的界面步骤。离线仓库参数只影响恢复脚本。

## 每个解决方案编译前单独执行一次 Restore Packages

用户要求编译时运行 `Build-OpSolution.ps1`。脚本对每个选中的解决方案依次执行以下步骤，等上游完成后再处理下游。

1. **只读预检**。运行 `Restore-OpPackages.ps1 -CheckOnly -EngineeringLayout` 核对清单和默认工程包库，检查上游产物。预检不解压，不能算作恢复。源 ZIP 缺失时原生解析器可能删除缓存，因此缺包就停止并报告。
2. **独立恢复**。单独启动一次 MSBuild，对 `Siemens.SimaticIt.ReferenceManager.targets` 执行 `/t:RestoreSimaticITUAFPackage`，传入当前解决方案目录和 `packages.reference`。无论模型是否已配置 BeforeBuild 都执行此步。等待恢复进程结束，退出码非零立即停止，不启动解决方案编译。
3. **解决方案编译**。另起 MSBuild 进程对 `.sln` 执行 `Build` 或 `Rebuild`。模型参与构建时，已配置的 BeforeBuild 仍会自动刷新。保留这个调用，不用它抵消步骤 2。

先核对目标 Project Studio 的恢复任务与模型 `BeforeBuild` 配置。随附脚本调用 Siemens 的 `RestorePackages` 构建任务，不操作 VS 界面。每个解决方案编译前独立恢复一次。若模型 `BeforeBuild` 也触发恢复，构建期间还可能再次检查或刷新缓存。

用 `-PlanOnly` 分开核对 `RestoreMode`（`Standalone` 表示独立恢复）和 `BeforeBuildRefresh`（模型是否配置刷新）。出现 `Review` 时先处理 `RestoreProblems`。`RestoreArguments` 和 `Arguments` 分别是恢复与编译参数。用日志和 `RestoreExitCode` 核对恢复结果，另行报告编译退出码。

### 仅恢复已有包或使用离线包库

以下 PowerShell 脚本按清单提取 ZIP，适合单独补齐缓存或使用离线包库。编译流程中已包含独立的原生恢复，无需额外运行本例。使用 Windows PowerShell 5.1 或更新版本。自定义包源时，在两条恢复命令上都追加 `-Repository $offlineRepository`，并替换为实际包库路径。省略时查工程站默认包库。

```powershell
$root = $codeRoot  # 已核实的工程根目录
$solution = Join-Path $root 'ExtensionProjects\SampleExtension\SampleExtension.sln'
powershell.exe -NoProfile -File .\scripts\Restore-OpPackages.ps1 -Solution $solution -CheckOnly
if ($LASTEXITCODE -ne 0) { throw 'Package preflight failed' }
powershell.exe -NoProfile -File .\scripts\Restore-OpPackages.ps1 -Solution $solution
if ($LASTEXITCODE -ne 0) { throw 'Restore failed' }
```

- [恢复脚本](scripts/Restore-OpPackages.ps1) 接受 `.sln`、目录或 `packages.reference`。自定义源可指向带分类子目录的根目录或平铺 ZIP 目录。用 `-EngineeringLayout` 限定分类目录。预检核对清单所列 ZIP 的名称、版本、类型。缺包时报告完整文件名和查找目录。
- 恢复会补齐 `SimaticITPackages\<全名>_<版本>`，宿主 App 放在其 `Apps` 子目录。脚本按清单逐项处理，清单外依赖需回到 Reference Manager 解析。遇到本地差异先保护现有文件，用户同意覆盖并备份后才用 `-Overwrite`。中断后可重跑。
- 核验时从每个模型和 Handler 项目所在目录解析指向 `SimaticITPackages` 的相对 `HintPath`。报告缺失路径。预检成功只说明源包清单匹配。

## VS 批量编译与验收

先按目标 Opcenter 版本核对工程站的 Project Studio、Visual Studio、MSBuild、.NET Framework Developer Pack 和 Siemens targets。下例的 `$vsVersion` 取已核实的 VS 年份。脚本支持 `2017` 和 `2022`，默认值仅用于兼容既有调用。其他工具链需先适配脚本并回归。

按清单中的包全名和版本确定依赖顺序，将上游解决方案排在使用它的下游解决方案之前。下例假设 App 引用 Library，EApp 扩展该 App。只列出本次要处理的解决方案。批量传参用 PowerShell 调用运算符 `&`。单工程可直接传 `-Solution $solution`。

```powershell
$root = $codeRoot  # 已核实的工程根目录
$solutions = @(
    (Join-Path $root 'FunctionalBlocks\SampleLibrary\SampleLibrary.sln')
    (Join-Path $root 'Projects\SampleApp\SampleApp.sln')
    (Join-Path $root 'ExtensionProjects\SampleExtension\SampleExtension.sln')
)
$build = '.\scripts\Build-OpSolution.ps1'
$plan = & $build -Solution $solutions -VSVersion $vsVersion -PlanOnly
$plan | Format-Table Step, Tag, Upstream, RestoreMode, BeforeBuildRefresh, RestoreProblems -AutoSize
$plan | ForEach-Object { $_.ExternalPackages } | Sort-Object -Unique
```

- [编译脚本](scripts/Build-OpSolution.ps1) 默认 VS 2017、`Rebuild`、`Debug`、`Any CPU`。按需指定 `-VSVersion 2022`、`-Target Build` 或 `-Configuration Release`。按 `-MSBuildPath`、环境变量 `msbuild`、`vswhere` 顺序找配套工具。解决方案按传入顺序串行，单个解决方案内用 `/m`。`-Include`、`-Exclude` 按解决方案文件名去扩展名匹配，忽略大小写，Include 优先。筛选不会自动带入上游。
- `-PlanOnly` 仅读取工程和清单。`Upstream` 为本批次的生产者，`ExternalPackages` 需从库中取得。发现顺序反转或同名版本冲突即停止。`-CheckOnly` 进一步检查工具链和当前包库，不会生成上游 ZIP。实际构建时每个解决方案开工前单独检查原生恢复所需的包。缺少依赖边等静态问题会警告，先核实再执行。
- 单独编译用 `& $build -Solution $solution`。默认关闭 AutoDeployPackage 和 RunDebugRegistry。只给指定包写入权限时使用 -PublishTags。仅在全部所选工程都要复制时使用 -PublishToEngineering。已存在的同版包默认阻断，获准覆盖后加 -AllowReplace 。仅在用户还明确要求备份本次覆盖的全部旧 ZIP 时追加 -BackupPackage 并核验备份路径和哈希。脚本验证每个发布目标的 Manifest、SHA-256 与 Rebuild 时间，再允许下游恢复。自定义 OutputPath、属性表达式、多包及扩展包的实际目录需核对。
- 任一编译失败即停，报告 Tag、耗时、退出码、首个错误和未执行项。核对 Installer `.iproj` 的 `OutputPath`、`FunctionalBlockPrefix`、`FunctionalBlockName`、`FunctionalBlockVersion`，确认 `<前缀>.<名称>V<版本>.zip` 的 Manifest、时间或哈希。区分本次新生成、增量沿用、缺失。分别说明安装、恢复、编译、包库更新的实际结果。

[编译脚本](scripts/Build-OpSolution.ps1) 只负责构建和按范围复制。完整部署从上文的 Update-OpSolution 进入，它会统一调用编译脚本。每个选中工程只构建一次。
