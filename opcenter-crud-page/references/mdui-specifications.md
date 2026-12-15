## 模型驱动主从页：物料 → 规格明细

本节提供一份独立的 masterDetails 清单。示例假设宿主服务 Material 已公开主实体、明细 DemoSpecsExApp_SampleSpecification 和三个明细写命令。开始前先用目标服务的公开契约替换这些名称。示例的翻译键要在目标语言资源中补齐。

**选择入口。** 独立入口直接使用页面模板的状态。通过 drill-down 进入时，核对 destination 和导航参数，区分卡片的 tileContent.Id 与当前主内容的 contents.Master.selectedItem.Id。进入明细页后始终从当前页取得父键。

**扩展宿主页。** 从目标宿主查询模块名、版本、状态和主内容名，在对应 .ext 中建立或复用扩展节点。将页面模板中的 SpecificationLines 及其动作放入目标状态的 contents，新增时设置 "change": "added"。保留其他内容，按宿主主键修正绑定，从原入口验收。独立入口则注册整份 .mdui。

### 先在编辑器连好主键、外键和明细键

1. 在扩展 UI 的业务目录 `modules/` 添加 **UI Model-Driven Module**，命名为 `MaterialSpecsDemo`。打开编辑器，添加 Screen `MaterialSpecs`，布局选 **Master Details**。已有 Screen 可直接在它的 **Contents** 下添加明细标签。
2. 新建主内容 `Master`，勾选 Master，设为 Many、单选，选宿主 `Material` 的实体 `Material`。列表至少取回物料的 `Id`、`NId` 和本例判断锁定所需的 `IsLocked`。NId 用来显示，关联用 Guid 类型的 Id。
3. 新建明细内容 `SpecificationLines`，设为 Many、单选，选同一宿主的规格实体集。在该内容的 **OData Query** 填 `$filter=MaterialId eq {{contents['Master'].selectedItem.Id}}`，默认排序由明细工具栏配置。左侧 MaterialId 是**规格行的外键**，右侧表达式取**所选物料的 Id**。Guid 直接插值。规格行自己的 Id 留给编辑和删除。
4. 按[明细列表工具栏](mdui-pages.md#明细列表工具栏)配置表格和列表两种模式。默认按 SpecName01 升序，快速搜索 SpecName01，可按 SpecName01 或 SpecName02 分组。开启服务端分页，每页 25 行。主表切换选中项时，标准主从模板重新求值明细 query，把它交给明细分页器并刷新；取消主表选择时模板清空明细。每次翻页仍在当前父键的条件内查询。
5. 在**明细内容的 Actions** 下配置新增、修改和确认删除。新增只需选中物料；修改、删除还要选中属于该物料的一条规格。保存后把 `onExit` 的 content 指向明细内容 id。下面清单可对照编辑器生成的文件逐项检查。

### 页面模板

本例使用 [模块索引](../assets/mdui/specifications/module.json) 和 [MaterialSpecs](../assets/mdui/specifications/MaterialSpecs.json)。

本例保留规格命令的全部输入字段，包括编辑时需要回填的隐藏字段。独立 Demo 的主内容只用物料基本属性，主表 `query` 留空，由列表按 NId 排序。规格列表由控件按 SpecName01 排序，编辑回读同时限定规格 Id 和物料 Id，写按钮等到父行明确返回 `IsLocked === false` 才开放。新增按创建响应中的字段回选。规格值按实体与命令的 Decimal 类型配置，迁移时以目标服务的读写类型为准。保留向导为当前工程生成的模块名和 state id。

### 跟一次查询和一次写入

假设主表选中物料 A，明细第二页选中规格 X。A、X 分别代表两个不同的 Guid。

第一次联调可在**测试物料**上先新增一行，按以下顺序在网络面板核对。以下路径均相对于 `/sit-svc/Application/Material/odata/`。将 A、X 换成实际 Guid。

1. 打开物料 Screen 后查 `GET Material`。选中 A、打开规格标签，核对目标实体集为 `DemoSpecsExApp_SampleSpecification`。第二页应带 `$filter=MaterialId eq A`、`$top=25`、`$skip=25`、`$count=true`；父条件放在明细 content 的 query，页码与总数由分页器生成。新建模块时保持明细查询只由一个地方指定默认排序，检查最终 URL 中的 `$orderby`。
2. 只选 A，点规格新增。在 `POST DemoSpecsExApp_CreateSampleSpecificationSingle` 的正文中应能找到 `{"command":{"MaterialId":"<A>","SpecName01":"长度","SpecValue01":12.5}}` 所示的业务字段。其它可选字段随表单取值。响应中的 `SampleSpecificationId` 是新规格 X。随后重查的集合仍受 A 限定；若当前页看不到 X，可在该实体集按 `Id eq X and MaterialId eq A` 回读。
3. 编辑 X 时，先从规格实体集 GET 限定 X 与 A 的详情。确认保存才发 `POST DemoSpecsExApp_UpdateSampleSpecificationSingle`，正文使用技术主键 `Id=X` 和父键 `MaterialId=A`，同时带回详情中需要保留的 SDId、SpecCount、SpecNo 及两组规格名称和值。详情零行或隐藏字段不能无损转换时，阻止提交。删除确认发 `POST DemoSpecsExApp_DeleteSampleSpecificationSingle`，正文只需要 `{"command":{"Id":"<X>"}}`。打开面板、取消或仅切换标签均不应产生写请求。

| 操作 | 参数从哪里来 | 请求完成后检查什么 |
|---|---|---|
| 看 A 的第二页规格 | 查询规格实体集，过滤条件为 `MaterialId eq A`。每页 25 条时，第二页带 `$skip=25`、`$top=25`；总数应是筛选后属于 A 的行数。验证同名规格跨页时无漏行或重复，若要求按 Id 打破并列，另核对服务端次序。 | 切到物料 B，后续查询带 B，只允许操作 B 的规格。验收切主后页码与总数，特别测试从 A 的第二页切到只有一页或零行的 B。 |
| 新增 | 只选 A 也可打开面板。隐藏字段 `MaterialId.value.expression` 从 Master 取 A，`parameterRef.parameter` 将其写入创建命令；两组名称与数值取自表单。明细查询的 `$filter` 本身不会向命令传参。 | 创建处理器返回 `SampleSpecificationId`。原模块的回选键填 `Id`，本例显式取实际响应字段。重查 A 的明细，若新增行仍可见则尝试回选。 |
| 修改 | 点击编辑时，`actions[].params` 保存 X 与 A，`behavior.query` 以这两个键回读完整规格；字段按名称从回读结果预填。提交时 `Id=X` 定位明细，`MaterialId=A` 随其他写入字段提交。路由参数与命令字段各有自己的映射。 | 修改处理器逐项赋值，成功响应未显式返回 Id。运行库可用输入 X 尝试回选。旧数据若缺失、已移到别的物料或隐藏字段不能无损回填，应停在面板核对。SpecCount 在实体中为 Decimal、在命令中为 Int32，本例会拦下无法无损转换的值。 |
| 删除 | 点击删除时 `fields[].value.expression` 从明细取 X，确认后只提交 `Id=X`。取消确认应无写请求。 | 删除成功后重查 A 的明细，核对 X 消失、旧选择清除；删除末页唯一一行时检查能否回到有效页。 |
| 刷新与失败 | 三项动作的 `refreshAndSelectContents[].content` 都填 `SpecificationLines`。本例的三个处理器只写规格，选中的物料仍为 A。 | 若实际命令还改变主表展示的状态或汇总值，再安排按 A 回读主表并保留父选择。权限拒绝、业务失败和结果未知分别验收；回包丢失先按父键和业务标识回读，避免重复新增。 |

新增时验证父项已选中且允许操作。修改和删除还需选中对应明细。服务端必须校验权限、明细归属和状态。需要原子保存多行时，先确认公开的整单命令，不能靠前端循环写入保证事务。
