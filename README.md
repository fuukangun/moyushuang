# 磨遇爽（Moyushuang）

> 每次研磨，只为遇见更好的风味

磨遇爽是一款自用的**安卓单机手冲咖啡豆记录 App**：纯本地 SQLite 存储，完全离线运行，不申请网络权限；换机时通过明文 JSON 备份导出/导入完成迁移与合并。

## 功能概览

- **豆仓**：按购买袋展示全部咖啡豆，卡片依次展示品名与状态、烘焙商与产地/产区及海拔、处理法 · 烘焙程度 · 豆种、风味描述、当前常用方案摘要（不展示随购买袋变化的烘焙日期、规格与克价）；品名前有喜爱爱心按钮，按豆款标记并同款多袋同步；支持状态切换（未开封 / 在喝 / 已喝完）、关键词搜索、状态与处理法 / 烘焙程度 / 是否回购 / 产地 / 烘焙商筛选，顶部汇总有效袋数、豆款数与各状态计数。
- **饮豆日历**：底部导航「日历」Tab；默认当前自然月，可左右切换或点年月选择；固定 6 行方块日历展示每日记录条数（最多 3 个圆点）与当日合计克数；选中日期查看当天记录并「记一杯」，记录包含日期、豆款与克数（1–500g 整数），仅可选择至少有一袋处于「在喝」的豆款，新增时按当前常用方案粉量自动带出；支持编辑与软删除，删除豆款后历史记录保留并标记「已移除」。
- **豆款与购买袋**：同一「品名 + 烘焙商」识别同一豆款；一个豆款可有多袋购买记录，克价自动计算；新建豆款与首袋在同一事务完成。
- **豆款详情**：顶部汇总卡两行两列展示累计购买、累计花费、累计克价（累计花费 ÷ 累计克数）、最近一袋克价；豆款档案展示产地/产区、庄园、海拔、处理站、豆种、处理法、烘焙程度、是否回购与风味描述（选填项未填写不展示）；下方为冲煮方案与购买记录分区，冲煮方案卡默认展开步骤要点与风味调整备注，点击卡片可在页面内收起 / 展开（离开页面或重新进入后恢复默认展开）。
- **冲煮方案**：归属于豆款、同款所有购买袋共享；支持多套方案与「当前常用」，参数含滤杯、磨豆机、研磨度、粉量、水量、粉水比、水温与步骤要点。
- **装备库**：滤杯与磨豆机共享档案，被方案引用时禁止删除。
- **购买统计**：年报表 / 月报表切换；年报表含年度汇总、每月花费折线图；年报表与月报表均提供合并的「占比统计」分区，可下拉切换烘焙商 / 处理法 / 烘焙程度，均按花费统计（总花费为 0 时回退按袋数），百分比使用最大余数法合计 100%。
- **备份与恢复**：导出备份写入应用文档目录 `backups/` 并调起系统分享面板（可分享到微信、QQ 或保存到文件）；备份格式 v4 在豆款中新增 `isFavorite`（v3 的 `data.drinkLogs` 与 v2 / v3 导入保持兼容），先校验格式、版本、校验和与记录合法性并给出合并预览（含「合并后预计」），确认后按记录 ID 单事务合并，较新覆盖、重复导入幂等。
- **主题**：暖咖纸感设计，支持跟随系统 / 浅色 / 深色。

## 技术栈

- Flutter 3.50 / Dart 3.14（仅 Android，minSdk 26，compileSdk 36）
- 状态管理：`flutter_riverpod`
- 路由：`go_router`
- 本地存储：`sqflite`（SQLite，schema 版本 6，支持 v2 → v3 → v4 → v5 → v6 迁移；v5 新增 `drink_logs` 表，v6 为 `beans` 新增 `is_favorite` 列）
- 文件与系统能力：`file_picker`（导入选文件）、`share_plus`（系统分享导出）、`path_provider`、`package_info_plus`、`device_info_plus`
- 其他：`crypto`（SHA-256 校验和）、`uuid`、`intl`、`path`
- 测试：`flutter_test` + `sqflite_common_ffi`

## 目录结构

```
lib/
  core/           常量、格式化、校验、派生计算、主题（AppColors / AppTheme）
  data/
    db/           SQLite schema、版本迁移、数据库入口
    models/       业务模型与视图模型
    repositories/ 豆款、购买袋、方案、装备、统计、设置、饮用记录仓储
    backup/       备份 DTO、导出、导入校验、合并引擎、校验和、备份文件分享
  state/          Riverpod providers 与控制器
  router/         go_router 路由表
  ui/
    pages/        豆仓、饮豆日历、豆款详情、新增/编辑购买、方案、装备、统计、设置、导出/导入等页面
    forms/        表单字段、控制器与输入格式化
    sheets/       底部弹层（记一杯/编辑记录、选择在喝咖啡豆、筛选、选项、日期、渠道、装备/豆款选择等）
    widgets/      通用组件（卡片、输入框、选择器、周期切换器、弹层骨架、轻提示等）
docs/20261219/    v1.0.1 基线 PRD.md、ui-mockup.html、技术方案.md、icon/ 图标源文件
docs/20261220/    v1.1.0 饮豆日历 PRD.md、ui-mockup.html、技术方案.md
docs/20261222/    v1.2.0 日常迭代 PRD.md、ui-mockup.html、技术方案.md
test/             核心、数据层、迁移、合并引擎、界面渲染与输入测试
android/          安卓工程（含签名配置，密钥文件不入库）
dist/             构建产物（已在 .gitignore 中忽略）
```

## 快速开始

环境要求：Flutter 3.50+（Dart 3.14+）、JDK 17、Android SDK（compileSdk 36）。

```bash
flutter pub get       # 安装依赖
flutter run           # 连接安卓设备/模拟器运行
flutter analyze       # 静态检查
flutter test          # 运行全部测试
flutter build apk --release   # 构建 release APK
```

release 构建使用 `android/key.properties` 与 `android/app/upload-keystore.jks` 进行签名（两者已加入 `.gitignore`，不入库）；缺失时回退 debug 签名，仅用于本地调试。**keystore 与口令请自行备份，丢失后无法覆盖安装升级，只能卸载重装（会清空本机数据，请先导出备份）。**

## 备份与恢复

- 导出：设置 → 导出备份 → 点击「导出备份文件」。生成 `moyushuang-backup-YYYYMMDD-HHmmss.json`（`format = moyushuang-backup`、`schemaVersion = 4`、`data` 含 `equipment / beans / bags / brewPlans / drinkLogs`（`beans[]` 含 `isFavorite` 布尔值）、`checksum` 为 `data` 的 SHA-256），保存到应用文档目录 `backups/` 并调起系统分享面板。
- 导入：设置 → 导入备份 → 选择 `.json` 文件（兼容 v2 / v3 / v4；v4 要求豆款含布尔 `isFavorite`，v2 / v3 缺少该字段按未喜爱导入），校验通过后预览新增 / 更新 / 删除 / 跳过数量与「合并后预计」，确认后单事务合并；主题设置不受导入影响。

## 自动构建（GitHub Actions）

推送到 `main` 或手动触发 `Android Release` 工作流会依次执行 `flutter analyze`、`flutter test` 并构建 release APK，产物上传为 Actions Artifact；推送 `v*` 标签（如 `v1.0.1`）时额外创建 GitHub Release 并附带 APK。

仓库 Secrets 需配置以下签名信息（未配置时自动回退 debug 签名）：

- `ANDROID_KEYSTORE_BASE64`：`android/app/upload-keystore.jks` 的 Base64
- `KEYSTORE_PASSWORD`、`KEY_PASSWORD`、`KEY_ALIAS`

## 文档

- 产品需求文档：[docs/20261219/PRD.md](docs/20261219/PRD.md)（v1.0.1 基线）、[docs/20261220/PRD.md](docs/20261220/PRD.md)（v1.1.0 饮豆日历）、[docs/20261222/PRD.md](docs/20261222/PRD.md)（v1.2.0 日常迭代）
- 视觉稿：[docs/20261219/ui-mockup.html](docs/20261219/ui-mockup.html)、[docs/20261220/ui-mockup.html](docs/20261220/ui-mockup.html)、[docs/20261222/ui-mockup.html](docs/20261222/ui-mockup.html)
- 技术方案：[docs/20261219/技术方案.md](docs/20261219/技术方案.md)、[docs/20261220/技术方案.md](docs/20261220/技术方案.md)、[docs/20261222/技术方案.md](docs/20261222/技术方案.md)
- 图标源文件：[docs/20261219/icon/](docs/20261219/icon/)

## 隐私

磨遇爽完全离线运行，不申请网络权限，不收集、不上传任何数据；所有记录只保存在本机应用私有目录。卸载应用会一并删除本机数据，请定期导出备份。

## 版本

当前版本 `1.2.0`（`pubspec.yaml` 为 `1.2.0+1`；GitHub Actions 构建时 versionCode 取运行编号），应用包名 `com.moyushuang.app`。
