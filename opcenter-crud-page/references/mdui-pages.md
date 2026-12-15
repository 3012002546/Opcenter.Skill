# Model-Driven 按页面和内容维护

简单页面直接生成，或保留一个 Screen 一个文件。明细标签多、页面很大或只需修改一个标签时，按 `states[].contents` 的键展开目标页。每个 content 保存自己的查询、字段、网格和动作。两种方式可在同一模块混用。OP 编辑器、工程和 Installer 继续使用单个标准 `.mdui`。

## 修改已有模块

以下命令从 Skill 目录执行，使用 Python 3.9+ 标准库。把示例路径换成目标模块和独立的工作目录，放在 UI 工程以外。先保存编辑器中的改动。

```sh
python scripts/mdui_pages.py list Work/Entries.mdui --match GroupDetails
python scripts/mdui_pages.py split Work/Entries.mdui Work/pages
python scripts/mdui_pages.py list Work/pages --match GroupDetails
```

1. `list` 只输出文件名、完整 id、布局、标题和 contents 数量。省略 `--match` 可查全部页面。按精确 id 选定页面，文件名前的序号仅用于区分文件。
2. 简单页只读命中的页面。复杂页按下节展开后只读目标内容。跨页跳转只核对源页的 destination、传参和目标页 id、取值。不要批量打印页面、合并文件或大段 diff。
3. 修改页内内容直接编辑该页。增加独立子页面时复制同类页面为新文件，更新 id、urlPrefix、标题、资源、导航和绑定，在 `module.json` 的 `module.states` 对应位置登记文件名。只增加标签时编辑所属详情页的 `contents`，无需增加 state。保留未知字段和已有页面顺序。
4. 先预览再合并到新文件。若原文件被编辑器更新，重新拆分最新版本，移植目标页变更。不要绕过源文件哈希检查。

## 合并与验收

以下 PowerShell 示例中，`$hash` 取自本次 `check` 的 SHA256 行。核对输出符合任务范围后再运行 `join`。新建模块省略两处 `--base`。

```powershell
python scripts/mdui_pages.py check Work/pages --base Work/Entries.mdui
$hash = '<本次预览的64位哈希>'
python scripts/mdui_pages.py join Work/pages Work/Entries.next.mdui --base Work/Entries.mdui --expect-sha256 $hash
python scripts/mdui_pages.py list Work/Entries.next.mdui --match GroupDetails
```

1. **清点文件。** `split` 要求新目录。组装顺序取自 `module.states` 与页面 `contents`，不按文件名排序。未登记的编号页、带 id 且含 contents 或 layoutTemplate 的页面、内容目录里未引用的 JSON 会阻止合并。确认要删除时，同时更新索引和相关引用，把废弃的拆分文件移出工作目录。不要自动纳入无关 JSON。只改文件名要同步修改索引和对应目录路径。
2. **核对改动。** `check` 不写候选文件。核对屏幕、内容数量及增删和顺序，检查所有超出本次需求的变化。改名通常体现为一删一增。校验覆盖标准主内容、activeContent、同屏动作 id、常见 contents 表达式、刷新目标、卡片属性和可识别的模块内跳转。原模块已有的同类静态提示按类别和位置计数，保留的提示单列为 WARNING，新增问题阻止输出。禁止遗留 `$contentFile`。
3. **核对输出。** `join` 重做检查，比较预览哈希，暂存并回读校验后再生成目标文件。已有模块使用原始文件作为 `--base`。原件变更、合并时已读输入变更、输出文件已存在或结果与预览不符时停止。无修改可逐字节还原。只改一个 content 且页面其他属性、键名和顺序不变时保留其余原始字节。增减标签会重写该页，增减页面或调整模块头会重新排版整个文件。
4. **回写与联调。** 脚本只生成新文件。同步前再次比较源文件 SHA256 与索引 sourceSha256、候选文件 SHA256 与预览值。不要覆盖编辑器未保存的改动。回写后从最新源文件重新拆分。跨模块目标、动态脚本、翻译键、POM 参数、工程登记和权限须用目标环境另验。按 [工程注册](project-entry.md) 核对菜单、调试及 Installer，实测入口、切换标签、提交与返回。

## 只改一个明细标签

先用完整 Screen id 查该页目录。内嵌内容显示按格式化 JSON 估算的字节数，已展开内容显示文件名。用 `--match Items` 过滤长目录。

```sh
python scripts/mdui_pages.py list Work/Entries.mdui --contents home.Demo_Catalog_Entries_GroupDetails
python scripts/mdui_pages.py split Work/Entries.mdui Work/parts --contents home.Demo_Catalog_Entries_GroupDetails
python scripts/mdui_pages.py list Work/parts --contents home.Demo_Catalog_Entries_GroupDetails --match Items
```

`split` 可重复传入 `--contents` 选择多个页面。工作目录已存在时改用下面的命令展开其中一个仍内嵌的页面。先复制模板再操作，保留 Skill 原件。

```sh
python scripts/mdui_pages.py expand Work/pages home.Demo_Catalog_Entries_GroupDetails
```

- 详情页索引示例见 [GroupDetails](../assets/mdui/list-detail/GroupDetails.json)。按需读取 [Master](../assets/mdui/list-detail/GroupDetails.contents/001-Master.json)、[Overview](../assets/mdui/list-detail/GroupDetails.contents/002-Overview.json) 或 [Items](../assets/mdui/list-detail/GroupDetails.contents/003-Items.json)。例如只改明细列时只打开 Items。父子关联有变化时再提取 Master 的选中键及相关表达式。
- `contents` 中的键和顺序决定最终内容及顺序。新增标签时在同页的 `<文件名去掉.json>.contents/` 中放独立 JSON，在页面索引对应位置添加 `"Prices": {"$contentFile": "GroupDetails.contents/004-Prices.json"}`。文件内 id 与键一致。也可保留较小的内嵌 content。复制页面创建独立子页时同步复制并更名其内容目录和引用。
- 使用同一条 `join` 命令还原所有引用。引用只用于工作目录，合并前检查文件存在、键与 id 一致，合并后核对标签顺序、activeContent、父键和动作引用。工程中不登记任何拆分文件。

## 新建模块

复制需要的模板目录到工作目录，保留 Skill 原件。模板中的 `module.json` 是组装索引，`module.states` 列出的各文件分别表示完整页面。新模板无需 `--base`。

| 入口 | 模块索引 | 按需选择单个页面 |
|---|---|---|
| 单表增删改 | [single](../assets/mdui/single/module.json) | [ReasonList](../assets/mdui/single/ReasonList.json) · [命令与读取函数](mdui-single.md) |
| 先列表、后详情 | [list-detail](../assets/mdui/list-detail/module.json) | [GroupList](../assets/mdui/list-detail/GroupList.json) · [GroupDetails](../assets/mdui/list-detail/GroupDetails.json) |
| 独立主从页或参考宿主标签 | [specifications](../assets/mdui/specifications/module.json) | [MaterialSpecs](../assets/mdui/specifications/MaterialSpecs.json) · [父键与宿主扩展](mdui-specifications.md) |

```sh
python scripts/mdui_pages.py check Work/new-pages
python scripts/mdui_pages.py join Work/new-pages Work/Entries.mdui --expect-sha256 "$hash"
```

模板用虚构的教学契约。按目标工程替换命名空间、模块、state、资源前缀、应用短名、实体及引用、公开命令全名、字段类型、版本和参数。列表与详情模板自带 [中文](../assets/mdui/list-detail/Demo.Catalog.Entries.zh-CN.json) 和 [英文](../assets/mdui/list-detail/Demo.Catalog.Entries.en-US.json) 示例。业务字段、删除规则、并发条件、操作原因均以项目契约为准。按 [工程注册](project-entry.md) 登记最终模块和语言资源。不要把工作目录、索引、页面 JSON 或源文件哈希放进 UI 工程。

## 明细列表工具栏

适用于 `masterDetails` 中 `master: false`、`multiplicity: "many"` 的标准集合列表。每个标签独立配置。保留左侧主卡片、单条概览及右侧增删改动作。宿主扩展也把配置放进目标明细的 content。

| 工具 | 在明细 content 中配置 |
|---|---|
| Mode | `blueprintSettings.viewMode` 为 `g`，`viewOptions` 为 `gm`，默认表格，可切换列表。配置 `gridConfig.columnDefs` 和 `tileConfig.titleField`、`propertyFields`，列表属性用字段对象。 |
| Sort By | 在允许排序的 `properties[]` 上设 `sortable: true`。用 `blueprintSettings.defaultSortingField` 指定其中一个字段，`sortingDirection` 指定方向。 |
| Group By | 给有分组意义的字段设 `groupable: true`，至少提供一个选项。检查分组后能取消分组。 |
| 快速搜索 | 选一个可查询的字符串字段设 `searchable: true`。多个标记会使后面的字段覆盖前面的字段。检查搜索框提示与实际查询字段。 |

设置 `blueprintSettings.filterBarOptions` 为 `sqg`，`filterEnabled` 为 `false`。这套组合保留排序、快速搜索和分组，关闭高级筛选。模式由 `viewOptions` 控制。工具栏选项由字段开关生成，单独改 `filterBarOptions` 不够。不要给父外键、内部 Id 或锁定标记自动开放操作。

| 模板 | 搜索 | 默认升序 | 分组 |
|---|---|---|---|
| [Items](../assets/mdui/list-detail/GroupDetails.contents/003-Items.json) | NId | SortOrder | ValueType |
| [SpecificationLines](../assets/mdui/specifications/MaterialSpecs.json) | SpecName01 | SpecName01 | SpecName01、SpecName02 |

两个模板的 `query` 保留父键过滤。默认排序交给分页器，避免再拼一个 `$orderby`。在 OP 2307 的服务端分页模式下，控件排序可能覆盖原查询中的第二排序键。若要求同值时按 Id 稳定分页，需验证服务端是否支持并保留次序，使用同值跨页数据检查漏行和重复。既有项目依赖多列排序时先核对最终请求，不能直接删掉约定的次序。

合并后逐个打开明细标签。即使无数据也应显示四项工具。用有数据的父项切换表格和列表，更改并重置排序，分组再取消，搜索再清空。检查请求只含一个有效的 `$orderby`，搜索条件与当前父键同时生效。切到其他父项或取消选择后不得残留旧行或旧选择。

## 列表跳转详情的检查点

新增模块时按[工程成员检查](project-entry.md#模型驱动工程成员)核实最终文件，再按[菜单和授权排查](acceptance.md#菜单和授权排查)区分调试、正式导航与用户可见性。权限测试至少包含有权进入、无权时隐藏且直达被拒两种情况。

- 列表使用 `singleEntity`。网格与卡片的打开命令指向同一目标，`cmdOpen24` 用 `tileContent.Id`，命令栏从选中项取 Id。示例中 destination 省略 `home.`，加回后须等于目标 state id。按实际运行库核对多选时的按钮条件。
- 详情使用 `masterDetails`，左侧卡片选中传入的主记录，右侧概览查一条，明细按当前父键取集合。卡片的 `propertyFields` 使用含 field、displayName 等字段的对象数组，无属性时用空数组。明细排序看最终 OData URL，避免控件默认首列排序覆盖业务顺序。
- 同一 Screen 内动作 id 要唯一。核对切换父项、取消选择、空明细、面包屑返回、权限、并发与写后回读。新增页面要检查来源页和返回路径。诊断调试白屏时分别检查脚本、`mdService.initStates()`、`allStates.json`、`screens.json`、服务地址与登录。调试入口和正式菜单分开验收。
- 脚本验证 JSON 及组装一致性，契约和渲染需另验。运行 `python scripts/test_mdui_pages.py` 可离线验证内置示例，尾部可传入若干实际模块路径做只读往返测试。
