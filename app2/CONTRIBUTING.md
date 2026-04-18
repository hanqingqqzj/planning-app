# Contributing

感谢贡献 Tracking。

## 开发前准备

```bash
cd /Users/zhaohanqing/Desktop/app2
swift test
xcodegen generate --spec project.yml
open PlannerApp.xcodeproj
```

如果你要在真机运行，请在 Xcode 中配置自己的 Team 和 Bundle Identifier。

## 分支与提交建议

- 建议分支命名：`feature/...`、`fix/...`、`refactor/...`
- 提交信息建议：
  - `feat: ...`
  - `fix: ...`
  - `refactor: ...`
  - `test: ...`
  - `docs: ...`

## 代码约定

- 核心逻辑优先放 `Sources/PlannerCore`，保证可测试。
- UI 与业务分离：
  - `View` 负责展示和交互
  - `TodayViewModel` 负责编排业务流程
  - 平台能力（日历/通知/存储）放独立模块
- 新增功能必须附带最小测试，至少覆盖关键路径。

## 测试要求

提交前请至少执行：

```bash
cd /Users/zhaohanqing/Desktop/app2
swift test
xcodebuild -project PlannerApp.xcodeproj -scheme PlannerApp -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build
```

## Pull Request 清单

PR 请包含：
- 变更动机
- 主要改动点
- 测试方式与结果
- 涉及 UI 时附截图或录屏

