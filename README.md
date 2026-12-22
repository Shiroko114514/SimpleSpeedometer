# SimpleSpeedometer

一个使用 Flutter 编写的多平台实时速度计应用。应用通过设备 GPS 获取定位数据，显示当前速度，并记录测速过程中的时间、距离和平均速度。

## 功能

- 实时显示速度，单位为 km/h
- 仪表盘显示速度刻度、渐变区间和指针
- 记录测速时长、行驶距离和平均速度
- 支持暂停、继续和结束测速
- 显示当前 GPS 坐标
- 支持 Android、iOS、macOS、Windows 和 Web（HTTPS 或 localhost）；Linux 暂不支持定位测速

## 环境要求

- Flutter 3.50.4（CI 固定版本）
- Dart 3.14.4（随 Flutter SDK 一同更新）
- iOS：最低 iOS 15.0，适配 Xcode 27 / iOS 27 SDK
- macOS：最低 macOS 12.0
- Android：最低 API 24，构建需要 Android SDK 和 Java 17 或更高版本；AGP 9.3.1、Gradle 9.5.0、Kotlin 2.4.20

### 从旧版本升级

请先将本地 Flutter stable SDK 更新到 3.50.4（或兼容的较新稳定版）。升级后需要重新解析 Dart 依赖和生成原生依赖配置，并提交更新后的 lock 文件。

```bash
flutter channel stable
flutter upgrade
flutter --version
flutter clean
flutter pub get
flutter precache --ios
(cd ios && pod install)
flutter analyze
flutter test
flutter build ios --simulator
```

上述 iOS 构建需要在安装 Xcode 和 CocoaPods 的 macOS 上运行。为减少此次 SDK 升级的迁移风险，项目暂时保留 CocoaPods，Swift Package Manager 迁移单独处理。

## 本地运行

```bash
flutter pub get
flutter analyze
flutter test
flutter run
```

首次使用时，需要允许应用访问设备位置。模拟器或没有 GPS 的设备可能无法提供有效速度。

测速仅在前台进行：切到后台或锁屏时自动暂停，返回后可手动继续，暂停期间不累计时间和距离。超过 5 秒没有有效定位时显示 `--`，而不是保留旧速度。表盘量程为 0–400 km/h，超量程定位数据视为异常；定位精度较差、时间戳异常或不合理的坐标跳变也会被过滤。定位中断后的距离不会被直接连线累加，因此统计值为有效定位区段的估算距离。

## 构建 Android APK

构建通用 release APK：

```bash
flutter build apk --release
```

构建按 CPU 架构拆分的 APK：

```bash
flutter build apk --release --split-per-abi
```

构建产物位于 `build/app/outputs/flutter-apk/`。大多数现代 Android 手机使用 `app-arm64-v8a-release.apk`。

## GitHub Actions

推送 `v*` 格式的 tag（例如 `v1.0.0`）或在 GitHub Actions 页面手动运行 `Build APK & Publish Release`，工作流会自动构建 universal APK 和 split-per-abi APK，并发布到 GitHub Release。

Release 签名需要在仓库的 Actions secrets 中配置：

- `ANDROID_KEYSTORE_BASE64`
- `KEYSTORE_PASSWORD`
- `KEY_PASSWORD`

## 权限与隐私

本应用需要位置权限来计算实时速度、距离和平均速度。定位数据仅用于应用内测速功能，具体行为仍取决于运行平台和系统权限设置。

## 开源协议

本项目采用 [MIT License](LICENSE) 开源。你可以自由使用、复制、修改和分发本项目，但须保留原始版权和许可声明。