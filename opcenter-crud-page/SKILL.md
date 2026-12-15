---
name: opcenter-crud-page
description: 开发或修改 Opcenter CRUD 页面，包括 Model-Driven 模块（.mdui）按 Screen 或 contents 按需拆分、单页或单标签编辑与合并，列表跳转主从详情，宿主扩展，以及 AngularJS 十文件 Screen、OData 查询、公开命令、双语资源和工程登记。
---

# 开发 Opcenter CRUD 页面

## 按页面类型选择资料

先确认入口、目标服务、实体与公开命令。优先沿用目标模块的布局与导航约定。只读取当前任务需要的参考资料和页面。

- **Model-Driven 或 .mdui** 先看 [按页面和内容维护模块](references/mdui-pages.md)。简单页直接生成或按 Screen 维护。复杂页先用 [mdui_pages.py](scripts/mdui_pages.py) 的 `list --contents` 查目标页的内容目录，用 `split --contents` 或 `expand` 只展开指定页。只读目标 content 和必要的关联键，查询、控件、动作保留在该 content 内。不要把完整大页面、所有标签或合并结果输出到对话。
- **合并 .mdui** 用 `check` 预览，核对增删、顺序和引用。用 `join --expect-sha256` 指定预览哈希输出新文件。回写前复核源文件和候选文件，改名时同步检查外部跳转、路由、资源与权限。详见[合并与验收](references/mdui-pages.md#合并与验收)。
- **新建模型驱动页** 按需求选 [单表](assets/mdui/single)、[列表跳转详情](assets/mdui/list-detail) 或 [宿主规格明细示例](assets/mdui/specifications)。需要哪个页面才读哪个模板。合并后仅把标准 .mdui 和相关正式资源登记到工程。
- **Model-Driven 明细列表** 新建或复制明细标签时，逐个配置[明细列表工具栏](references/mdui-pages.md#明细列表工具栏)。默认提供模式、排序、分组、快速搜索四项。字段开关和视图设置都放在该明细 content。合并后检查空列表、切换父项和实际 OData 请求。已有页面明确限制的功能按原约定保留。
- **Model-Driven 工程成员** 对合并后的 .mdui 和每份语言资源执行[工程成员检查](references/project-entry.md#模型驱动工程成员)。VS 已打开时优先通过当前项目纳入新文件并保存，逐项核对 MSBuild 和 VS。未连接目标实例时明确写出 VS 未验证，不能依据磁盘、调试页或安装包判定已纳入。
- **工程入口和宿主扩展** 参照 [Project Studio 与模块注册](references/project-entry.md)。已有宿主 .ext 沿用宿主扩展约定，不对它运行 .mdui 拆分脚本。
- **手写 AngularJS** 按下节生成。需要基础控件、表单、树表或嵌入组件示例时才读 [AngularJS 示例](references/angular-examples.md)。
- **菜单缺项或直达提示 Authorization error** 按[菜单和授权排查](references/acceptance.md#菜单和授权排查)分别验证当前调试端口与正式 UI 应用。保留屏幕授权，禁止为显示菜单关闭 `securable`。应用池回收需明确授权。
- **验收** 参照 [业务动作、权限、并发与回读](references/acceptance.md)。区分静态、模拟浏览器和真实账号的验证范围。

## 普通手写 CRUD 页面

先读 [通用模板与验收规则](references/screen-style.md)。本 Skill 自带[十个模板文件](assets/screen)。生成和验收只使用随包资源、目标工程和已确认契约。无需原作者的工程、目录或业务包。空白工程直接使用模板。示例中的 Demo 均为虚构教学名，按需选择对应资料。

1. 生成 module.js、Screen-srv.js 与 list、select、add、edit 四组 HTML/控制器，共十文件。各自注册路由、注入和事件。列表 Canvas@，详情 .select 和 /select/:id，侧栏 property-area-container@。采用同项目命令栏、属性区、sit-property-grid、OP 字段控件及翻译资源。详情必须用 view 模式。
2. 普通列表与详情用公开实体 OData GET，列表采用 ICV 的 serverDataOptions。按 Id 回读，三个写入口按真实公开名调用。没有明确要求时不调用查询命令。使用目标实体集和真实标识，读操作不复用示例写命令。
   表格控件配置全部写在对应页面的控制器 JS。列表的 initGridOptions 在 Screen-list-ctrl.js 内直接定义列、列宽、表头翻译、日期和枚举显示、筛选、排序、分页及选中回调。不要从 dataService 取 columns 或 filters。主从页、弹窗里的表格也由所属页面配置。
   普通十文件模板的 Screen-srv.js 只负责远程调用。仅公开 getAll(options)、create(params)、update(params)、delete(params)，直接返回 OP 请求的 Promise。列表、详情、新增、编辑各自处理结果。详情和回读在所在控制器组装 OData 条件。新增和编辑各自维护控件选项、草稿、输入检查、命令参数和提交状态。可写性检查放在编辑控制器。复用[生成时片段](assets/partials)，不增加运行时公共服务。
3. 从[通用规格示例](assets/crud.example.json)提取结构，按目标公开契约填写独立规格，运行[生成与验收脚本](scripts/screen_crud.py)。[设备台账样例](assets/TestEquipment.json)只用于演示具体业务。生成时自动登记对应 UserInterface.csproj 的 Content，同步脚本、资源、菜单和状态。超出已支持契约时沿用十文件结构，按实际要求改控制器映射与组件，不把样例的停用、原因、版本、权限或字段强加到目标工程。
4. 分开验收磁盘 Content、MSBuild 实际项目项、VS 已加载成员、真实组件交互和 Installer ZIP。明确在 VS 中打开或出现虚线文件时，须用目标解决方案的项目接口核实，未取得时标记未验证。若 VS 已有旧项目状态，优先在正确文件夹调用 ProjectItems.AddFromFile 纳入文件并只保存目标工程，禁止用磁盘或 ZIP 结果替代验证。详见 [项目成员验收](references/screen-style.md#项目成员验收)。

## 协作约定

本 Skill 负责菜单、Screen、普通 UIComponent、控件、草稿和公开服务调用。任务清单打开的执行组件由交互 Task 负责注册、实例参数、暂停和完成，本 Skill 只提供所需的界面片段。独立做普通页面时直接从目标 POM、服务配置和环境元数据取得契约。

先确定入口所在包、宿主、服务短名、发布名、请求和响应字段及回读键。源命令与页面公开名分开记录，缺少整单命令时交回后台。用 `result.data.Succeeded` 判断命令结果，读取集合取 `result.value`。按需交付 UI 工程项和待构建的解决方案，实际构建、部署按请求执行。自定义包、路径和业务操作使用教学名，接入时逐项替换为同一版本工程的真实值。
