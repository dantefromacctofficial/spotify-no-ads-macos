# spotify-no-ads — macOS app

GUI bọc quanh kit `../spotify-no-ads/`. UI dựng lại 100% theo style của `slate` (ImGui) trong axia loader:
cùng palette, cùng Geist Medium / Geist SemiBold Italic, cùng bộ icon MingCute, cùng khối nav 188×36,
cùng child card có header icon + tiêu đề.

```
app/
  main.swift        # Cocoa + WKWebView shell, cửa sổ borderless 820×514, cầu nối JS
  Info.plist
  ui/               # HTML/CSS/JS — toàn bộ phần vẽ
    index.html
    style.css       # palette + kích thước lấy từ slate/src/style.cpp, widgets.cpp
    app.js          # state, trang, log, gọi tool qua bridge
    fonts/          # Geist Medium, Geist SemiBold Italic, MingCute (tách từ slate/resources/fonts.h)
assets/
  make_icon.swift   # vẽ AppIcon 1024 rồi iconutil → .icns
  fonts/            # nguồn, build.sh copy sang ui/fonts
build.sh            # icon → assemble → swiftc → codesign - → hdiutil → dist/spotify-no-ads.dmg
```

## Build

```bash
cd work/spotify-no-ads-app
./build.sh
```

Ra `build/spotify-no-ads.app` và `dist/spotify-no-ads.dmg`. Yêu cầu: Xcode CLI tools, macOS 12+.

## Kiến trúc

- `main.swift` mở `WKWebView` nền trong suốt trên `NSVisualEffectView(.hudWindow)`, `drawsBackground=false`
  → hiệu ứng blur sau cửa sổ giống lớp acrylic của bản gốc.
- `ToolRunner` chạy `Resources/tools/spotify-no-ads.sh <task>` bằng `/bin/bash`, đọc stdout+stderr theo dòng,
  bóc ANSI, đẩy sang JS qua `window.App.line()`. Kết thúc → `App.done({task, code})`.
- Mỗi lần chạy đặt `SPOTIFY_NOADS_PROFILE` theo combo profile trong UI (stealth | hard).
- `dispose` sạch: `readabilityHandler = nil` trước khi đọc nốt buffer còn lại.

## Trang

Chỉ một màn hình, một nút.

- **Máy chưa có Spotify** → nút `Cài Spotify và chặn quảng cáo` (`install`: tải → cài → patch → scrub → ký → verify).
- **Có Spotify, chưa patch** → nút `Bật chặn quảng cáo` (`patch`).
- **Đã patch** → nút `Tắt và trả Spotify về bản gốc` (`uninstall`, có confirm).
- Sau mỗi lần chạy app tự gọi `info` để cập nhật trạng thái; `Kiểm tra lại` ở footer gọi lại thủ công.
- `Nhật ký hoạt động` mở ra khi chạy, thu gọn được; khung chính tự canh giữa khi log đóng.

Phím: `Esc` đóng, `⌘Q` thoát. Kéo cửa sổ bằng header.

## Pitfall đã gặp

- `loadFileURL(_:allowingReadAccessTo:)` chỉ cho đọc trong thư mục đã cấp → font phải nằm trong `ui/fonts`,
  không để ở `Resources/fonts` (CSS `url('../fonts/...')` sẽ `ERR_FAILED` và icon ra ô vuông).
- `xattr -cr` trước `codesign` — file copy từ Downloads hay dính `com.apple.quarantine`.
- Tool tự copy sang `~/Library/Application Support/spotify-no-ads/tool/` khi bật daemon vì launchd không đọc được
  `~/Documents` (TCC). App chạy trực tiếp thì không cần.
