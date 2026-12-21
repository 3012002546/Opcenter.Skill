---
name: opcenter-extract-contracts
description: 从 Opcenter Project Studio 功能块、App 或扩展 App 提取实体、Facet、类型与枚举、命令与复合命令、读取函数、事件绑定和已发布入口，定位 C# 实现方法，并按需补全同版本系统参数类型。
---

# 提取 Opcenter 二开契约

**版本核对**　先区分目标平台版本和各包的引用版本。按工程清单匹配 App、宿主和功能块源码，补充元数据时记录其来源版本。升级后用同一公开入口复查别名、参数、响应与 Handler 的对应关系。

## 协作约定

只读分析源工程，报告写到指定输出路径。独立使用时可从一个 App 或扩展 POM 开始。协作时把 PackageKind、来源全名和版本、HostApp、ServiceAppName、PublishedName、请求与响应形状及 Handler 交给读写双方。每个入口沿来源链接核对参数和实现。缺少外部定义、运行订阅或已部署服务信息时单列待核对项。

## 运行

使用 Python 3.10 或更高版本。在本技能目录运行下列命令，路径也可以是绝对路径。每个参数指向一个含模型工程的包目录，或直接指向其 Model 目录。多个功能块分别传入 `--library`。

```sh
python scripts/extract.py --app "<App 目录>" --library "<功能块目录>" --out "<报告路径>.md"
```

- 以 `Model/Project.config` 的 Prefix、Domain、Name 确定来源。实体和 Command 以来源全名区分。App 的链接名和发布别名单独记录。
- 对 ENTITY 字段和 PARAMETERTYPE 成员均识别 11 种系统基础类型：string、tinyint、smallint、int、bigint、decimal、bool、DateTime、Guid、Blob、TimeSpan。报告保留类型拼写、decimal 精度、list of 和显式约束。源码中的 `[@Guid(...)]` 标识模型元素，`AS Guid` 才声明业务字段类型。
- DataModel、Command、Type、Alias、ReadingFunction、Event 中的声明分别定位实体与扩展、请求及响应、枚举与参数成员、发布别名、函数输入输出和事件处理绑定。复合命令保留 Composite 标记，PRECHECK 和 POSTCOMMAND 单列目标。LogicalKey 是模型逻辑键。
- C# 入口索引从同包对应模型的 Handler 项目定位 HandlerEntryPoint，并列出方法体里直接写出的泛型 CallCommand 调用。辅助方法、动态调用或外部程序集中的逻辑，需要沿源码或相同版本的参考资料继续核对。
- 有匹配的系统快照时追加 `--metadata "<App.Remote.metadata>"`。按全名、App 版本及引用模型版本补充外部 ParameterType、Enum、ValueType 的成员；无法匹配的来源保留在未解析清单。部署状态需要对应环境验证。
- `Pom` 对应 FBApp，`PomExtension` 对应 FBExtAp。两者用 POM Domain 推定服务短名，扩展还要核对宿主包及基线、UI 服务配置和宿主 `$metadata`。入口列给出公开名，源定义包含参数、响应和可定位的实现。宿主原有能力和工厂事件订阅需另查。
- 对照输入工程的显式引用版本和提供的源码模型版本。出现不一致时停止生成，先换用匹配版本的输入，防止误用历史报告。版本缺失需人工核对。包清单、ZIP 及部署版本另行确认。
- 查看报告开头的数量与来源分布，抽查一个实体链接、一个发布命令和一个使用外部类型的字段。交付时说明提取范围及未解析数量。

## 内置示例：原因代码与独立的集合命令

在临时副本根目录执行以下 Python，再运行提取命令。原因代码和页面采用同一套读写契约。另设批量命令演示集合输出和故意缺失的外部依赖。

```python
from pathlib import Path

def model(folder, name, domain, kind):
    base = Path(folder) / "Model"
    base.mkdir(parents=True, exist_ok=True)
    config = (f"<DSL><Project><Prefix>Demo</Prefix><Domain>{domain}</Domain>"
              f"<Name>{name}</Name><ProjectKind>{kind}</ProjectKind>"
              "<Version>01.00.00</Version></Project></DSL>")
    (base / "Project.config").write_text(config, encoding="utf-8")
    return base

def declare(base, area, text):
    folder = base / area
    folder.mkdir(exist_ok=True)
    (folder / (area + ".ul")).write_text("VERSION '01.14'\n" + text, encoding="utf-8")

library = model("ReasonFB", "Reason.OPModel", "OperationalData", "Library")
app = model("ReasonApp", "ReasonApp.POMModel", "ReasonApp", "Pom")
declare(library, "DataModel", """[Securable]
ENTITY Reason
WITH
    [LogicalKey]
    [Mandatory]
    [Length = 64]
    NId AS string
    [Mandatory]
    [Length = 128]
    Name AS string
""")
declare(library, "Command", """[Protected]
COMMAND CreateReason
WITH
    [Length = 64]
    NId AS string
    [Length = 128]
    Name AS string
RESPONSE
    Id AS Guid

[Protected]
COMMAND RenameReason
WITH
    Id AS Guid
    [Length = 128]
    Name AS string

[Protected]
COMMAND DeleteReason
WITH
    Id AS Guid

[Protected]
COMMAND ImportQuantities
WITH
    [Optional]
    Amount AS Vendor.Reference.UoM.RFModel.Types.Quantity
RESPONSE
    Ids AS list of Guid
""")
declare(app, "DataModel", """ENTITYLINK Reason TO Demo.OperationalData.Reason.OPModel.DataModel.Reason
""")
declare(app, "Alias", """PUBLISH COMMAND Demo.OperationalData.Reason.OPModel.Commands.CreateReason AS AddReason
PUBLISH COMMAND Demo.OperationalData.Reason.OPModel.Commands.RenameReason AS EditReason
PUBLISH COMMAND Demo.OperationalData.Reason.OPModel.Commands.DeleteReason AS RemoveReason
PUBLISH COMMAND Demo.OperationalData.Reason.OPModel.Commands.ImportQuantities AS AddQuantities
""")
```

将这两个新建目录作为输入传给随 Skill 提供的提取器：

```sh
python scripts/extract.py --library ReasonFB --app ReasonApp --out reason-contracts.md
```

预期 1 个实体、4 个源命令和 4 个发布名。服务 `ReasonApp` 的 `AddReason(NId, Name)` 返回单个 Id，`EditReason(Id, Name)` 和 `RemoveReason(Id)` 无自定义输出。独立的 `AddQuantities` 返回 Ids 集合。未解析引用只有 `ImportQuantities.Amount` 的外部类型。样例只生成 UL 和项目配置，未提供 C# 实现。
