# 正式 UI 关联和异常恢复

## 登记新增模块

**通用规则：** 先区分调试项目和正式 UI 应用。工程、ZIP 和 reloadapp 都不能单独证明用户能看到菜单。新建入口要核对用户指定的应用、目标工厂、目标 UI、模块全名和可见的列表 Screen。目标不明确时先核实，禁止按前缀、全部模块或相近名称推断。

**设计建议：** 对符合下述 OP 2307 标准目录的普通 App，在站点配置增加以下可选内容。示例值全部替换为本次确认的值，站点文件留在交付包之外。

```json
{
  "uiModules": [
    {
      "tag": "SampleApp",
      "plant": "DemoPlant",
      "uiApp": "Desk",
      "module": "Demo.Catalog.Entries",
      "screen": "home.Demo_Catalog_Entries_GroupList"
    }
  ]
}
```

- `tag` 是解决方案文件去掉扩展名后的标签，`uiApp` 传短名。工具会补 Solution 前缀。模块全名取自安装包内 `ui/modules/<module>.json` 的 name，screen 与该文件的 states[].id 完全一致。每个工厂、UI 应用、模块组合只登记一次。只登记可见入口，隐藏详情从列表跳转验收。
- [固定发布入口](../scripts/Update-OpSolution.ps1)预览输出 UiTargets 和带 IfMissing 的条件步骤。仅当所选 App 命中时生效。没有配置关联时不能宣称菜单已验证。扩展应用、自定义目录、多级菜单或不要求菜单的模块需按其实际工程验证，不能套用本例。
- [环境预检](../scripts/Test-OpEnvironment.ps1)按当前 Solution 及其版本前两段定位 `Engineering/Solutions/<Solution>/<主.次>/UI/apps/<工厂>/<Solution>.<短名>.json`，核对 name、modules 和 menu。已有模块缺少可见入口时，检查菜单配置，不重复添加。
- 仅在明确发布后执行。先核对实际 Engineering ZIP 中的模块和入口，再刷新所选 App。重新读取 UI 清单。缺项才执行 `SITUASolutionConf -command adduimodules`，传精确的 `-uiapp-name`、`-uiapp-module`、`-plant-id`，不用 `-all`。核对原模块均保留、仅新增该模块、指定入口唯一且未隐藏，再统一打包和停服。若异常，报告已完成的刷新或关联及未执行阶段，勿盲目重放。
- [部署复查](../scripts/Test-OpDeployment.ps1)沿用相同的 `-App` 和站点配置，检查 Engineering 菜单和 `Deploy/UI/Apps/<工厂>/<Solution>.<短名>/allStates.json`。核对 VerifiedUi。独立复查时不传 App 或包清单不会检查其模块。继续从用户实际入口检查菜单、运行时模块、资源、权限及回读。Applied=true 后复查失败仅复查，不重复发布。

## updatedb 报错后如何恢复

**通用规则：** 保留失败即停。记录本批次主机、工厂、Solution、包哈希、各阶段时间与退出码，以及是否已执行 start。退出码 6 本身不能证明无需更新。不要把早先成功的日志、其他实例的事件或任意数据库报错当成本次证据。

1. 确认本批 deploy 成功、updatedb 未成功且 start 尚未执行。检查对应主机当前状态、并发操作和本批次管理日志。OP 2307 可按本次命令的起止时间核对 `Siemens-SimaticIT-System/Admin`，查找与当前操作、主机相符的消息正文。30404 是消息内的原因编号，不能仅按 Windows 事件 ID 搜索。
2. 仅当本批次明确报告数据库架构无需对齐、没有其他故障、没有待更新的模型变更、主机仍处在允许启动的状态且启动已获授权时，才单独恢复 start。若还未完成部署、存在冲突、报错原因不明或服务已运行，不执行此命令。禁止把此例改成自动忽略非零退出码。

```powershell
# 在已确认的管理机上，满足上面所有条件后才运行。保留原始失败日志。
$bin = $env:SITUnifiedVSToolingPlatformBin
$job = Start-Process -FilePath (Join-Path $bin 'SITUASolutionAdmin.exe') -WorkingDirectory $bin -ArgumentList @('-command','start','-timeout=3600') -WindowStyle Hidden -PassThru -Wait
if ($job.ExitCode -ne 0) { throw "Start failed ($($job.ExitCode))" }
```

3. 核对主机 RUN、服务、版本和业务访问。单 App 从 scripts 目录执行 `./Test-OpDeployment.ps1 -App $appName`。分别报告原始失败、无需对齐的事实依据和单独启动的结果，不把旧失败改写成数据库更新成功。

## 菜单仍不显示

**通用规则：** 先区分“运行时未注册”和“已注册但直达被拒”。对比实际端口、入口菜单、完整 Screen id、当前用户与工厂的 screen/view 权限、Engineering 及已部署 QoS 关联。不要保存完整身份响应或令牌。强制刷新、重新登录后仍被拒，且登记一致时才考虑权限缓存。未登录 401 不算业务验收。

先按实际管理服务地址定位 IIS 应用池并核对影响范围。仅在用户明确允许后回收这一池，核对回收前后的工作进程、池状态和服务响应，再请原会话重新登录，复验菜单、列表和详情。不得默认回收、重启整站、扩大角色权限、关闭 securable 或为解决授权问题重复发布。
