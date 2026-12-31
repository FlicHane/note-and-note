# 桌面组件模式与液态玻璃视觉 设计文档

- 日期：2027-01-01
- 状态：已与贡献者（ASUKA3-33）确认设计方向，待实现
- 目标 PR：拆分为两个，PR1（桌面组件模式）→ PR2（液态玻璃视觉）

## 1. 背景与目标

用户希望 Note and Note 拥有两项能力：

1. **桌面组件模式**：窗口像 macOS 桌面小组件一样贴靠屏幕一侧常驻，可配置显示的白板与尺寸。
2. **液态玻璃视觉**：仅组件模式下启用——窗口背景变为系统级磨砂玻璃（透出桌面），内部卡片与表面获得玻璃质感。

非目标（明确排除）：

- 真折射渲染（见第 6 节"未来增强"）
- 窗口嵌入桌面图标层（WorkerW 方案，见第 6 节）
- 正常模式的任何视觉变化

## 2. 需求决策记录

| 决策点 | 结论 |
|---|---|
| 玻璃范围 | 窗口背景玻璃化 + 内部卡片玻璃质感，两者都要 |
| 组件模式内容 | 可配置：选择显示的白板、窗口尺寸 |
| 窗口层级 | 置底 / 置顶两种都提供，设置中可切换 |
| 玻璃启用时机 | 仅组件模式；正常模式保持现有实色外观不变 |
| 组件模式视图 | 复用完整白板 UI（缩小、可编辑），不单独做组件视图 |

## 3. 技术选型

| 依赖 | 版本 | 用途 | 许可 |
|---|---|---|---|
| window_manager | ^0.7.2 | 无边框、贴靠定位、置底/置顶、跳过任务栏 | MIT |
| flutter_acrylic | ^1.1.4 | 组件模式窗口背景 Acrylic 磨砂（透桌面） | MIT |

真折射类包 `liquid_glass_renderer`（1.0.0-dev.3）不支持 Windows，仅借鉴其 FakeGlass 降级思路自绘玻璃质感。

## 4. PR1：桌面组件模式

### 4.1 新增组件（遵循 data/state/ui 分层）

| 层 | 文件 | 职责 |
|---|---|---|
| data | `lib/data/widget_mode_config_store.dart` | 持久化配置：白板 ID、窗口尺寸、贴靠边（左/右）、层级（置顶/置底）。仿照 `ViewportStateStore`，JSON 存于 support 目录 |
| state | `lib/state/widget_mode_controller.dart` | 模式状态机（正常/组件）、持有配置、封装全部 window_manager 调用、暴露 `enterWidgetMode()` / `exitWidgetMode()` |
| ui | `lib/ui/widget_mode_settings.dart` | 设置区块：选白板、调尺寸、选贴靠边、置顶/置底开关，复用 `fluent_*` 组件 |
| ui | `lib/ui/widget_mode_toolbar.dart` | 组件模式下 hover 窗口边缘出现的迷你工具条，含"退出组件模式"按钮 |

### 4.2 行为流程

1. 入口：`board_menu.dart` 新增"桌面组件模式"菜单项
2. 进入：记录当前窗口位置与尺寸 → 应用配置（无边框、缩小、贴靠左或右边缘、跳过任务栏、置底或置顶）
3. 运行：完整白板 UI 缩小显示，可正常编辑
4. 退出：通过迷你工具条按钮，恢复进入前的窗口位置、尺寸与标题栏

### 4.3 错误处理

- window_manager 初始化失败：降级为普通窗口，`fluent_dialog` 提示
- 配置文件损坏：回退默认值（右贴靠、360×520、置底）
- 显示器配置变化（分辨率/多屏切换）：贴靠位置在下次进入时重新计算，运行中不追踪

### 4.4 测试

- `widget_mode_config_store`、`widget_mode_controller`：单元测试（含配置损坏回退）
- 窗口原生行为不进 widget 测试，手动验证

## 5. PR2：液态玻璃视觉（仅组件模式启用）

### 5.1 玻璃底（窗口背景）

- `main.dart` 中 `Window.initialize()` 一次
- 进入组件模式：`Window.setEffect(effect: WindowEffect.acrylic)` + Flutter 背景透明
- 退出组件模式：还原实色背景
- 降级策略：Acrylic 不支持或异常时降级 `WindowEffect.transparent`，再不行回退实色

### 5.2 玻璃卡片（自绘）

| 文件 | 职责 |
|---|---|
| `lib/ui/glass/glass_style.dart` | 玻璃 token：磨砂强度、高光/暗边渐变，取色自 `app_palette.dart`，覆盖明暗主题 |
| `lib/ui/glass/glass_border.dart` | `ClipRRect` + `BackdropFilter` 磨砂 + 顶部亮/底部暗的内描边渐变，模拟玻璃斜面受光 |
| `lib/ui/glass/glass.dart` | 总开关 `Glass.enabled`（由 `WidgetModeController` 驱动）；关闭时零开销直通，不建滤镜层 |

接入点：`card_widget.dart` 与 `fluent_surface.dart` 的表面材质包裹可选 `Glass`。正常模式视觉零变化。

### 5.3 性能

BackdropFilter 有合成开销；组件模式窗口小、卡片有限，预期可接受。若卡顿，后续将磨砂限定为 hover/选中卡片（列为可调参数，不在本 PR 范围）。

### 5.4 测试

- `GlassBorder` / `Glass`：widget 测试验证关闭状态不产生 BackdropFilter 层
- 视觉效果手动截图验证

## 6. 未来增强（本设计不做，留档）

### 6.1 真折射液态玻璃

- 现状：真折射需 `flutter_gpu`（实验性）+ Impeller；`liquid_glass_renderer` 依赖它且明确不支持 Windows，为硬阻塞
- 可行路径：Flutter 3.27+ 的 `ImageFilter.shader` 允许以自定义 fragment shader 作为背景滤镜，可在 Windows 上近似模拟折射感（扭曲透过的磨砂内容）。为"近似"而非真折射，且性能风险高
- 触发条件：flutter_gpu 支持 Windows，或项目愿意投入 shader 工程做近似折射
- 建议形态：独立 PR，用 shader 替换 `glass_border.dart` 内部实现，对外接口不变

### 6.2 深度桌面融合（WorkerW）

- 用 Win32 `Progman/WorkerW` 把窗口放到壁纸之上、桌面图标之下，实现"真正的桌面一部分"
- 已知代价：交互（点击、拖动）处理复杂，不同 Windows 版本行为差异大
- 触发条件：用户对置底方案不满意且有强需求时再评估

## 7. 风险与开放问题

- window_manager 0.7.x 为新 major（nativeapi 重写），需在 PR1 开发初期确认 API 实际行为与文档一致，如遇 bug 评估回退 0.5.x legacy API
- flutter_acrylic 已两年未更新，Windows 11 25H2 兼容性需实测；不兼容则在本 PR 内以 `WindowEffect.transparent` 兜底
- 两个新包均含原生代码，会增加构建时间与维护面；作者若介意依赖数量，PR1 可先不依赖 window_manager，改在 runner C++ 中加最小窗口控制通道（备选方案，实现前与维护者确认）
