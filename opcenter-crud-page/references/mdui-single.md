## 模型驱动 Demo：在同一页查询、新增、修改和删除

本例由一个 singleEntity Screen、一块单选列表和 Add / Edit / Delete 三个动作组成。列表打开、筛选、翻页和刷新均执行查询。下面是一份独立的原因代码清单。

教学服务 `ReasonApp` 公开实体集 `Reason(Id: Guid, NId: String, Name: String)`，NId 唯一。新增 `AddReason(NId,Name)` 返回新 Id，修改 `EditReason(Id,Name)`、删除 `RemoveReason(Id)` 允许成功响应不带 Id。编辑时只读展示业务代码，以技术主键 Id 定位记录。替换 Demo 时，从目标 App 或扩展宿主的公开契约选择实体和命令。

### 从空模块建到可导航的 Screen

1. 构建 POM，在 UI 工程启动 **Start UI Model-Driven Server**。在业务目录 `Demo.ReasonApp/modules/` 添加 **UI Model-Driven Module**，命名 `ReasonListMD`。右键生成的 `Demo.ReasonApp.ReasonListMD.mdui`，选择 **Open UI Model-Driven Module Editor**。
2. 在模块节点点 **+ → Screen**，输入屏幕标识 `ReasonList`，选择单内容布局（`singleEntity`）。添加主内容 `Reasons`，设为多个（`many`），设为活动内容。在内容的数据源选择实体 `ReasonApp / Reason`。保留编辑器生成的 `entityRef` 和各属性的 `propertyRef`。
3. 在内容的属性中保留 Id、NId、Name，再在表格列里依次选 NId、Name。启用 NId 排序、快速搜索，添加 Name 文本筛选。在常规设置中选表格、服务端取数、启用分页；高级设置中把每页条数设为 25，默认按唯一的 NId 升序。关闭多选。
4. 在 **Reasons → Actions** 添加 `Add`、`Edit` 两个 Command 动作，显示模式选右侧面板。新增为主按钮，编辑仅在选中行时显示。再添加 `Delete`，行为选 Confirm，填写确认文案、选中行 Id 的取值表达式和退出后的刷新目标。保存模块，在 UI 工程核对该文件的 Content 项，在目标 UI 应用配置此屏幕的导航入口和访问权限。

### 页面模板

用 [模块索引](../assets/mdui/single/module.json) 和 [ReasonList](../assets/mdui/single/ReasonList.json) 组装本例。保留编辑器为目标工程生成的 manifestVersion、id、functionalBlock、fullInfo、fullName 和类型信息。资源示例见 [AngularJS 示例](angular-examples.md)。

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

### 单表契约迁移检查

逐项核对默认可见列、实际查询投影和更新参数。列表不应包含凭据等敏感值。编辑明确区分保留、修改与清空。单选时才显示行操作。写入成功后优先使用返回标识重新查询，结果未知时先核对，禁止重放写请求。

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
