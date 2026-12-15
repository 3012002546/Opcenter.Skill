# 实体字段与读写交接

**通用规则：** 向页面交接时，分别列出实体业务字段、继承的只读字段、各写命令的额外输入和公开别名。新增字段要从写模型逐项核对到 POM、OData、命令参数及写后回读。操作原因和预期版本若仅用于命令，不应追加到实体或 OData 选择列中。已有版本格式与新格式分别做成功、过期和缺失测试。

**设计建议：** 删除行为按每个实体的契约交接。停用后按原 Id 回读启用标记和业务状态。若主从契约规定有明细时禁止删除，则服务端在一致性边界内校验子项，分别验证非空主项被拒、删除明细、空主项删除和独立启停。不要把设备示例的停用规则套到整张主从表。

## 提交给建模者的结果

1. 对照需求表、现有模型、域和继承接口，先列出系统属性，再列业务字段。Id、AId、系统时间、冻结、删除、并发、隔离属性的来源要能定位。发现同名或语义冲突时先查真实类型与生成规则，不把同名字段直接写入 UL。
2. 模型生成后，用全新 Windows PowerShell 5.1 进程加载可信的同版本程序集。按需要传入 -PlatformBin 和 -Dependency 补齐依赖。读取公开模型时指定 PublicAssembly、PublicType。仅有写模型时省略这两个参数，明确公开模型尚未验证。
3. 部署后从有权访问目标 App 的会话取得 OData v4 的 $metadata，保存到测试临时目录。传入 -Metadata 与 -EntitySet。脚本解析实体集、类型别名和 BaseType 的结构属性。还要用实际 GET 验证可见性、权限和时间精度。未提供元数据时报告 Unverified。

```powershell
$example = Get-Content ./assets/TestEquipment.json -Raw -Encoding UTF8 | ConvertFrom-Json
$opts = @{
    WriteAssembly = $modelDll
    WriteType = $example.WriteType
    PublicAssembly = $publicDll
    PublicType = $example.PublicType
    ProposedField = @('Id','NextServiceDate')
}
$fields = & ./scripts/Get-OpEntityFields.ps1 @opts
$fields | ConvertTo-Json -Depth 6
# 有真实元数据时，将下行中的 $metadataFile 指向其路径
# & ./scripts/Get-OpEntityFields.ps1 @opts -Metadata $metadataFile -EntitySet $example.EntitySet -FailOnConflict
```

- ProposedField 只传本次准备新增的名称。-FailOnConflict 在输出后拒绝同名属性，包括大小写变化。已存在的业务字段要核对复用。未解析的 CLR 类型应补依赖，不能据此臆造列类型。Nullable 为 CLR 值类型信息，引用类型和数据库约束需要另查。PublicSetter 只表示 CLR setter，鉴权及业务可修改范围以服务端契约为准。
- 报告格式为字段名、Write/ Public 声明来源、CLR 类型、可空、setter、EDM 类型与 Nullable、实测 GET、允许写入的命令、差异处置。按字段白名单映射，绝不把整个 OData 实体传入命令。
- [TestEquipment 示例](../assets/TestEquipment.json) 的 IsEnabled=false 只表示本业务停用，保留原 Status 和设备记录。本例按 Id 回读，将原始 LastUpdatedOn 加 t: 前缀后传给 ExpectedVersion。只有 Handler 已明确支持这个格式才适用，不能自行截断时间或改造其他项目。若时间戳更新粒度不够，先评估服务端原子版本控制，不能跳过并发检查。

## 验收

运行 [Test-OpEntityFields.ps1](../scripts/Test-OpEntityFields.ps1) 验证写模型接口继承、公开模型基类、CLR Nullable、EDM 别名、未验证状态和重名阻断。另按实际工程复核以下行为。

- 重建后无重复定义，保留授权、隔离、审计。普通 CRUD 读取无额外业务写入，实体链接、命令别名、编译程序集和包内清单匹配。
- 验证必填、唯一键、显式 false、零值、可空字段、业务状态、冻结和权限拒绝。记录修改是全量替换还是局部变更，按此决定是否发送空值。
- 两个会话读取同一行。A 提交后 B 用旧版本更新和删除应失败。检查数据库冲突、原因与操作者记录、重复请求、提交后失联、停用后保留及回读。未部署时将未验证项明确列出。
