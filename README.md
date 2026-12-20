<p align="center">
  <img src="./docs/banner.png" alt="LumiKit 集萤" width="100%" />
</p>

<h1 align="center">集萤 · LumiKit</h1>

<p align="center">
  <strong>HarmonyOS 原生、本地优先的个人工具工作台 · PDF / 压缩 / 表格分析 / 材料包 / 生态联动</strong>
</p>

<p align="center">
  <strong>简体中文</strong> · <a href="./README.en.md">English</a>
</p>

<p align="center">
  <a href="https://appgallery.huawei.com/app/detail?id=com.lovexjy.LumiKit&channelId=SHARE&source=appshare"><img src="https://img.shields.io/badge/AppGallery-%E5%8D%8E%E4%B8%BA%E5%BA%94%E7%94%A8%E5%B8%82%E5%9C%BA-CF0A2C?style=flat-square" alt="华为应用市场" /></a>
  <a href="https://github.com/peryixing-lab/LumiKit/releases/latest"><img src="https://img.shields.io/github/v/release/peryixing-lab/LumiKit?style=flat-square&label=Release&color=2563EB" alt="Latest Release" /></a>
  <img src="https://img.shields.io/badge/HarmonyOS-API%2026%20%C2%B7%20Zero%20Network-111111?style=flat-square" alt="HarmonyOS API 26 Zero Network" />
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MITNC--1.0-blue.svg?style=flat-square" alt="MITNC-1.0" /></a>
</p>

<p align="center">
  <a href="https://appgallery.huawei.com/app/detail?id=com.lovexjy.LumiKit&channelId=SHARE&source=appshare"><strong>华为应用市场下载</strong></a> ·
  <a href="#界面预览">界面预览</a> ·
  <a href="#这个工作台能帮你搞定什么">核心功能</a> ·
  <a href="#安装与使用">安装与使用</a> ·
  <a href="#从源码构建与测试">源码构建</a> ·
  <a href="#项目结构">项目结构</a> ·
  <a href="#许可协议">许可协议</a>
</p>

---

> HarmonyOS 原生、本地优先的个人工具工作台——把 PDF、压缩转码、表格分析、物品资产、本地表单、开发者常用转换与「材料包」一次装进手机、平板和 2in1 设备，零网络权限、零多余干扰。

日常处理临时文件、图片、表格和开发小数据，往往得在七八个软件和网页之间反复倒腾：

- 拼几张截图成 PDF、压缩照片控制交付体积，或者把 CSV / XLSX 清洗分组成图表，总怕传到第三方在线网站泄密；
- 管理个人物品保修、收集本地表单答卷或梳理办事前要提交的证件文件清单，经常找不到一个支持批量检查缺项、格式化命名导出且不联网的工具；
- 程序员顺手校验 JSON、算 SHA-256、做行级文本 Diff 或 Base64 编解码，也希望就在本机原生应用里秒开秒用。

**`集萤（LumiKit）`** 面向 **HarmonyOS（SDK `26.0.1`）** 原生构建，不申请网络、广泛存储或后台剪贴板读取权限，并支持与 [知萤 LexiNote](https://github.com/peryixing-lab/LexiNote)（`1.2.0+`）、[词萤 LexiGlow](https://github.com/peryixing-lab/LexiGlow)（`1.3.0+`）进行本机工作流联动。

---

## 界面预览

<p align="center">
  <img src="docs/screenshots/phone-home.jpg" width="210" alt="集萤首页" />
  <img src="docs/screenshots/phone-tools.jpg" width="210" alt="集萤工具页" />
  <img src="docs/screenshots/phone-profile.jpg" width="210" alt="集萤设置页" />
</p>

---

## 这个工作台能帮你搞定什么？

| 模块 | 核心能力 |
| :--- | :--- |
| **应用框架与导航** | 首页 / 工具 / 记录 / 我的四大页签，`28` 个工具检索及文件/物品/表单统一搜索；手机底部导航与平板/2in1 顶部导航自适应；渐进模糊标题与 `ImmersiveMaterial` 悬浮底栏；支持浅色/深色/跟随系统及减少动态效果；工具页右上角自带「使用教程」，「我的 → 使用说明」含 `9` 个分类检索 |
| **PDF 工具** | 原生 PDF Kit 预览、结构合并、逐页拆分、指定页提取、转 PNG、图片转 A4 PDF、图像压缩与目标体积控制、缩略图排序/旋转/删除、文字水印、手写签名、打开密码与进度取消 |
| **图片与格式转换** | 最多 `20` 张静态图独立压缩（JPEG / WebP、质量/最大宽度/目标体积，保留原图）；图片批量尺寸/质量转码；CSV ↔ JSON、TXT ↔ Markdown（纯文本） |
| **材料包与共享工作区** | 创建个人材料清单，逐项检查格式与大小并保存无绑定模板；一键按清单项命名导出副本、系统分享、打包 ZIP 或合并图片/PDF；工作区支持多选、标签/集合整理、回收站恢复及「原件 / 中间结果 / 最终成果」筛选 |
| **物品管理** | 增删改查、自定义分类、品牌型号、价格、购买与保修、借出归还、归档、附件复用、拍照/OCR 识别购买凭证填表，及本机保修/归还日程提醒 |
| **本地表单** | `9` 种字段（必填、默认值、说明、拖拽/按钮排序）、`3` 类模板、自动草稿、填报分离，支持 JSON Schema / CSV 模板 / CSV 与 JSON 答卷 / 空白与已填 PDF 导出 |
| **开发者工具** | JSON 校验/格式化/压缩、UTF-8 Base64、URL 编解码、秒/毫秒时间戳、SHA-256、UUID、HEX / RGB / HSL、逐行 Diff、正则匹配与 Markdown 原生预览，支持系统安全 PasteButton 显式粘贴 |
| **表格分析** | CSV / XLSX 后台解析、分页预览、排序筛选、空值/去重、数值统计与分组、`4` 类图表及 `1200 × 900` PNG 导出、清洗/分组导出与分析项目保存 |
| **生态联动** | 与知萤、词萤本地联动：OCR 文字一键生成双链笔记或发送伴读；数据分析、物品档案与表单答卷可整理为知萤笔记并支持从笔记跳回集萤 |
| **本地存储与完整备份** | 基于 HarmonyOS RDB 与 Preferences 串行原子提交、支持中断恢复；`.lumibak` 完整备份涵盖工作区文件实体、材料包、清单模板、集合、流程预设与回收站并带 CRC32 校验 |

> **隐私边界**：应用不申请网络、广泛存储或被动剪贴板权限；所有数据默认存于设备本地，开发者文本草稿默认关闭，操作记录可自由关闭。

---

## 版本演进

### 2.0.0 · 文档扫描、PDF 签署与知萤联动

- 支持在兼容设备上自动裁边、矫正和增强扫描件，可保存为图片或 PDF。PDF 支持文字水印、手写签名和打开密码，另存副本并保留原件。
- 材料包可按清单要求转换格式或尝试压缩文件。桌面卡片和应用图标快捷菜单可直接打开常用工具。
- 通过知萤 2.1 打开文档扫描或图片文字识别后，可将结果插回原笔记。扫描件按原顺序分批发送，每次最多 8 个附件，每批也可单独保存为一篇笔记。
- 数据分析报告可附带 1200 × 900 分组统计图和 Mermaid 饼图。同名工作区文件和不同工作表分别生成同步标识，笔记标题附带来源编号，避免知萤按同名标题合并。
- 知萤使用 `source_key` 匹配笔记。同步区由 `<!-- lumikit://sync/start -->` 和 `<!-- lumikit://sync/end -->` 标记。再次同步时更新区内内容，请将个人批注和双链写在区外。

[查看应用商店更新说明](docs/releases/2.0.0.md)

### 历史版本

- **`1.3.0 · 材料备齐，一次交付`**：新增与知萤（`1.2.0+`）/ 词萤（`1.3.0+`）联动、新增「材料包」与无绑定清单模板、支持多文件批量导出/系统分享（临时缓存可从「我的 → 清理临时缓存」清理）与 ZIP 打包、工作区批量筛选与成果角色分类、全局文件搜索覆盖标签与集合、完整备份纳入材料包与模板。详见 [1.3.0 版本说明](docs/releases/1.3.0.md)（`1.3.1` 规划中的批量 OCR 与正文检索尚未纳入本版）。
- **`1.2.0 · 小事，一次办好`**：新增独立「图片压缩」、首页「提交材料」「截图整理成 PDF」快捷流程与预设复用、重命名映射、删除保护、以及购买凭证 OCR 录入辅助。详见 [1.2.0 版本说明](docs/releases/1.2.0.md)。

<details>
<summary>展开查看：1.3.0 与 1.2.0 完整更新条目及重要技术边界</summary>

### 完整版本更新细节

- **1.3.0**：
  - 与知萤、词萤联动：OCR 文字可生成双链笔记或发送至伴读；数据分析、物品档案和表单答卷可整理为知萤笔记并从笔记返回集萤。
  - 材料包与交付：逐项关联文件与缺项/格式/大小检查；批量导出、系统分享、打包 ZIP 或合并图片/PDF 时按清单项命名副本、保留原件；同名自动编号；支持长按多选、全选当前筛选、批量标签/集合、回收恢复与原件/中间结果/最终成果筛选；从其他应用分享进集萤后可先选择处理目的；完整备份分别展示本机生成与导出状态，取消后可继续导出原备份。
- **1.2.0**：
  - 独立「图片压缩」最多处理 20 张静态图，跳过无法进一步缩小的图片；文件工具保留非敏感参数与页序草稿（密码、识别正文与粘贴正文不进续接记录，文本转换需重填正文）。
  - 固定流程按「选择 → 生成 → 整理 → 大小检查 → 分享」推进（压缩未达标不标为最终成果）；回收站需永久删除才释放空间；购买凭证 OCR 只在核对后填充空白字段、不推断保修期。

### 重要边界说明（1.3.0）

- **材料包与批处理上限**：最多 30 个材料包、每包最多 20 项、清单模板最多 30 个（检查仅核对用户自填格式/大小要求，模板不记路径，解绑或删清单不删原文件）；每批最多 100 个文件、导出/分享/打包总量上限 `500 MB`；部分失败会反馈成功数与原因且保留原件，切换工作区筛选会清空选择；分享命名副本存于临时缓存供系统接收方异步读取。
- **PDF 能力边界**：合并使用原生结构插入，因 SDK 不复制链接与批注，检测到含批注的源文件时拒绝合并以防静默丢失；拆分/提取保留选中页结构。PDF 图像压缩最多 200 页、最多四轮质量/尺寸尝试，输出静态未加密副本且体积未减小则拒绝输出；页面整理最多 200 页。
- **图片、表格与文本上限**：图片解码与 HEIC 能力依赖具体设备，WebP/JPEG 由系统 Image Kit 编码。导入文件上限 `100 MB`，文本 `4 MB`，CSV `20,000 行 / 100 列`；CSV 保留字符串和前导零，JSON 转 CSV 仅支持扁平对象数组（嵌套结构拒绝），表单导出 CSV 对潜在公式文本加安全前缀。XLSX 原文件上限 `20 MB`（内部单项 `12 MB` / 总解压 `32 MB` / 最多 `30` 张工作表），按固定缓冲解压和 CRC 校验不展开路径，支持读取已保存公式值但不执行公式；暂不提供 XLS、Office 转 PDF、XML → JSON 和 PDF 正文编辑。
- **OCR、物品提醒与表单**：图片 OCR 依赖 Core Vision Kit（不将模拟器服务异常计为成功）；物品保修/归还系统提醒仅预约未来日期上午 9 点且随修改/归还/归档/删除联动；表单仅限本机填写（暂未提供云端问卷与在线收集），保存最近一份未完成草稿，表单 PDF 最多支持 `150` 字段 / `30,000` 字符 / `40` 页。
- **完整备份（`.lumibak`）**：文件实体上限 `1 GB`（资料元数据上限 `4 MB`，兼容旧版 JSON 备份），逐项 CRC32 校验，缺失附件时提示修复；恢复会替换备份对应业务模块并自动留下恢复前资料快照，开发者草稿、系统提醒 ID 与任务状态不进入备份。
- **设备验证提醒**：picker 授权、系统分享、重启持久化、PDF / Image Kit、外接键盘、折叠屏、自由窗口与长期内存行为仍需真机验收，单元测试不能替代实机验证。

</details>

---

## 安装与使用

- **华为应用市场（推荐）**：直接前往 [华为应用市场 · 集萤 LumiKit](https://appgallery.huawei.com/app/detail?id=com.lovexjy.LumiKit&channelId=SHARE&source=appshare) 获取官方签名正式版。
- **GitHub Releases**：也可前往 [Releases](https://github.com/peryixing-lab/LumiKit/releases/latest) 查看版本发布说明与归档。
- **生态联动**：配合 [知萤 LexiNote](https://github.com/peryixing-lab/LexiNote)（`1.2.0+`）与 [词萤 LexiGlow](https://github.com/peryixing-lab/LexiGlow)（`1.3.0+`）即可在设备本机启用跨应用联动。

---

## 从源码构建与测试

使用 **DevEco Studio** 打开仓库根目录等待同步后运行 `entry` 即可（目标 SDK 为 **`26.0.1`**，兼容 **`26.0.0`**；公开配置不含个人签名，构建前请在 **Project Structure → Signing Configs** 配置个人调试签名，勿将证书或本机路径提交到仓库）：

```sh
./scripts/build.sh
./scripts/test.sh
```

- **构建产物**：位于 `entry/build/default/outputs/default/`（有签名配置生成 `entry-default-signed.hap`，否则为 `entry-default-unsigned.hap`）；默认读取 `/Applications/DevEco-Studio.app`，可通过 `DEVECO_APP_PATH` 覆写路径，测试脚本可通过 `LUMI_NODE_BIN` 指定 Node.js。
- **自动化测试覆盖**：`./scripts/test.sh` 使用 SDK 替身校验开发者工具、CSV、物品表单、PDF 排版、RDB 事务与写队列恢复、工作台、图片压缩、材料包、元数据搜索、批量交付、命名副本、取消与备份导出边界。

---

## 项目结构

| 路径 | 说明 |
| :--- | :--- |
| [`entry/src/main/ets/pages/Index.ets`](entry/src/main/ets/pages/Index.ets) | 四个主页面框架、导航与功能装配 |
| [`components`](entry/src/main/ets/components) | 统一图标体系与带能力降级的系统材质导航组件 |
| [`core`](entry/src/main/ets/core) | 工具注册中心、RDB / Preferences 存储、文件管理与导入导出 |
| [`features`](entry/src/main/ets/features) | `workbench` / `developer` / `files` / `inventory` / `forms` / `analytics` 业务模块 |
| [`resources/base`](entry/src/main/resources/base) · [`resources/dark`](entry/src/main/resources/dark) | 蓝白与深蓝主题视觉资源 |
| [`docs/brand/LumiKit-1024.png`](docs/brand/LumiKit-1024.png) | `1024 × 1024` 应用图标（可编辑 SVG 位于媒体资源中） |
| [`scripts/`](scripts/) | `build.sh` 与 `test.sh` 构建验证脚本 |

---

## 许可协议

本项目采用 [MITNC-1.0](LICENSE)，第三方依赖及系统组件的原有许可证不受影响。

该许可不向 Anthropic 及第 2 条列明的其他主体授予权利。再分发时须保留版权声明、许可声明和第 2 条。
