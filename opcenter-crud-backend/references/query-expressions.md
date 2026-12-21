# Opcenter 查询表达式与执行位置

**通用规则：** 先确定每一步由谁执行。`Query` 和 `ProjectionQuery` 后面的 LINQ 通常在枚举、`Any`、`SingleOrDefault`、`ToList` 或 OData 读取结果时才执行。调试时在这些位置报错，先回看整条链。不要由某个 EF 版本支持某种写法，推定当前 SDK 和投影数据源也支持。

## 先把条件拆开

| 看到的写法 | 改法 |
|---|---|
| `x.NId == command.NId.Trim()`、`x.Id == Guid.Parse(text)` | 先判空、校验并转换输入。转换失败按输入错误处理。再比较字段与局部变量。 |
| `x.Name.ToLower() == key`、`string.Equals(x.Name, key, StringComparison.OrdinalIgnoreCase)` | 确认大小写、空值和排序规则。能按已规范化的字段比较时才直接比较。不能为了翻译改变匹配语义。 |
| `x.CreatedOn.Date == day.Date` | 先按确认的时区和字段类型算出起止值。用 `Where(x => x.CreatedOn >= start).Where(x => x.CreatedOn < end)`，验证跨日边界。 |
| `!hasFilter \|\| x.NId == nid` | 查询外用 `if (hasFilter)` 增加条件。授权范围、租户、父键等必需条件不能随可选输入一起取消。 |
| `x => rules[x.Code]`、`x => Check(x)`、`Select` 内再次查询平台 | 与行无关的值先算好。依赖行的计算见下例。不要在循环里逐行补查。 |
| 多层导航、多个集合 `Include`、嵌套 `Any`、`GroupBy` 后取组内首行 | 优先使用已生成的外键和直接字段。确认关联基数、数据源和实际 SQL。需要复杂关联时评估独立读模型。 |
| `keys.Contains(x.Id)`、`x.Name.Contains(term)` | 前者是集合成员判断，后者是子串查找。分别验证翻译、空值语义及执行成本。集合先去空、去重、限量，空集直接返回空结果。 |

跨库投影需要 OR 时，不能用两个 `Where` 代替。若两条查询各自有界且业务允许分次读，两个分支都要保留相同权限和归属条件，再按实体键合并去重、统一排序、计数和分页。要求一致快照或结果可能很大时，改用目标平台验证过的服务端查询或读模型。

## 例一　可组合的服务端查询

**设计建议：** 假设已授权读取指定登记单，行号下限为可选的 `int?`。先组合条件，再排序和映射。`sheetId` 来自校验过的请求。输出类型、字段和 `Platform` 与 [ReadEntryLines 示例](../SKILL.md#首次开发保存一张登记单并回读明细)使用相同约定。

```csharp
var query = Platform.ProjectionQuery<AppRead.EntryLine>()
    .Where(line => line.Sheet_Id == sheetId);
if (minPosition.HasValue)
{
    var minimum = minPosition.Value;
    query = query.Where(line => line.Position >= minimum);
}
var rows = query.OrderBy(line => line.Position).ThenBy(line => line.Id)
    .Select(line => new ReadEntryLines.FunctionResponse()
    {
        SheetId = sheetId,
        LineId = line.Id,
        Position = line.Position,
        Label = line.Label
    });
return new FunctionResponse<ReadEntryLines.FunctionResponse>() { Data = rows };
```

对需要 OData 继续处理的列表，保留提供程序的 `IQueryable`。`ToList().AsQueryable()` 会让后续筛选、计数和分页在内存执行。`AsEnumerable()` 本身不立即取数，但后续的普通 LINQ 会改用内存操作。不要把未执行的事务查询传给其他任务。

## 例二　小范围数据确需逐行处理

**设计建议：** 以下用于命令内检查单张已授权登记单，演示按本地规则比对标签。假设约定忽略首尾空格且使用序号比较。200 是示例保护值，依据实际数据量设定。这个场景只需要一个布尔结果。

```csharp
// 输入 expectedLabel 已校验非空。
var expected = expectedLabel.Trim();
var limit = 200;
var fetchCount = limit + 1;
var labels = platform.Query<IEntryLine>()
    .Where(line => line.Sheet_Id == sheetId)
    .OrderBy(line => line.Id)
    .Take(fetchCount)
    .Select(line => line.Label)
    .ToList();
if (labels.Count > limit)
{
    throw new System.InvalidOperationException("候选行超过示例处理上限。");
}
var matched = labels.Any(label =>
    string.Equals(label?.Trim(), expected, StringComparison.Ordinal));
```

确认事务接口确有 `Sheet_Id`。超限时按入口的错误契约处理，不能截取部分数据后报告成功或无匹配。这里的 `Take` 用于检测超限，不是业务分页。若用内存规则决定哪些行入选，必须对完整的有界候选集处理后再计数和分页。仅做显示格式化时可以在分页后处理。

## 复核与验收

从 Skill 根目录执行，`$changedSources` 为待查的 C# 文件路径数组。自检时可先传 `'./assets/command-extensions'`。

```powershell
& ./scripts/Test-OpHandlerStyle.ps1 -Path $changedSources -ReviewQueries -ReportOnly
```

- `QueryParameter` 提醒先取出 `command`、`readingFunction`、`row` 或系统时间的成员值。`QueryExpression` 提醒检查方法调用和索引器。`ProjectionCondition` 提醒确认组合条件是否跨库。
- 这是可选的语法提示。只追踪从 `platform.Query` 或 `Platform.ProjectionQuery` 等平台入口直接串联的常见方法，遇到物化、`AsEnumerable` 或终结操作即停止。拆到变量后再追加的条件、查询语法、封装方法和别名需人工复核。命中项可能可以翻译，零命中也不能证明运行成功。
- 在目标环境实际枚举查询或请求 Reading Function。至少覆盖空值、无匹配、多匹配、无权、跨父记录、超限和重复排序值。对照有无 `$filter` 和 `$orderby` 的结果，核对总数及连续两页的键。能查看 SQL 或跟踪时，检查下推的过滤与分页、选取列、往返次数和取回行数。
