# IMECursor

macOS 输入法光标颜色指示器 — 根据当前输入法在鼠标光标旁显示不同颜色的圆点。

## 功能

- 🔴 中文输入法 → 红色圆点
- 🟢 英文输入法 → 绿色圆点
- 菜单栏同步显示 `中` / `EN`
- 支持启用/禁用/退出

## 使用

### 直接运行（推荐）

从 [Releases](../../releases) 下载最新版本，解压后右键打开。

### 从源码编译

```bash
git clone https://github.com/<your-username>/IMECursor.git
cd IMECursor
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
