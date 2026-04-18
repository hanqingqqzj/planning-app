# Tracking

Tracking 是一个基于 `SwiftUI + PlannerCore` 的任务规划应用，支持“当天 / 总览 / 任务历史 / 任务集”协同工作流，并和系统日历进行双向同步。

## 功能概览

### 1) PlannerCore（可独立测试的核心包）
- 领域模型：`Task / TaskInstance / BusyBlock / ExecutionLog`
- 持久化：`PlannerRepository` + InMemory + File(JSON 原子写入)
- 排程：冲突检测、顺延、空档重排
- 状态机：start / snooze / skip / emergency / noResponse
- 通知规划：72 小时窗口、最多 64 条请求
- 执行记录与统计聚合：分类占比、15 分钟桶、时长分布

### 2) Tracking App（iOS）
- 页面结构：
  - 当天：任务卡片、开始/完成/延后、编辑模式、拖动重排
  - 总览：月历网格 + 当日任务明细
  - 任务历史：按任务集分组、折叠、置顶、快速添加
  - 任务集：颜色、备注、自定义分类
- 任务编辑：统一编辑弹窗（新增/编辑共用）
- 重复规则：Never / Daily / Weekly / 2 Weeks / Monthly / Yearly / Custom（weekly/monthly + interval + weekdays）
- 日历同步：
  - 手动“从日历同步”
  - 前台每 10 分钟自动拉取并反向同步到 App
  - App 内任务变更可回写系统日历
- 通知：应用内申请权限，系统通知 + 震动
- 完成反馈：语音播报 + “继续 / 休息5分钟 / X”后续动作
- 每日总结：任务集饼图、预计/实际时长、误差评级

## 目录结构

```text
app2/
├─ Sources/PlannerCore/               # 核心业务库（SPM）
├─ Tests/PlannerCoreTests/            # 核心单测
├─ PlannerApp/                        # iOS 应用
│  ├─ Models/
│  ├─ ViewModels/
│  ├─ Views/
│  │  ├─ Pages/
│  │  ├─ Sheets/
│  │  └─ Extensions/
│  ├─ CalendarSync/
│  ├─ Notifications/
│  ├─ Feedback/
│  └─ Persistence/
├─ PlannerAppTests/
├─ project.yml                        # XcodeGen 配置
├─ Package.swift
└─ .github/workflows/ci.yml
```

## 本地运行

### 环境要求
- Xcode `26.2`
- iOS SDK `26.2`
- iOS Deployment Target（App Target）`26.2`
- SwiftPM target（PlannerCore）支持 `iOS 17+`
- 已安装 [XcodeGen](https://github.com/yonaskolb/XcodeGen)

### 命令

```bash
cd /Users/zhaohanqing/Desktop/app2
swift test
xcodegen generate --spec project.yml
open PlannerApp.xcodeproj
```

如需命令行验证 App 编译（不签名）：

```bash
xcodebuild -project PlannerApp.xcodeproj -scheme PlannerApp -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build
```

## CI

GitHub Actions 会执行：
- `swift test`
- 如果存在 Xcode 工程：自动生成并执行 `xcodebuild test`（脚本会在无可用 Simulator 时跳过）

## 开源发布前建议

1. 在 Xcode 或 `project.yml` 中设置你自己的：
- `PRODUCT_BUNDLE_IDENTIFIER`
- `DEVELOPMENT_TEAM`
2. 在仓库根目录补充 `LICENSE`（MIT/Apache-2.0 等）。
3. 如果你在本地维护了私有词库（鼓励词/赞美词），确认公开仓库仅包含可公开内容。

## 贡献

请查看 [CONTRIBUTING.md](./CONTRIBUTING.md)。
