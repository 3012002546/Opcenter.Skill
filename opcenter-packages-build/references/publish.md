# 复制开关与 OP 发布验收

从技能根目录执行。示例使用已核实的解决方案路径变量 $library、$app，平台工具在安装有 OP 的目标机上运行。检查和构建脚本支持 Windows PowerShell 5.1。

## 本机执行与站点配置

新增正式页面前先读[UI 模块关联、数据库异常与授权复查](ui-release.md)。可选的 `uiModules` 与 `solutions` 同级。升级时同步 [UiModules.ps1](../scripts/UiModules.ps1) 与站点、更新、预检、复查脚本，保留站点自身配置。运行 `Test-OpSolutionUpdate.ps1` 可离线验证单 App 范围、模块补登、已关联跳过、菜单异常阻断和部署后仅复查。

默认在装有 OP 管理工具的本机执行。打开本 Skill 的 `scripts` 目录，保留同目录依赖，直接运行 PowerShell 命令，无需网络登录或复制脚本到另一台机器。站点配置保存在仓库和 Skill 目录外，升级脚本时保留配置。

- 参照 [solution.example.json](../assets/solution.example.json) 填写 machine、activeSolution、root、solutions。配置路径优先使用 -Profile，其次读取 OP_SOLUTION_PROFILE，最后读取当前用户的 `%LOCALAPPDATA%\OpcenterSkills\solution.json`。-Root 可覆盖 root，配置内相对 root 按配置文件目录解析。旧的显式 -Profile 和 -Root 仍然有效。
- 每个站点独立配置。不得保存账号、密码、凭据、覆盖或备份授权。站点配置不确定时先核实目标。一次发布使用同一配置，执行前和验收时核对配置哈希。
- 可按现场证据添加下列可选字段。复制字段时替换所有示例值。无对应依据就省略，并在验收中明确哪些尚未检查。

```json
{
  "services": ["SampleWindowsService"],
  "engineeringDatabase": "SampleEngineering",
  "healthUrl": "https://example.invalid/health",
  "columns": [
    {"database":"SampleRuntime","schema":"dbo","table":"SampleTable","column":"SampleColumn"}
  ]
}
```

- services 使用 Windows 服务名，仅列预期在发布前和启动后都运行的服务。engineeringDatabase 仅适用于已确认具备 ProjectDefinition、SolutionDefinition 对应结构的本机 SQL Server 默认实例，使用 Windows 集成认证。普通应用按当前 Solution、完整包名及版本验证唯一注册。未配置或扩展应用列入 RegistrationPending，需另行核实。columns 使用部署后物理表名和列名，检查列存在性，不推断类型或业务语义。只配置本站点持续适用的检查。
- healthUrl 使用可信的 HTTPS 或本机回环 HTTP 只读地址，禁止凭据和查询串，限制 20 秒，不跟随重定向。仅 2xx 通过。需要登录的 OData 另用授权会话验证，不把 401 当作成功。

```powershell
# 当前 PowerShell 位于本机 scripts 目录。应用名取 .sln 文件名（去掉扩展名）。
$appName = '<应用名>'  # 替换成已核实的名称
# 先预览，检查实际范围。
.\Update-OpSolution.ps1 -App $appName                    # 预览，无 OP 调用
```

下列命令分别用于环境检查、单应用部署、复查和多应用部署。按请求选择一条，部署前核对影响范围。多应用使用已确认的名称数组 `$appNames`。

```powershell
.\Test-OpEnvironment.ps1 -App $appName                  # 仅读取环境和注册信息
.\Update-OpSolution.ps1 -App $appName -Apply             # 已明确要求部署
.\Test-OpDeployment.ps1 -App $appName                   # 单独复查，不重新发布
.\Update-OpSolution.ps1 -Include $appNames -Apply         # 多个应用使用字符串数组，共用一次停服和启动
```

同一组脚本可以处理不同名称的应用。新工程在站点配置的 solutions 追加一次实际相对路径，先核实已在 OP 注册，之后只传参数。精确匹配忽略大小写，不按前缀或通配符选择，缺失或重名时停止。重复发布时不把应用名固化到脚本中。

本机预览也可能输出主机、Solution、应用清单和路径。分享排查材料前仅摘录必需的阶段、退出码和已脱敏的错误。不要提交站点文件、终端全文或含连接信息的截图。

## 可选的 SSH 入口

仅当用户指定远程执行时使用。先确认远端 Windows 管理机已有完整脚本目录、站点配置和配套工具。SSH 别名由调用端在仓库外维护，认证交给 SSH 客户端。首次使用或脚本变化时再核对文件与哈希。路径和环境变量按远端登录用户解析。已登录目标机时直接执行上方本机步骤。

以下示例从调用端预览一个应用，假设脚本位于远端登录目录下的 `OpcenterSkills\scripts`。替换两个占位符。复杂名称或多个应用请登录目标机后直接用 PowerShell 参数绑定。

```powershell
$sshAlias = '<SSH别名>'
$appName = '<应用名>'
if ($sshAlias -cnotmatch '\A[A-Za-z0-9_][A-Za-z0-9_.-]*\z') { throw 'Invalid SSH alias' }
if ($appName -cnotmatch '\A[A-Za-z0-9_][A-Za-z0-9_.-]*\z') { throw 'Invalid SSH app tag' }
ssh $sshAlias powershell.exe -NoProfile -NonInteractive -File .\OpcenterSkills\scripts\Update-OpSolution.ps1 -App $appName
if ($LASTEXITCODE -ne 0) { throw "SSH preview failed ($LASTEXITCODE)" }
```

明确要求部署时才加 `-Apply`，已授权同版覆盖时另加 `-AllowReplace`。核对退出码和执行结果。断线或超时后先在目标主机复查状态，禁止盲目重发。

## 执行与复查

发布入口已串联[环境预检](../scripts/Test-OpEnvironment.ps1)、[编译](../scripts/Build-OpSolution.ps1)和[部署复查](../scripts/Test-OpDeployment.ps1)。简单查询在选定的执行环境直接运行，不为每项检查生成或上传包装脚本。仅当工具必须接收脚本文件时，在执行端加载 [OpSite.ps1](../scripts/OpSite.ps1)，以受信任的脚本块调用 `Invoke-OpTemporaryScript -Body { ... }`。使用唯一临时文件并在 finally 中只清理该文件。不得批量删除历史文件、工程文件或日志。进程强制终止时核对本次确切路径后再处理。

## 项目与构建

```powershell
$a = & ./scripts/Test-OpProjectSetup.ps1 -Solution $library -Configuration Debug -Platform 'Any CPU' -Detailed
$a.CopyToEngineering
& ./scripts/Repair-OpProjectSetup.ps1 -Solution $library -EngineeringCopy Enable
# 仅明确要求持久勾选时，在预览通过后给上一条命令加 -Apply
$opts = @{Solution=@($library,$app); PublishTags=@([IO.Path]::GetFileNameWithoutExtension($library))}
& ./scripts/Build-OpSolution.ps1 @opts -PlanOnly
```

- Stored 是项目文件中可识别的布尔值或 Missing、Unknown。存在导入时静态扫描不能证明最终求值。对可信工程，可在新的 VS 开发者 PowerShell 进程向检查脚本传入同一版本的 -MSBuildBin 指向 MSBuild.exe 所在目录，检查 Evaluated。遇到条件重叠、表达式、多个 Installer 或工具链不匹配，先定位生效属性，不全局替换。Repair 只直接处理单一无条件值或可明确插入的属性组。
- 先看 ExpectedZip、EngineeringZip、TargetExists、WouldReplace、BackupRequested、Arguments。确认所选 Installer 在该配置参与构建。已有同版时记录旧包哈希并确认覆盖授权，给构建参数加 AllowReplace。移除 -PlanOnly 才会执行。库目录依次为 FunctionalBlocks、Projects、ExtensionProjects。若站点实际布局不同，先校正，不能猜测路径。
- 对每个生产者记录 RestoreExitCode、ExitCode、Zip、SHA256、Backup 和 EngineeringVerified。若原生复制或构建失败，检查实际目标、哈希和日志，停止下游。恢复包后重新验证下游 SimaticITPackages 中对应的模型及 Handler 与包内同名文件一致。普通编译不证明库已更新。

## 部署到 OP 的标准流程

### 备份由用户决定

- 默认不创建任何发布备份，不要求恢复点，不例行询问。全流程发布只扩大选包范围。包含模型变更或 updatedb 也不触发备份。禁止自行调用 backupsolution、SQL 备份、快照、定时任务或带自动备份的包装脚本。不得自行清理已有备份。
- 只有用户明确要求本次完整备份时，才核对目标和范围，按站点流程在变更前备份并验证旧包、活动 Solution 和相关数据库。若只要求某一项，仅处理该项。备份失败时停止并报告。记录实际路径和校验结果，不能用旧授权或配置中的 rollback 作为新授权。
- -AllowReplace 只授权同版覆盖。-BackupPackage 仅备份将覆盖的旧 ZIP，适用于此次选中且启用发布的所有包，必须另有覆盖授权。仅要求部分 ZIP 时，按指定清单单独处理，不得将此开关用于整个批次。未要求时 BackupRequested 为 false，Backup 为空。此开关不备份 Solution 或数据库。

### 独立备份入口

只有本次明确要求备份时才调用 [Backup-OpSolution.ps1](../scripts/Backup-OpSolution.ps1)。不指定对象会拒绝执行。以下命令只预览，把示例换成本次确认的实际清单，核对后加 -Apply 才会写入。三类参数可单独使用。-Full 仅用于发布，不触发此脚本。

```powershell
.\scripts\Backup-OpSolution.ps1 -PackageTag $appNames -Solution -Database $databases
```

PackageTag 对应清单内的工程 Tag。备份前验证 Engineering 已有包的 Manifest，副本在原文件旁并校验 SHA-256。Solution 使用 backupsolution，核对 Engineering 中生成的 Solution ZIP 可读并记录哈希。Database 必须显式列出本机 SQL Server 默认实例的业务库，使用 Windows 集成认证与实例默认备份目录，逐库执行 COPY_ONLY、CHECKSUM、COMPRESSION 和 RESTORE VERIFYONLY。先确认目标、空间、版本支持及权限，远端或命名实例另按现场流程处理。校验不能替代实际恢复演练。报告每项路径和验证结果，不自动清理已有备份。已通过此入口备份旧包的同一次发布不要重复加 -BackupPackage。

**通用规则：** [Solution 清单](../assets/solution.example.json) 用四个虚构的相对路径演示库、两个应用和扩展的顺序。复制后用当前目标的实际工程替换整个 solutions 数组，按依赖排序。只读预览和执行都使用这个新配置。首个失败处停止。

**包名核对。** Tag 取自解决方案文件名，供 -App 或 -Include 选中工程。读取对应 Installer 的 .iproj，以 FunctionalBlockPrefix、点号和 FunctionalBlockName 组成完整包名，另取 FunctionalBlockType 与 FunctionalBlockVersion。示例中 SampleApp.sln 对应 Example.Manufacturing.CatalogUI，版本 01.00.00。核对 Engineering 中 Projects/Example.Manufacturing.CatalogUIV01.00.00.zip 的 Manifest.xml 与哈希，reloadapp 的 -app-name 仅传 Example.Manufacturing.CatalogUI。不得由 Tag、目录名或 ZIP 名猜前缀。

### 确定本次范围

- “部署到 OP”按完整流程处理，包含当前 Solution 停服和 updatedb。先说明实际影响，核对管理机、当前活动 Solution、已注册应用、维护时段、服务初始状态。已明确的范围沿用，不逐步重新询问。未确认目标、禁止停服或禁止更新数据库时，不得把完整流程改为部分发布后声称成功。
- 在目标 OP 管理机的 PowerShell 中执行，路径、工具和环境均以执行主机为准。核实 SITUnifiedVSToolingPlatformBin、SITUnifiedSystemData 及管理工具版本，确认管理工具当前连接的 Solution 与 activeSolution 相同。-Apply 在构建前通过 getsolutioninfo 核实实际活动 Solution，不自动切换，无法识别时停止。当前整套发布命令没有 hostname 和 plant 参数，Include 不能缩小实际停服范围。
- 先判定发布对象。单个 App 发布用 -App 加精确的解决方案 Tag，只刷新该 App，然后继续执行第 4 至第 8 阶段。应用已注册且依赖版本未改时，不重新发布其他 Library 或 App。只有明确要求“全流程发布”或全部包时才用 -Full。单独说“部署到 OP”沿用当前任务的明确对象，无法确定时只补问发布范围。
- 明确涉及多个工程时，通过 packages.reference 核对依赖后按 -Include 列出变更的 Library 和相关 App 或扩展。没有匹配消费方、跨版本引用、工程缺项或应用尚未注册时先处理缺口。清单内的路径相对于 -Root，包标识从各自 Installer 读取。
- 如没有现成配置，由执行者复制示例至工程外并填入 machine、activeSolution、root、solutions。scope 固定 CurrentSolution。已有同名同版包沿用本次授权，允许覆盖时传 -AllowReplace。旧配置的 rollback 仅为可选备注。禁止将凭据写入配置。样例不包含部署目标或真实备份。

### 编译和发布只执行一轮

```powershell
# 从 Skill 根目录运行。$codeRoot 为代码根目录，$siteProfile 为本次已核实的配置路径。
$update = './scripts/Update-OpSolution.ps1'
$options = @{
    Root = $codeRoot
    Profile = $siteProfile
    App = $appName
    VSVersion = $vsVersion  # 已核对的工程站 VS 年份
}
$plan = & $update @options
$plan.Packages | Format-Table Step,Tag,Upstream,PackageKind,PackageName,PackageVersion,WouldReplace
$plan.Packages | ForEach-Object { $_.CopyToEngineering; $_.Issues; $_.RestoreProblems }
$plan.Blockers
$plan.Steps | Format-Table Sequence,Tag,Tool,Arguments -AutoSize
# 本次允许同版覆盖时设置 $options.AllowReplace = $true 并重新预览。

# 仅在用户明确要求同时备份所覆盖的旧 ZIP 时设置 $options.BackupPackage = $true 并重新预览。
# 明确要求部署、实际目标已核实、预检通过时继续执行
& $update @options -Apply
```

[Update-OpSolution.ps1](../scripts/Update-OpSolution.ps1) 默认只返回计划，不生成 ZIP、不调用 OP。App、Include、Full 三选一，缺省或空选择会中止。按解决方案文件名去扩展名匹配，忽略大小写，保持清单顺序。多工程时把上例 App 一行换成 `Include = $appNames`。只有全流程时换成 `Full = $true`。Include 优先于 Exclude。禁止发布当前目标清单中不存在的工程，或发现缺项后自动跳过。筛选只影响选包和 reload，后面的五步不变。-WhatIf 在静态检查通过后停止，不访问 OP。需要只读检查实际环境时运行 Test-OpEnvironment.ps1。

| 阶段 | 调用与验收 |
| --- | --- |
| 1. 按依赖构建 | FunctionalBlocks → Projects → ExtensionProjects。复用 Build-OpSolution，独立 Restore 后执行 MSBuild Rebuild，默认 Debug、Any CPU、/m。VS 版本见主文。仅为本次选中的包启用复制，不持久改动勾选。逐包核验 Manifest、版本、SHA-256、构建时间。 |
| 2. 刷新扩展 | SITUASolutionConf.exe -command reloadextensionapp -app-name="扩展完整包名"。仅按清单顺序刷新已选扩展。 |
| 3. 刷新应用 | SITUASolutionConf.exe -command reloadapp -app-name="应用完整包名"。仅按清单顺序刷新已选应用。 |
| 3a. 按需关联 UI | 仅对匹配的 uiModules 逐项核对。缺少时按目标工厂、UI 短名和单个完整模块名运行 adduimodules，确认原模块保留和入口可见。 |
| 4. 生成 Solution 包 | SITUASolutionConf.exe -command buildsolutionpackage。全部应用刷新成功后只执行一次。 |
| 5. 停服 | SITUASolutionAdmin.exe -command stop -timeout="3600" |
| 6. 部署 | SITUASolutionAdmin.exe -command deploy -timeout="3600" |
| 7. 更新数据库 | SITUASolutionAdmin.exe -command updatedb -timeout="3600" |
| 8. 启动 | SITUASolutionAdmin.exe -command start -timeout="3600" |

仅当本轮已经完成构建并复制、没有新代码改动且包可追溯时，配置 engineeringHashes 对象，用每个选中工程的 Tag 映射到已记录的构建 SHA-256。给预览和执行同时加 -UseEngineering，跳过第一阶段。不能把当前库里的未知包自行算哈希后当作已验证版本。此模式仍要求工程定义用于核对身份和依赖，不能与 -AllowReplace 合用。

### 失败处置与上线验收

**通用规则：** Conf 和 Admin 仅接受退出码 0。非零即停，记录原始输出，依据目标机对应版本的工具帮助解释。发布前核对工具路径。

**通用规则：** 每步等待退出，收集阶段、应用、耗时、退出码、首个错误及未执行项。重载或打包失败时先核对已经生效的修改。停服及后续步骤失败时先查各主机及数据库实际状态，防止猜测性重跑、直接启动或只回退 ZIP。超时按结果未知处理。不自动恢复，获授权后按实际可用的恢复方案处理。最终分别列出编译、Engineering、重载、打包、stop、deploy、updatedb、start、线上检查结果。启动后仅执行一次只读检查。已配置项通过会返回 Verification.ConfiguredChecks=Passed 和实测明细，RuntimeVerification 仍为 Pending。验收失败返回 Applied=true、RuntimeVerification=Failed 并抛错，说明已部署。此时只用 Test-OpDeployment.ps1 复查。核对各主机运行状态、应用版本、服务健康和授权范围内的业务入口。对 CRUD 页面验证菜单、OData 元数据与查询，写入测试仅在允许的测试范围内执行。

## 明确限定的单应用操作

以下入口保留给用户指定的单应用刷新、生成包或明确限定主机与工厂的旧流程。不要将它用于通常的“部署到 OP”，也不要在完整流程后追加执行。

[配置样例](../assets/release.example.json) 仅用于计划。复制到工程外，换成已核对的 OP 管理机、包名、版本、真实 SHA-256和环境。仅支持已注册的 App。新注册应用、纯 Library 发布、跨版本升级、全环境操作按站点流程另行处理。

```powershell
$plan = & ./scripts/Publish-OpApplication.ps1 -Profile ./assets/release.example.json
$plan.Steps | Format-List
# 已授权且完成下述预检后，使用真实配置
# & ./scripts/Publish-OpApplication.ps1 -Profile $approvedProfile -Apply
```

| scope | 执行顺序 |
| --- | --- |
| Reload | 从平台 bin 运行 SITUASolutionConf，Project 使用 reloadapp，ExtendedProject 使用 reloadextensionapp |
| BuildPackage | Reload 后 buildsolutionpackage，会影响当前解决方案的打包内容 |
| Deploy | BuildPackage 后由 SITUASolutionAdmin 在单一主机和工厂依次 stop、deploy、可选 updatedb、start |

- 用本机两个工具的 --help、当前活动解决方案及站点运行手册验证名称、目标、参数和顺序。核对 `reloadextensionapp` 的应用名参数。只有实际确认该版本接受 --app-name 后才允许将 extensionAppNameVerified 设为 true。发布前核实已加载的依赖版本、维护窗口和服务初始状态。仅当应用原本运行、可接受中断、允许各项操作且站点顺序一致时才选 Deploy。命令行不得包含凭据。
- 无 -Apply 只返回计划。-Apply 先查机器、平台路径、工具、包清单和哈希。任何阶段失败立即停止，保留已执行步骤和退出码，查明服务状态，不自动恢复。尤其在数据库更新失败后避免盲目启动和重放。
- 最终分别报告 Engineering、重载、解决方案包、部署、数据库、启动与线上验证。CLI 成功仍标记 RuntimeVerification=Pending。以实际应用版本、服务健康、授权账号读取 $metadata、实体 GET、页面菜单和授权范围内的业务验收为准。

## 离线回归

在 Skill 根目录运行 `& ./scripts/Test-OpBuildWorkflow.ps1`。默认在临时目录生成最小工程，验证修复预览、复制开关、重复执行、按包覆盖、同版保护、覆盖默认不备份、显式 ZIP 备份校验和发布计划。可选 -Solution 指定目标工程以复制定义做额外检查。

运行 `& ./scripts/Test-OpSolutionUpdate.ps1`。脚本根据内置示例创建临时解决方案、Installer、引用和模拟 ZIP，使用真实的计划解析器，模拟编译及 OP 进程。检查包名与 Tag 不同、无恢复点配置、单应用和全量默认不备份、显式备份参数传递、刷新顺序、公共步骤仅执行一次、失败即停、哈希变化和工作目录恢复。另外覆盖相近名称的四个应用逐个选择、显式子集只做一次公共步骤、简化入口、实际 Solution 不符、服务与注册异常、HTTP 401、缺列、只复查不重发、独立备份的显式范围，以及临时脚本成功与异常清理。两个测试隔离在临时目录，清理本次测试文件，不访问真实 OP、SQL 或 HTTP。实际部署仍需在目标环境核实工具、已注册包与权限。
