---
name: opcenter-packages-build
description: 用于 Siemens Opcenter EX FN/PR（OP2307）Project Studio 手动建项后的初始化、按需安装引用包和 VS / MSBuild 编译。初始化只修复项目依赖并配置 BeforeBuild 自动刷新。仅安装用户指定的包。每个解决方案编译前单独执行一次 Restore Packages，保留模型的 BeforeBuild 刷新。支持 FunctionalBlock.Library、App、EApp。
---

# OP 手动建项后的初始化与编译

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

同时要求多项操作时，先完成请求中的初始化，再处理明确指定的包，最后按需编译。未提安装时直接跳过，不询问要装什么，也不从其他工程、包库或缺失 DLL 猜测包名。原生恢复以 `packages.reference` 的登记项和版本为依据，由 Siemens 解析所需依赖。

以下命令从技能目录执行。将 `SampleLibrary`、`SampleApp` 和 `SampleExtension` 的示例路径替换为目标工作区中的实际路径。初始化只需定位目标 `.sln` 及其项目文件。

## 新建工程后自动修复

[修复脚本](scripts/Repair-OpProjectSetup.ps1) 每次处理一个解决方案，同时检查项目依赖和模型刷新配置。默认只返回计划，查看 `Changes` 和 `Files` 确定影响范围。

```powershell
$root = 'C:\Example\OP'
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

仅在用户明确要求安装时进入本节。没有指定包或出现多个无法确定的候选版本时，先确认包名、版本或 ZIP。对照现有清单，同名同版本已登记就跳过，不重复安装。版本不同时，只有用户明确要求升级才在 Installed 中使用 Update。基础 App ZIP 需先核对 EApp 宿主绑定，切换宿主单独处理。OP2307.0001 的补丁版工程新增引用受限，遇到主版本冲突时列明双方包名和版本，保留原版本。

1. 读取 ZIP 根目录 `Manifest.xml` 的 `projectmanifest/header`，核对 `name`、`version`、`type`。工程站的包库通常是 `%SITUnifiedSystemData%\Engineering\Packages`，默认位于 `%ProgramData%\Siemens\SimaticIT\Unified\Engineering\Packages`。Library 及依赖 ZIP 放 `FunctionalBlocks`，宿主 Project 放 `Projects`。保留 ZIP 原件。仅向获准写入的包库添加文件，同名不同内容应先确认。
2. 用配套 Visual Studio 打开解决方案，双击 **Solution Items → packages.reference**。进入 **Browse**，选中指定包及版本，检查 **Dependencies**。如果需要额外添加用户未指定的引用，先列明并确认范围。点 **Install**，完成后保存并按提示重新加载。安装阶段不额外运行全量恢复。
3. 对照 **Installed**、清单新增项、模型工程引用、处理程序的 `HintPath` 和 Installer 的 `Config/*.References.xml`。核对实际域和项目类型，避免给全部 Handler 添加同一组 DLL。保留用户的其他改动。

`ReferenceResolver.AddReference()` 负责解析、解压并返回 XML。VS 插件的 `ReferenceManagerEditorPane.OnPackageInstalled` 还会通过 DTE 和 DSL 服务写入模型与各子项目。只改清单或解压不足以完成安装。首次安装需要可操作的 Project Studio，会话没有该环境时明确指出待执行的界面步骤。离线仓库参数只影响恢复脚本。

## 每个解决方案编译前单独执行一次 Restore Packages

用户要求编译时运行 `Build-OpSolution.ps1`。脚本对每个选中的解决方案依次执行以下步骤，等上游完成后再处理下游。

1. **只读预检**。运行 `Restore-OpPackages.ps1 -CheckOnly -EngineeringLayout` 核对清单和默认工程包库，检查上游产物。预检不解压，不能算作恢复。源 ZIP 缺失时原生解析器可能删除缓存，因此缺包就停止并报告。
2. **独立恢复**。单独启动一次 MSBuild，对 `Siemens.SimaticIt.ReferenceManager.targets` 执行 `/t:RestoreSimaticITUAFPackage`，传入当前解决方案目录和 `packages.reference`。无论模型是否已配置 BeforeBuild 都执行此步。等待恢复进程结束，退出码非零立即停止，不启动解决方案编译。
3. **解决方案编译**。另起 MSBuild 进程对 `.sln` 执行 `Build` 或 `Rebuild`。模型参与构建时，已配置的 BeforeBuild 仍会自动刷新。保留这个调用，不用它抵消步骤 2。

OP2307 的 VS 菜单 Restore Packages 通过 `OnRestore` 调用 `ReferenceResolver.RestorePackages()`，随后重载解决方案。命令行使用 Siemens 的 `RestorePackages` 构建任务，调用同一恢复方法，不操作 VS 界面。模型 BeforeBuild 也能触发这个任务。因此“一次”指每个解决方案编译前的一次独立调用，构建期间还可能再次检查或刷新缓存。

用 `-PlanOnly` 分开核对 `RestoreMode`（`Standalone` 表示独立恢复）和 `BeforeBuildRefresh`（模型是否配置刷新）。出现 `Review` 时先处理 `RestoreProblems`。`RestoreArguments` 和 `Arguments` 分别是恢复与编译参数。用日志和 `RestoreExitCode` 核对恢复结果，另行报告编译退出码。

### 仅恢复已有包或使用离线包库

以下 PowerShell 脚本按清单提取 ZIP，适合单独补齐缓存或使用离线包库。编译流程中已包含独立的原生恢复，无需额外运行本例。使用 Windows PowerShell 5.1 或更新版本。自定义包源时，在两条恢复命令上都追加 `-Repository 'C:\Example\OfflinePackages'`，并替换为实际包库路径。省略时查工程站默认包库。

```powershell
$root = 'C:\Example\OP'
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

默认按 OP 版本选择工具链。2407 之前用 VS 2017，2407 起用 VS 2022。OP2307.0001 使用 VS 2017 15.9、.NET Framework 4.7.2 Developer Pack 和 Project Studio。其他版本要核对工程站配套工具和 targets。

按清单中的包全名和版本确定依赖顺序，将上游解决方案排在使用它的下游解决方案之前。下例假设 App 引用 Library，EApp 扩展该 App。只列出本次要处理的解决方案。批量传参用 PowerShell 调用运算符 `&`。单工程可直接传 `-Solution $solution`。

```powershell
$root = 'C:\Example\OP'
$solutions = @(
    (Join-Path $root 'FunctionalBlocks\SampleLibrary\SampleLibrary.sln')
    (Join-Path $root 'Projects\SampleApp\SampleApp.sln')
    (Join-Path $root 'ExtensionProjects\SampleExtension\SampleExtension.sln')
)
$build = '.\scripts\Build-OpSolution.ps1'
$plan = & $build -Solution $solutions -VSVersion 2017 -PlanOnly
$plan | Format-Table Step, Tag, Upstream, RestoreMode, BeforeBuildRefresh, RestoreProblems -AutoSize
$plan | ForEach-Object { $_.ExternalPackages } | Sort-Object -Unique
```

- [编译脚本](scripts/Build-OpSolution.ps1) 默认 VS 2017、`Rebuild`、`Debug`、`Any CPU`。按需指定 `-VSVersion 2022`、`-Target Build` 或 `-Configuration Release`。按 `-MSBuildPath`、环境变量 `msbuild`、`vswhere` 顺序找配套工具。解决方案按传入顺序串行，单个解决方案内用 `/m`。`-Include`、`-Exclude` 按解决方案文件名去扩展名匹配，忽略大小写，Include 优先。筛选不会自动带入上游。
- `-PlanOnly` 仅读取工程和清单。`Upstream` 为本批次的生产者，`ExternalPackages` 需从库中取得。发现顺序反转或同名版本冲突即停止。`-CheckOnly` 进一步检查工具链和当前包库，不会生成上游 ZIP。实际构建时每个解决方案开工前单独检查原生恢复所需的包。缺少依赖边等静态问题会警告，先核实再执行。
- 单独编译用 `& $build -Solution $solution`。默认关闭 `AutoDeployPackage` 和 `RunDebugRegistry`。用户明确允许写入 Engineering 后，先核对目标及可能覆盖的同名包，再用 `& $build -Solution $solutions -PublishToEngineering`，这会为所选工程传入 `AutoDeployPackage=true`。需要保护旧包时先备份。下游开始前核对上游 Installer 产物与库内 ZIP 哈希，Rebuild 时还核对文件时间。若库内仍是旧版或输出目录无法推断，停止并报告。自定义 OutputPath 和属性表达式需单独核对。
- 任一编译失败即停，报告 Tag、耗时、退出码、首个错误和未执行项。核对 Installer `.iproj` 的 `OutputPath`、`FunctionalBlockPrefix`、`FunctionalBlockName`、`FunctionalBlockVersion`，确认 `<前缀>.<名称>V<版本>.zip` 的 Manifest、时间或哈希。区分本次新生成、增量沿用、缺失。分别说明安装、恢复、编译、包库更新的实际结果。

服务端应用刷新属于部署操作。Projects 使用 `reloadapp`，ExtensionProjects 使用 `reloadextensionapp`，均需指定应用全名。部署流程还可能涉及生成解决方案包、停服、部署、更新数据库和启动服务。编译脚本不调用这些命令。只有用户明确要求部署时才另行核对环境、应用全名、任务范围和恢复方案。
