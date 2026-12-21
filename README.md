# IMECursor

<p align="center">
  <img src="Resources/AppIcon.png" width="128" alt="IMECursor 图标">
</p>

macOS 输入法光标颜色指示器 — 根据当前输入法在鼠标光标旁显示不同颜色的圆点。

## 功能

- 🔴 中文输入法 → 红色圆点
- 🟢 英文输入法 → 绿色圆点
- 菜单栏通过红/绿光标图标同步显示状态
- 输入文字时跟随系统指针自动隐藏，移动鼠标后恢复
- 支持开机自启、启用/禁用和退出

## 使用

### 直接运行（推荐）

1. 从 [Releases](https://github.com/YongyaoLu/IMECursor/releases) 下载 `IMECursor-app.zip`
2. 解压得到 `IMECursor.app`，双击即可运行
3. 如果提示无法打开，请右键应用 →「打开」
4. 应用只显示菜单栏图标，不出现在 Dock 中
5. 点击菜单栏图标，勾选「开机自启」即可随系统启动

### 从源码编译

```bash
git clone https://github.com/YongyaoLu/IMECursor.git
cd IMECursor
./Scripts/build-app.sh
open dist/IMECursor.app
```

构建脚本会生成同时支持 Apple Silicon 和 Intel 的通用应用，并完成 ad-hoc 签名及 zip 打包。

如果只需要命令行版本：

```bash
swift build -c release
.build/release/IMECursor
```

## 系统要求

- macOS 13.0+
- Apple Silicon 或 Intel

## 原理

通过 Carbon TIS API 监听输入法切换通知（`kTISNotifySelectedKeyboardInputSourceChanged`），在光标旁显示浮动色点指示器。

## 限制

- 只能检测输入法级别的切换（如 ABC ↔ 拼音）
- 无法检测输入法内部的中英文切换（如拼音内按 Shift）
- 这是 macOS 平台的限制，所有同类工具都受此影响

## License

MIT
