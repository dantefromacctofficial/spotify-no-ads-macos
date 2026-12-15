# spotify-no-ads-macos

Tắt quảng cáo Spotify desktop trên macOS. Không cần Premium, không giả token, không MITM.

## Cài đặt (1 phút)

### 1. Tải app
- Vào [Releases](https://github.com/dantefromacctofficial/spotify-no-ads-macos/releases)
- Download `spotify-no-ads.dmg`
- Mở DMG → kéo app vào **Applications**

### 2. Chạy app
- Mở **Spotify No-Ads** từ Applications
- App sẽ kiểm tra máy tự động
- Nếu chưa có Spotify → bấm nút để tải bản chính thức + patch luôn
- Xong → đóng app và mở Spotify

### 3. Dùng Spotify
Mở Spotify bình thường. Không có quảng cáo nữa.

**Yêu cầu:** macOS 12+ (Monterey trở lên), Apple Silicon (M1/M2/M3...) hoặc Intel x86_64. Tested on macOS 26.6.

---

## Tính năng

✓ Chặn quảng cáo audio + banner  
✓ Ẩn upsell "Upgrade to Premium"  
✓ Repeat/loop bài + loop danh sách  
✓ Skip tới/lui tự do, seek tự do  
✓ Crossfade  
✓ Music video  

**Server-side (không thể mở khoá):**
- 320 kbps / lossless — theo tài khoản
- Tải offline — theo tài khoản

---

## Cách thức hoạt động

App sửa binary Spotify + JS slice `xpui.spa`:

1. **Tầng native** (14 byte patches): tắt ad slot, ad list, video ad, ad session, updater
2. **Tầng UI** (xpui.spa): `setAdsEnabled` → false, `isPremium` → true
3. **Chữ ký**: re-sign ad-hoc để macOS chấp nhận

Không block DNS, không forge token, không MITM. Client-side patch toàn bộ.

---

## An toàn

- **Cơ sở khoa học**: Spotify vốn cho phép repeat/skip/seek trên desktop miễn phí; chỉ ads là client-side decision
- **Không ghi lại**: patch không ghi impression hay ad event về server
- **Backup tự động**: nếu Spotify update, bản gốc khôi phục → patch lại

---

## Revert

Xoá `/Applications/Spotify.app`, tải lại từ App Store. Backup được giữ trong `~/Library/Application Support/spotify-no-ads/backup/`.

---

## Build từ source

```bash
cd work/spotify-no-ads
./spotify-no-ads.sh install   # cài + patch
./spotify-no-ads.sh patch     # patch bản có sẵn
./spotify-no-ads.sh verify    # kiểm tra 7 tầng
./spotify-no-ads.sh audit     # dấu vết
./spotify-no-ads.sh info      # status
./spotify-no-ads.sh daemon on # auto-patch khi update
```

App macOS GUI trong `work/spotify-no-ads-app/`.

---

## Giới hạn

- **Bitrate / offline**: phụ thuộc server, không patch được
- **Đa thiết bị**: Spotify server sẽ từ chối skip/repeat nếu phát từ thiết bị khác
- **Ban tài khoản**: hiếm, chưa có case nào. Patch không gửi thông tin giả.

---

## License

MIT. Dùng tự chịu trách nhiệm.

**Disclaimer:** Chỉ để học tập. Spotify có quyền thay đổi app bất cứ lúc nào. Tác giả không chịu trách nhiệm nếu tài khoản bị ảnh hưởng.
