# BAO-MAT — chống khoá acc & undetect

Tài liệu này trả lời hai câu: **cái gì trên máy này có thể bị Spotify nhìn thấy**, và
**cái gì không**. Từ đó mới biết cần phòng gì.

---

## 1. Bản đồ tấn công

| Kẻ nhìn | Thấy được | Không thấy được |
|---|---|---|
| Server Spotify (`spclient`, `apresolve`, CDN) | request/response, telemetry (UBI, analytics), `app_version`, `platform`, việc **không có ad impression** | byte trong binary, file trên đĩa, chữ ký số, tên project |
| Client tự kiểm tra (nếu có) | hash bundle của chính nó | — (không có cơ chế này trong 1.3.13) |
| Người ngồi cùng máy | mọi thứ | — |

Điểm mấu chốt: **patch nằm ở phía client và không bao giờ được gửi đi**. Spotify không có
cơ chế báo "bundle hash" hay "danh sách patch" lên server. Cái duy nhất đi lên là *hành vi*.

## 2. Patch này đụng gì và KHÔNG đụng gì

Đụng (đã kiểm bằng `audit`):

- 64 byte code trong binary (profile stealth) / 66 byte (profile hard) — chỉ ở nhánh dựng ad slot,
  chèn ad vào queue, chọn nhánh video ad, gate phiên ad
- 1 file trong bundle UI: `pip-mini-player-snapshot.js` — 3 điểm trong ads slice
- 4 chuỗi ad bị vô hiệu hoá (`gabo-receiver-service…`, 2 URL `spclient…configuration`)

**Không đụng — và đây là phần quan trọng nhất:**

| Thứ | Trạng thái | Vì sao quan trọng |
|---|---|---|
| Token / credential (`~/Library/Application Support/Spotify/Users/*/`) | nguyên vẹn | sửa token = dấu hiệu gian lận rõ nhất |
| Product state gửi lên server | nguyên vẹn | không giả `catalogue:premium`, không giả `ads:'0'` |
| Analytics / UBI | nguyên vẹn | không có khoảng trống telemetry bất thường |
| Playtime report (`AddPlaytimeRequest`) | nguyên vẹn | không bóp méo số lượt phát — đây là vector ban thật |
| `AdEvent` / VAST tracker | nguyên vẹn | không ad nào phát → không event nào gửi: **nhất quán** |
| Đăng nhập, region, thiết bị | nguyên vẹn | không đổi fingerprint tài khoản |

Ghi chú về `isPremium:!0` trong bundle UI: đây là **redux state cục bộ**, không nằm trong
protobuf product-state gửi lên server. Server không thấy nó. (Khác với SpotX bản cũ dùng
`putOverridesValues({pairs:{ads:'0',catalogue:'premium'}})` — bản 1.3.13 **không có** hàm đó,
ta cũng không thêm.)

## 3. Vector ban thật, theo thứ tự nguy hiểm

1. **Thanh toán**: thẻ chết, chargeback, dùng thẻ người khác → ban gần như chắc chắn.
2. **Streaming farm / bot**: chạy loop 24/7 để tăng lượt phát, mua play → ban hàng loạt.
3. **Nhảy vùng giá**: VPN sang nước có Premium rẻ hơn → ban hoặc mất gói.
4. **Chia sẻ tài khoản bán lại**: nhiều IP, nhiều thiết bị lạ → khoá.
5. **Credential stuffing / login lạ**: khoá tạm để bảo vệ.
6. **Client sửa để bỏ quảng cáo**: **thấp nhất**. Không có đợt ban công khai nào cho việc này;
   Spotify xử lý bằng cách làm khó kỹ thuật, không bằng khoá tài khoản.

Kết luận thực tế: bỏ quảng cáo không phải đường ban. Đường ban là tiền và hành vi phát nhạc.
Nên phần "chống khoá acc" trong bộ này tập trung vào **không tạo ra hành vi bất thường**, chứ
không phải giả vờ mình là client khác.

## 4. Ba lớp phòng thủ đã cài

**Lớp 1 — không nói dối server.** Không giả premium, không giả product state, không đụng
token. Cái client khai với server vẫn đúng là "tài khoản free". Server không có lý do gì để
soi thêm.

**Lớp 2 — dấu vết trên đĩa bằng 0.** `audit` kiểm:
- không `.bak` / `.info` / marker trong bundle
- không cờ `com.apple.quarantine`
- không chuỗi `spotx` / `spotify-no-ads` trong bundle
- chữ ký ad-hoc (không Team ID, không cert) — và chữ ký **không được gửi lên server**
- `codesign --verify --deep --strict` sạch

**Lớp 3 — không lệch version.** Profile `stealth` **không** chặn updater. Spotify update bình
thường; daemon (`daemon on`) theo dõi `/Applications/Spotify.app`, thấy bundle đổi thì chạy
`verify`, fail thì patch lại. Kết quả: client luôn là bản mới nhất, và luôn sạch ad.
Profile `hard` thì ngược lại: đóng băng version, chặn update ở tầng byte — dùng khi máy không
có mạng thường xuyên hoặc không muốn app tự đổi.

## 5. Vận hành an toàn

- Một tài khoản, một người dùng. Không chia sẻ, không bán lại.
- Không VPN sang vùng giá rẻ hơn.
- Không chạy script phát nhạc tự động, không mua play.
- Nếu có Premium thật thì cứ dùng — patch này không phá Premium.
- Sau mỗi lần Spotify update: `./spotify-no-ads.sh verify`. Daemon bật thì khỏi cần.

## 6. Rủi ro còn lại (nói thẳng)

| Rủi ro | Mức | Giảm được không |
|---|---|---|
| Spotify đổi cách quyết định ad (server-side ad decisioning) | trung bình | không — khi đó phải soi lại binary, patch mới |
| Client tương lai tự hash bundle rồi báo lên | thấp | không — chỉ phát hiện được khi nó xuất hiện |
| Version quá cũ bị ép update | thấp | có — profile stealth + daemon |
| Khoá acc vì bỏ ad | rất thấp | không cần giảm thêm |

Không có lớp nào biến việc sửa client thành "không thể phát hiện" tuyệt đối. Cái làm được là:
không để lại dấu vết **có thể bị đọc**, và không tạo hành vi **có thể bị tính là gian lận**.

## 7. Kiểm tra

```bash
./spotify-no-ads.sh audit     # in toàn bộ dấu vết đĩa + string diff + chữ ký
./spotify-no-ads.sh scrub     # dọn artifact + ký lại nếu có gì bẩn
./spotify-no-ads.sh verify    # 7 tầng chức năng
```
