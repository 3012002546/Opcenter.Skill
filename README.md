# Opcenter 二次开发 · 7 个 Agent Skills

面向使用 **Codex、Claude Code、Grok** 等智能体的 Opcenter 开发者。每个目录包含独立的 `SKILL.md` 和所需的配套文件。可以只装一个，也可以给团队项目一次装齐 7 个。

[按任务选 Skill](#按任务选-skill) · [单独安装](#单独安装一个-skill) · [全部安装](#一次安装全部-7-个-skill) · [Codex 对话安装](#codex-对话安装) · [手动使用](#手动安装或直接读取) · [提问示例](#七个-skill-分别怎么用)

## 选用你的智能体

以后台开发 `opcenter-crud-backend` 为例。表中目录相对于**要使用 Skill 的工程根目录**，每个 Skill 在其中独占一个同名子目录。

| 智能体 | GitHub CLI 参数 | 项目安装目录 | 在对话中调用 |
|---|---|---|---|
| [Codex](https://developers.openai.com/codex/skills/) | `--agent codex` | `.agents/skills/` | `$opcenter-crud-backend` |
| [Claude Code](https://code.claude.com/docs/en/skills) | `--agent claude-code` | `.claude/skills/` | `/opcenter-crud-backend` |
| [Grok 命令行](https://github.com/xai-org/grok-build/blob/main/crates/codegen/xai-grok-pager/docs/user-guide/08-skills.md) | `--agent grok` | `.grok/skills/` | `/opcenter-crud-backend`，可用 `grok inspect` 查来源 |
| [Grok Build 图形界面](https://grok.com/help/customization/skills) | 手动复制，或复用已有的 `.agents/skills/` | `.agents/skills/` | 输入 `/` 或 `@` 选择 Skill |

使用 Cursor、GitHub Copilot、Gemini CLI 或其他工具时，运行 `gh skill install --help` 查看本机支持的 `--agent` 名称。没有对应选项时，见[手动安装或直接读取](#手动安装或直接读取)。

## 从 GitHub 安装

**用对话安装**　如果智能体能访问 GitHub 并写入当前项目，可直接发送下面的请求。只装一个时，把“全部 7 个 Skill”换成“仅 `opcenter-crud-backend`”。

```text
请从 https://github.com/3012002546/Opcenter.Skill 的 main 分支安装全部 7 个 Skill。
按当前智能体的项目级 Skill 目录放置，每个 opcenter-* 目录完整保留。
若同名目录已存在，请跳过并列出。完成后检查每个 SKILL.md，告诉我如何调用。
只安装 Skill，不改业务代码，不执行构建或部署。
```

**用终端安装**　在目标项目的 Git 仓库根目录打开终端，确认 [GitHub CLI](https://cli.github.com/manual/gh_skill_install) 支持 `gh skill install`。选择你的智能体，运行单个或全量安装命令。示例写入当前项目。需要在个人所有项目中使用时，把 `--scope project` 换成 `--scope user`。

### 单独安装一个 Skill

把 `opcenter-crud-backend` 换成[任务表](#按任务选-skill)中的任一目录名。

**Codex**

```sh
gh skill install 3012002546/Opcenter.Skill opcenter-crud-backend --agent codex --scope project
```

**Claude Code**

```sh
gh skill install 3012002546/Opcenter.Skill opcenter-crud-backend --agent claude-code --scope project
```

**Grok 命令行**

```sh
gh skill install 3012002546/Opcenter.Skill opcenter-crud-backend --agent grok --scope project
```

### 一次安装全部 7 个 Skill

**Codex**

```sh
gh skill install 3012002546/Opcenter.Skill --all --agent codex --scope project
```

**Claude Code**

```sh
gh skill install 3012002546/Opcenter.Skill --all --agent claude-code --scope project
```

**Grok 命令行**

```sh
gh skill install 3012002546/Opcenter.Skill --all --agent grok --scope project
```

**验证安装**　在同一仓库运行 `gh skill list --scope project`，检查已安装名称和目录。再打开智能体，输入上表中的调用名，后面接上这句。

> 请用内置示例说明新增一条原因代码时，从 App 入口到 Handler 会经过哪些文件。只讲解，不修改工程。

**团队共用**　项目安装会新增文件。希望同事拉取工程时一起获得 Skill，可在检查内容后把所选目录纳入项目版本控制。若工具已能发现同名 Skill，先确认来源，避免重复安装或覆盖本地改动。

### 手动安装或直接读取

1. [下载仓库 ZIP](https://github.com/3012002546/Opcenter.Skill/archive/refs/heads/main.zip) 并解压，找到 `README.md` 同级的 7 个 `opcenter-*` 目录。
2. 单独安装就复制一个完整目录，全部安装就复制这 7 个目录。放进上表对应位置，保留其中的脚本、模板和参考资料。例如 Claude Code 应能直接找到 `.claude/skills/opcenter-crud-backend/SKILL.md`。
3. 对于能读取工作区文件、没有 Skill 菜单的智能体，可直接打开解压目录，复制下面的提示词。使用纯聊天工具时，先提供 `SKILL.md` 和本次需要的参考文件。脚本运行、编译和部署仍需有相应工具和权限的环境。

```text
请先读取 opcenter-crud-backend/SKILL.md，按它的说明处理任务。
文中相对路径以这个 Skill 的目录为基准，按需读取 references、assets 和 scripts。
用内置示例解释预检查与后置动作各在什么时机执行。只做分析，不修改工程。
```

### Codex 对话安装

直接把下面任一段复制到 **Codex 对话框**。无需先克隆仓库。

**单独安装一个 Skill**

以后台开发为例。要安装其他 Skill，把链接末尾的目录名换成[选择表](#按任务选-skill)中的名称。链接应指向包含 `SKILL.md` 的目录。

```text
$skill-installer 请只安装这个 GitHub 目录中的 Skill，已有同名目录时保留原文件。
https://github.com/3012002546/Opcenter.Skill/tree/main/opcenter-crud-backend
```

**一次安装全部 7 个 Skill**

```text
$skill-installer 请从 https://github.com/3012002546/Opcenter.Skill 的 main 分支安装以下 7 个 Skill。
先检查已安装目录，跳过已有同名项，一次安装其余目录。完成后分别列出已安装、已跳过和失败的项。

opcenter-extract-contracts
opcenter-crud-backend
opcenter-crud-page
opcenter-dbinit
opcenter-trigger-task
opcenter-interactive-task
opcenter-packages-build
```

**验证安装**　在下一轮对话输入 `$`，查找刚安装的名称。安装了后台 Skill 后，可以直接试用下面这句。

> $opcenter-crud-backend 请用内置示例说明新增一条原因代码时，从 App 入口到 Handler 会经过哪些文件。只讲解，不修改工程。

<details>
<summary>Codex 专用 PowerShell 命令（单个、全部或只补装缺少的 Skill）</summary>

需要 Python 3.10+ 和 Codex 自带的 [skill-installer](https://github.com/openai/skills/tree/main/skills/.system/skill-installer)。在同一个 PowerShell 窗口先运行以下两行，再选择一种安装方式。

```powershell
$codexHome = if ($env:CODEX_HOME) { $env:CODEX_HOME } else { Join-Path $HOME '.codex' }
$installer = Join-Path $codexHome 'skills/.system/skill-installer/scripts/install-skill-from-github.py'
```

**只安装后台 Skill**

```powershell
python $installer --repo 3012002546/Opcenter.Skill --ref main --path opcenter-crud-backend
```

**一次安装全部 7 个，跳过已有目录**

```powershell
$names = @(
    'opcenter-extract-contracts'
    'opcenter-crud-backend'
    'opcenter-crud-page'
    'opcenter-dbinit'
    'opcenter-trigger-task'
    'opcenter-interactive-task'
    'opcenter-packages-build'
)
$missing = @($names | Where-Object {
    -not (Test-Path -LiteralPath (Join-Path $codexHome "skills/$_"))
})
if ($missing.Count) {
    python $installer --repo 3012002546/Opcenter.Skill --ref main --path @missing
} else {
    Write-Output '7 个 Skill 的目录均已存在。'
}
```

默认安装到 `~/.codex/skills/`。自定义了 `CODEX_HOME` 时，安装到该目录下的 `skills/`。安装器遇到同名目录会停止。批量命令会先排除已有目录，重复运行只补装缺少的项。更新前请先备份本地改动。

</details>

## 按任务选 Skill

| 你现在要做的事 | 从这里开始 | 应拿到的结果 |
|---|---|---|
| 接手旧包，查某个按钮调了什么、同名实体来自哪里 | [opcenter-extract-contracts](opcenter-extract-contracts/SKILL.md) | App 入口、源模型、入参和响应、实现位置、未解析引用清单 |
| 新增实体、Facet、命令、读取函数，或给已有命令加预检查、后置动作 | [opcenter-crud-backend](opcenter-crud-backend/SKILL.md) | 模型声明、Handler 文件对、工程接入、App 公开契约和扩展生效条件 |
| 做独立管理页、给宿主页加标签、做主从编辑或自定义侧栏 | [opcenter-crud-page](opcenter-crud-page/SKILL.md) | 可导航的页面或嵌入组件、服务调用、资源注册和回读验证 |
| 随安装包交付默认状态、任务定义、参数或其他初值 | [opcenter-dbinit](opcenter-dbinit/SKILL.md) | 指定 Installer 中的 XML 差异、完整逻辑键、引用与环境依赖 |
| 任务进入指定状态后自动检查或处理 | [opcenter-trigger-task](opcenter-trigger-task/SKILL.md) | 任务定义、事件处理程序、订阅条件、业务命令和状态回查 |
| 操作员从任务清单打开页面，填写、暂存、完成或退出 | [opcenter-interactive-task](opcenter-interactive-task/SKILL.md) | TaskUI 绑定、AngularJS 组件、实例参数读写和退出处理 |
| 手动建项后补工程依赖、恢复引用包、按顺序编译 | [opcenter-packages-build](opcenter-packages-build/SKILL.md) | 按请求提供检查结果、修复差异、恢复日志或 Installer ZIP 核验结果 |

## 第一次怎么用

在包含目标工程的工作区打开对话。下文用自然语言点名 Skill，也可以把“使用 `opcenter-crud-backend`”替换成[对应智能体的调用名](#选用你的智能体)。下文的 Skill 源文件路径均相对于 `Opcenter.Skill` 目录。

**版本适配**　先核对目标工程的 Opcenter 版本、引用包和工具链。适配新版本时沿用原 Skill 名称，复核受影响的模型、SDK、UI 组件和构建步骤，回归后注明实测版本和未验证项。

例如，先做一次只读检查，把下面的示例包名和工程根目录换成实际值。

> 使用 `opcenter-extract-contracts`，分析 `<工程根目录>/Projects/AdapterApp` 和 `<工程根目录>/FunctionalBlocks/ProductionData`，把 App 入口、功能块来源、请求和响应、Handler 位置整理到 `<工程根目录>/work/adapter-contracts.md`。未解析引用单列，只生成报告。

换成自己的需求时，给出**工程位置、业务动作、验收条件和允许的操作范围**。例如“在宿主物料页加一个规格标签，切换物料后只显示当前物料的规格。先列出文件和缺失契约，只做评估”。需要落地时可以改为“修改源码并做静态校验”或“按指定配置编译并核对 ZIP”。

示例工程根目录下，`FunctionalBlocks` 存放功能块库（FBLibrary），`Projects` 存放独立应用（FBApp），`ExtensionProjects` 存放扩展应用（FBExtAp，也称 EApp）。给扩展应用提需求时，同时说明宿主 App、基线版本以及入口在宿主原页还是新菜单。工程名、功能块源命令名和页面调用的公开名可能各不相同。见 [后台的包与模型说明](opcenter-crud-backend/SKILL.md#域包依赖与模型目录)。

## 七个 Skill 分别怎么用

下面的示例可独立使用。示例中的登记单、检查规则和任务完成条件均为教学假设，实际开发时换成已确认的业务规则。

### 1. opcenter-extract-contracts · 从入口追到实现

给出一个 App 或扩展 App、相关功能块目录。遇到外部系统类型，可附上同版本的 `App.Remote.metadata`。拿到报告后先查 **App 入口**，再按来源全名跟到 Command、参数类型和 Handler。报告中的直接调用只覆盖源码里能识别的写法，辅助方法和外部程序集需要继续追踪。

> 使用 `opcenter-extract-contracts`，分析 AdapterApp 和 ProductionData，追踪 InteroperationConfiguration 的新增入口。列出公开名、源命令、是否为复合命令、入参形状、返回键和实现位置。把缺少来源的引用单列到报告里。

交付时核对 PackageKind、SourceModel、SourceVersion、HostApp、ServiceAppName、PublishedName，沿来源链接查字段、单条或集合、响应键与 Handler。输入工程显式声明的引用版本和所给源码版本冲突时，提取器停止生成。扩展模型的 Domain 提供宿主服务候选名，继续对照宿主引用、服务配置和 `/sit-svc/Application/<App>/odata/$metadata`。零未解析引用只说明本次可识别的引用已匹配。

### 2. opcenter-crud-backend · 新建或补齐读写能力

说明目标域、功能块、消费 App、主从关系和一次提交的范围。新增一个字段时也要说明它属于实体、命令入参还是读取结果。已有入口优先核对契约与实现，缺少公开别名时先查 App 公共对象模型（POM）。

已有命令的扩展见 [PreChecks 与 PostActions 示例](opcenter-crud-backend/references/command-extensions.md)，包含 UL 声明、两对 C# 文件、编译项和 Solution Studio 配置。

> 使用 `opcenter-crud-backend`，对 SetWorkOrderStatus 的 Start 请求，开工前检查工序，基础处理成功后复核设备。先列出现有 PRECHECK 和 POSTCOMMAND，避免重复绑定。分别说明预检拒绝、基础命令返回错误、抛异常和后置动作失败的结果。

> 使用 `opcenter-crud-backend`，在指定的 OperationalData 功能块和独立 App 中实现登记单 EntrySheet 与明细 EntryLine。整单一次保存，任一行失败须全部回滚。返回表头 Id，提供按该 Id 回读明细的 Reading Function。列出模型、Handler 与 HandlerExecution、类库编译项、App 发布名和请求报文。

需要整单原子写入时，让同域功能块根命令持有写事务。App 复合命令调用多个根命令时，各根命令独立提交，必须处理部分成功。发布别名复用源命令实现。若页面需要经复合命令取得表头 Id，外层响应也要声明并传回该字段。见 [完整主从示例](opcenter-crud-backend/SKILL.md#首次开发保存一张登记单并回读明细)。

### 3. opcenter-crud-page · 从菜单或宿主页接通读写

说明从哪里打开、选中哪一条数据、每次保存一行还是整单。标准列表和表单可选 `.mdui`，修改宿主原有模型驱动页先查 `.ext`，复杂草稿或自定义交互可选 AngularJS Screen 或 UIComponent。页面所在包决定文件位置，公开目标操作的 App 决定请求中的 `appName`。

> 使用 `opcenter-crud-page`，在扩展应用的宿主物料原页增加规格标签。选择物料后按父 Id 读取明细，每次只保存一行。沿用已发布命令，列出读写服务、父键和明细键。验证快速切换物料、取消编辑和保存后刷新。

验收时从真实菜单进入。核对切换父项后旧响应不会覆盖新明细，保存成功后用返回键回读。若 POST 已成功而 GET 失败，保留返回键并单独重读。见 [页面入口与文件选择](opcenter-crud-page/references/project-entry.md#项目位置与要开发的文件)。

### 4. opcenter-dbinit · 把初始配置放进 Installer

提供目标 `.iproj`、实体来源、逻辑键、初值和父级引用。按模型生成的 DBInit 架构确定可初始化的实体和关系。内置示例覆盖 ReferenceData 状态和 [Configuration_RF 三表完整 XML](opcenter-dbinit/examples/Configuration_RF.DbInit.xml)、MasterData 任务定义及参数、OperationalData 接口配置。Automation 应用数据走产品专用配置流程。

> 使用 `opcenter-dbinit`，参考 ConfigurationAppDomain 三表示例，给 DemoBoard 配置默认视图 Summary，显示产线列、隐藏备注列。先查域和键，再补多值行，按完整父键合并并用 `--check-configuration` 校验。

> 使用 `opcenter-dbinit`，在指定 Installer 的 MasterData 区段为已有任务定义 ReviewPrecedingSteps 的 01 版补一个输入参数。按定义 NId、Revision 和参数 NId 核对父键与重复项。先列同键冲突，再生成 XML 差异并做结构检查。

同一份输入第二次合并应无新增差异。脚本默认检查 XML 结构、任务键及父定义。Configuration_RF 域和键随包提供时可加 `--check-configuration` 检查重复键、嵌套父引用和多值标记。其他实体的业务键、环境依赖和已存在数据仍须按模型及目标库核实。见 [三个域的内置示例](opcenter-dbinit/SKILL.md)。

### 5. opcenter-trigger-task · 状态变化后自动执行

提供任务定义 NId 和版本、任务类型、目标状态、实例参数、成功和失败分别怎么处理。说明 App Installer 与功能块位置，以及订阅由 App POM 预定义还是在目标工厂配置。

> 使用 `opcenter-trigger-task`，让 ReviewPrecedingSteps / 01 进入 InProgress 后自动检查前序工序。通过 TaskId 读取当前实例，满足条件才请求完成。请列出 DbInit、Event.ul、事件和命令文件对、订阅过滤及 worker role，验证重复投递和失败后重试。

[触发型示例](opcenter-trigger-task/SKILL.md) 使用教学类型 `DemoEventTask`，TaskUI 留空。配置事件绑定后还需工厂订阅和 worker role。前序完成不会自动让当前任务重新进入 InProgress。示例通过受权的 `RetryStepCheck` 入口复查，启用前先落实权限、动作对账和服务端去重。

### 6. opcenter-interactive-task · 从任务清单进入人工操作

提供任务定义和版本、TaskUI、输入输出参数、允许暂存的条件、完成校验和未完成退出规则。定义用 NId 和 Revision 定位，操作运行实例用 TaskId，更新已有参数还要取得对应参数行 Id。

> 使用 `opcenter-interactive-task`，为 PPEConfirmationTask / 01 做一个从任务清单打开的确认页。回显输入，允许仅保存和确认完成。验证取消、宿主右上角关闭、恢复后回显以及提交超时。核对 TaskUI、组件注册名、模板路径和 UI 工程资源项。

[交互型示例](opcenter-interactive-task/SKILL.md) 仅保存后继续编辑。正常退出时重读原实例，对仍在执行的任务至多请求一次暂停。完成已受理或结果未知时只回查，已完成时跳过暂停。若提交记录的根命令已请求完成，页面禁止再次调用 `CompleteTask`。

### 7. opcenter-packages-build · 初始化、恢复和编译

默认在装有 OP 工具的本机 PowerShell 执行。发布前先用 `.\Update-OpSolution.ps1 -App $appName` 预览。只有明确指定远程执行时才使用[可选的 SSH 入口](opcenter-packages-build/references/publish.md#可选的-ssh-入口)。两种方式都使用执行主机上的站点配置，真实配置与日志放在仓库外。

从已经在 Project Studio 手动创建并保存的 `.sln` 开始。给出解决方案路径、实际依赖顺序、工具链和构建配置。按本次意图选一句即可。

| 想做的操作 | 可直接发送的请求 |
|---|---|
| 只检查 | 使用 `opcenter-packages-build`，对 ProductionData 和 AdapterApp 只做依赖检查和编译预演，列出上游、缺项和恢复方式。 |
| 初始化 | 使用 `opcenter-packages-build`，初始化刚建好的目标解决方案，修复工程依赖、配置 BeforeBuild 刷新并复查，到此结束。 |
| 补齐已有引用 | 使用 `opcenter-packages-build`，按目标解决方案的 packages.reference 恢复现有版本并核对 HintPath。 |
| 新增指定引用 | 使用 `opcenter-packages-build`，在目标 App 中安装我给出的 ZIP，核对 Manifest、模型引用、Handler 和 Installer 的变化。 |
| 实际编译 | 使用 `opcenter-packages-build`，按给定依赖顺序以 Release、Any CPU 编译这两个解决方案，逐个独立恢复，报告退出码和 Installer ZIP，保留本地产物。 |

初始化会修改缺项所在的工程文件。编译前每个解决方案分别执行一次独立恢复，模型的 BeforeBuild 刷新仍保留。下游需要使用本次上游产物时，先核对 Engineering 包库中的版本和内容。写入工程包库与服务器部署分别指定。见 [脚本参数和执行范围](opcenter-packages-build/SKILL.md)。

## 多个 Skill 怎么配合

按当前缺口接续。单独使用时从源模型和真实调用补齐输入。多个 Skill 同时参与时，每份文件和每个写动作只由一方负责。直接在对话里传递下面几项即可。

| 交接内容 | 由谁提供 | 接收方怎么用 |
|---|---|---|
| 包类型、源模型全名和版本、宿主、服务短名、发布名 | 契约提取或已有源码 | 后台复用原实现，页面按服务与公开名调用，扩展补查宿主已有能力。 |
| 请求与响应、事务范围、是否请求完成、回读键 | 后台 | 页面和 Task 使用同一请求形状，命令看 `result.data.Succeeded`，读取集合看 `result.value`。 |
| 任务定义、版本、参数方向及类型、TaskUI | 触发或交互 Task | DbInit 只合并一次。Task 负责事件订阅或执行组件。普通页面只提供控件和草稿。 |
| 变更工程、真实程序集依赖、编译项、Installer 资源和目标版本 | 每个负责改源码的 Skill | 构建 Skill 按上游顺序统一恢复和编译。分别记录源码、构建、包库和运行验证的结果。 |

### 用同一套示例推演

| 场景 | 全程采用的契约 | 如何验收 |
|---|---|---|
| 原因代码 | `ReasonApp / AddReason(NId, Name) → Id`，修改 `EditReason(Id, Name)`，删除 `RemoveReason(Id)` | 创建后按 Id 读取。独立的 `AddQuantities` 才返回 Ids 集合。 |
| 登记单 | `EntryApp / SubmitEntrySheet → AddEntrySheet → CreateEntrySheet`，成功后 `ReadEntryLines(SheetId)` | 第二行同步写入失败时整单回滚。已保存但回读失败时只重发 GET。 |
| 自动检查 | `ReviewPrecedingSteps / 01`，输入 WONId、WOPNId，状态事件按 TaskId 调用同名命令 | 明确拒绝与动作结果未知走不同路径。确认最终 Completed 才记为完成。 |
| 人工确认 | `PPEConfirmationTask / 01`，`TaskDeskApp / SaveTaskOutputs` | 仅保存用 IsComplete=false。完成请求已受理时禁止重复提交及退出暂停。 |
| 任务填报 | `TaskDeskApp / AddTaskRows → SubmitTaskRecord`，传 TaskId 和两层 Items | 同步拒绝验证事务回滚。动作订阅延迟时按 TaskId 核对记录和任务，避免再次写入。 |

### 常用组合

| 场景 | 推荐顺序 | 交接时最容易漏掉的内容 |
|---|---|---|
| 新建整单录入功能 | 后台 → 页面 → 编译 | 后台交付公开名、行类型和返回 Id。页面以一次提交为单位，按返回 Id 查明细。新工程可先做初始化。 |
| 给宿主页加明细 | 契约提取 → 页面，缺读写能力时补后台 | 确认宿主版本、父键、实际公开服务和扩展后的别名。 |
| 新增自动或人工任务 | 选对应 Task Skill → 需要时补后台 → 编译 | Task Skill 已含定义示例。跨包初值、同键冲突或历史配置审阅时再用 DbInit，复用同一份定义。 |
| 人工填报后提交记录并完成任务 | 交互型 Task + 后台，复杂表格参考 CRUD 页面 | 明确谁请求完成、失败后查哪个 TaskId、写记录和完成动作各自的结果。 |

### 任务卡住时查哪一层

| 现象 | 先查什么 |
|---|---|
| 任务清单能看到实例，打开却是空白页 | 用交互型 Task 核对实例 TaskUI、组件注册名、JS 加载顺序和模板路径。 |
| 已请求完成，任务仍在执行 | 按原 TaskId 查动作日志与 `ActionOnTaskRequested` 订阅。该事件的 `UserField3` 是动作标识。 |
| 任务已进入 InProgress，自动检查没有执行 | 用触发型 Task 查 `TaskStatusChanged` 订阅、过滤值与 worker role。该事件的 `UserField3` 是目标状态。 |

这两类事件的 `UserField4` 和 `UserField5` 分别对应任务类型和任务定义。排查时沿用同一个实例 Id，避免把同一定义下的多次执行混在一起。

## 从 Opcenter.Skill 目录运行检查

在 `Opcenter.Skill` 目录打开 PowerShell。将 `$projectRoot` 和示例包名换成实际值。Python 使用 3.10 或更高版本。第一条命令写入报告，后两条检查 XML 并预演编译。

```powershell
$projectRoot = '<工程根目录>'

python ./opcenter-extract-contracts/scripts/extract.py `
    --app "$projectRoot/Projects/AdapterApp" `
    --library "$projectRoot/FunctionalBlocks/ProductionData" `
    --out "$projectRoot/work/adapter-contracts.md"

python ./opcenter-dbinit/scripts/check_dbinit.py `
    "$projectRoot/Projects/TaskDeskApp/TaskDeskApp/TaskDeskApp.Installer/Config/Demo.Tasks.TaskDeskApp.Dbinit.xml" `
    --require-task-parents

$solutions = @(
    "$projectRoot/FunctionalBlocks/ProductionData/ProductionData.sln"
    "$projectRoot/Projects/AdapterApp/AdapterApp.sln"
)
& ./opcenter-packages-build/scripts/Build-OpSolution.ps1 -Solution $solutions -PlanOnly
```

多个功能块重复传 `--library`。用 `--metadata` 补充同版本系统类型。DbInit 跨文件检查可重复传 `--include`，示例假设定义齐套。编译预演只读工程和清单，实际构建还需要配套的 Visual Studio、Project Studio、MSBuild 和引用包。

## 维护仓库时的提交检查

只安装或使用 Skill 无需配置 Git 钩子。向本仓库提交代码时，在每个新克隆中检查已有的 `core.hooksPath` 和 `pre-commit`。如已有钩子，将下面的 Python 检查接入原流程并保留其退出码。没有其他钩子时，可在仓库根目录执行以下命令启用[提交前检查](.githooks/check_staged.py)。

```sh
git config --local core.hooksPath .githooks
git hook run pre-commit
```

检查器使用 Python 3.10+ 标准库，在本地读取整个 Git 暂存区。若钩子找不到 Python，可用 `git config --local opcenter.python "<Python 可执行文件路径>"` 指定解释器。手动检查可执行 `python .githooks/check_staged.py`。

- `.gitignore` 过滤常见的站点配置、密钥、日志和构建产物。修改配置前先把示例复制到仓库外，保留仓库里的 `*.example.json`。
- 检查器会拦截常见密钥、明文凭据、SSH 目标、内网 IP、个人邮箱、绝对路径和部分强制暂存的敏感文件。命中时按文件、行号和类别排查，脱敏后重新暂存。二进制、非 UTF-8 文件和符号链接需另行审查。
- 提交前仍要核对 `git diff --cached` 和提交身份。检查器不会改写历史，也不能识别所有业务数据。可在本仓库用 `git config --local user.email "<GitHub 隐私邮箱>"` 设置自己的 [GitHub noreply 邮箱](https://docs.github.com/en/account-and-profile/reference/email-addresses-reference)。
