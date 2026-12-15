# spotify-no-ads — hướng dẫn cài & dùng

Patch Spotify desktop macOS để không còn quảng cáo audio / video / banner — không cần Premium.
Có hai profile: `stealth` (mặc định, ưu tiên không bị phát hiện) và `hard` (chặn update, đóng băng version).

---

## 1. Yêu cầu

- macOS, Apple Silicon hoặc Intel (script tự chọn dmg)
- ~450 MB trống + mạng cho lần tải đầu (dmg 173 MB, cache lại cho lần sau)
- Không cần sudo nếu `/Applications` ghi được bởi user hiện tại (mặc định là được)
- Không cần Spotify cài sẵn — `install` xoá bản cũ và cài bản chính thức mới nhất

---

## 2. Cài (3 lệnh)

```bash
cd ~/Documents/Muse\ Spark/work/spotify-no-ads
./spotify-no-ads.sh install          # tải → cài → patch → ký → verify → audit
./spotify-no-ads.sh daemon on        # tự patch lại khi Spotify update
open -a Spotify
```

`install` chạy đúng 7 bước, in ra từng bước:

1. Tải `SpotifyARM64.dmg` (Intel: `Spotify.dmg`) → `~/Library/Caches/spotify-no-ads/`
2. Mount, đọc version + kiến trúc
3. Quit Spotify, `rm -rf /Applications/Spotify.app`, `ditto` bản mới vào, `xattr -cr`
4. Backup bản gốc **ra ngoài bundle** → `~/Library/Application Support/spotify-no-ads/backup/<ver>/`
5. Patch binary theo `patches/native-arm64.tsv` + patch ads slice trong `xpui.spa`
6. `scrub` (dọn artifact, xoá xattr) + `codesign -f --deep -s -` ký ad-hoc
7. `verify` (7 tầng chức năng) + `audit` (dấu vết đĩa)

Kết thúc phải thấy:

```
KẾT LUẬN: sạch quảng cáo.
...
OK  không có .bak / .info / marker trong bundle
OK  ký ad-hoc (không có Team ID, không có cert Apple)
```

Đăng nhập tài khoản **free** bình thường. Không cần đổi DNS, không cần VPN, không cần Premium.

---

## 3. Dùng

```bash
./spotify-no-ads.sh info              # version, profile, backup, daemon, trạng thái
./spotify-no-ads.sh verify            # 7 tầng chức năng, exit 0 = sạch
./spotify-no-ads.sh audit             # byte đổi, string đổi, artifact, chữ ký
./spotify-no-ads.sh patch             # patch lại bản đang cài (offline)
./spotify-no-ads.sh scrub             # dọn dấu vết + ký lại
./spotify-no-ads.sh uninstall         # về bản gốc đúng version
./spotify-no-ads.sh daemon on|off|status
```

Profile chọn bằng biến môi trường, mặc định `stealth`:

```bash
SPOTIFY_NOADS_PROFILE=hard ./spotify-no-ads.sh install
```

| | `stealth` (mặc định) | `hard` |
|---|---|---|
| Quảng cáo | hết | hết |
| Update tự động | **giữ nguyên** (client luôn bản mới) | chặn ở tầng byte, version đóng băng |
| Byte patch | 64 | 66 |
| Daemon | nên bật | không cần |
| Khi nào dùng | mặc định, máy có mạng | máy offline, hoặc không muốn app tự đổi |

---

## 4. Patch cái gì — 7 tầng

| # | Tầng | Chỗ sửa | Tác dụng |
|---|---|---|---|
| 1 | Ad slot | `bSlot`, `bGabo`, `ucsC2` | vô hiệu chuỗi slot / URL cấu hình ad |
| 2 | Ad list | `listPlayerNativeA` (4 chỗ) | zero hoá ad list lúc player dựng queue → không ad nào vào hàng đợi |
| 3 | Video ad | `musicVideoPlaybackA`, `musicVideoPremiumA` | tắt nhánh phát video ad + gate premium của nhánh đó |
| 4 | Ad session | `sGate3`, `re3`, `stateS3` | gate phiên trả `false`, state ad không nạp |
| 5 | UI ads slice | `pip-mini-player-snapshot.js` | `setAdsEnabled` ép `false`, `initialState` = `{adsEnabled:!1,isPremium:!0}`, `setPremium` ép `true` |
| 6 | Updater | `blockUpdates` (2 chỗ) | **chỉ profile hard**: byte `d` của `desktop-update` → `0x00` |
| 7 | Chữ ký | `codesign` ad-hoc | bundle sửa xong vẫn qua kiểm tra của macOS |

---

## 4b. Tính năng premium trên desktop — cái gì mở được, cái gì không

`./spotify-no-ads.sh features` in ra bảng này theo trạng thái thật của máy.

**Client mở được (patch xong là có):**

| Tính năng | Vì sao mở được |
|---|---|
| Chặn quảng cáo audio + banner | client tự quyết định chèn ad (tầng 1–5) |
| Ẩn toàn bộ upsell "Upgrade to Premium" | `ads.root.isPremium = true` là cờ duy nhất UI đọc |
| Repeat 1 bài / loop danh sách | nút repeat không bị gate ở desktop, không phụ thuộc tài khoản |
| Skip tới/lui, seek tự do | desktop free vốn không giới hạn; patch bỏ gate `ad_disallow` |
| Crossfade | `crossfadeNativeA` |
| Music video | `musicVideoPlaybackA` + `musicVideoPremiumA` |

**Server giữ (không client nào mở được, mọi tool nói ngược lại là bịa):**

| Tính năng | Lý do |
|---|---|
| 320 kbps / lossless | server chọn bitrate theo entitlement của tài khoản, client chỉ xin |
| Tải offline | server cấp key + file, client không tự tạo được |
| Ad-free ở tầng tài khoản | impression ghi ở server; patch chỉ chặn phía máy |

Đã kiểm tra tận binary 1.3.13.2972: **không có** `canPlayOnDemand`, không có gate premium nào
cho repeat/skip/seek trong `xpui.spa` — chuỗi `isPremium` chỉ xuất hiện ở ads slice và vài
component audiobook. Nên không có gì thêm để "mở khoá" cho loop; nó vốn đã mở.

---

## 5. Cơ chế — vì sao hết quảng cáo mà không cần Premium

**a. Quyết định chèn ad nằm ở client.** Desktop Spotify có bộ máy ad ở tầng native
(`spotify.ads.esperanto.proto.GetAds/InsertAds/AdEvent`, `core-ad-break-decisioner`,
`ad-fetcher`, `ad-state-storage`) và một redux slice `ads.root` với `adsEnabled` / `isPremium` ở
tầng UI. Tắt cả hai là hết ad. Không giả token, không MITM, không đổi DNS.

**b. CSS một mình là vô dụng.** Ẩn `div` chỉ mất banner; audio ad native vẫn chèn vào queue và
vẫn phát. Nên phải sửa binary.

**c. Patch theo byte-của-lệnh, không theo offset.** `lib/engine.pl` đọc bảng TSV, mỗi dòng là
một perl regex trên byte + byte thay vào + khoảng version + profile. `require=1` mà trượt là
**exit 1, dừng trước re-sign** — app còn nguyên, không bao giờ ship bản nửa vời. Vì pattern bám
vào code chứ không bám vào địa chỉ, nó sống qua các build khác nhau.

**d. Ký lại.** Sửa binary là chữ ký gãy → Gatekeeper chặn. `codesign -f --deep -s -` ký ad-hoc
(không cần cert, không cần Apple ID), Spotify không kiểm tra chữ ký chống sửa.

**e. Không dấu vết.** Backup nằm ngoài bundle (vì `codesign --deep` ký lại cả `.bak` trong
bundle), xattr bị xoá sạch, không marker, không chuỗi nhận diện. Chi tiết ở `BAO-MAT.md`.

---

## 6. Daemon — tự patch lại sau khi Spotify update

```bash
./spotify-no-ads.sh daemon on       # bật
./spotify-no-ads.sh daemon status
./spotify-no-ads.sh daemon off      # tắt
```

- LaunchAgent `com.spotify-no-ads.repatch`, `WatchPaths` = `/Applications/Spotify.app`,
  `RunAtLoad`, throttle 300 s.
- Tool được copy sang `~/Library/Application Support/spotify-no-ads/tool/` — launchd không đọc
  được `~/Documents` (TCC), chạy thẳng từ đó sẽ ra `Operation not permitted`.
- Mỗi lần app đổi: chạy `verify`; fail thì `patch`. Log: `~/Library/Logs/spotify-no-ads.log`.
- Sửa code trong project thì phải `daemon off && daemon on` để copy lại.

---

## 7. Khi Spotify ra version mới

Profile `stealth`: Spotify tự update → daemon tự patch lại. Nếu pattern `require=1` trượt
(Spotify đổi code), daemon dừng an toàn, app vẫn chạy bản official, chỉ mất ad-block:

```bash
./spotify-no-ads.sh verify            # xem tầng nào mất
./spotify-no-ads.sh patch             # thử patch lại, xem TRƯỢT (require): <tên>
```

Khi trượt, soi binary mới rồi thêm/sửa dòng trong `patches/native-arm64.tsv`:

```bash
strings -a /Applications/Spotify.app/Contents/MacOS/Spotify | grep -i "ad-break\|esperanto.proto.Ad"
grep -abo "desktop-up" /Applications/Spotify.app/Contents/MacOS/Spotify | head
```

Đặt `minver` = version mới, chạy `patch` lại. Không cần sửa code engine.

---

## 8. Pitfall đã gặp

- **`codesign --deep` ký lại cả `.bak` trong bundle** → hash backup sai, revert hỏng. Backup phải
  nằm ngoài `.app`.
- `download.scdn.co/Spotify.dmg` là **x86_64**; Apple Silicon phải `SpotifyARM64.dmg`.
- `xpui.spa` có entry `"/"` → `unzip` in `stripped absolute path spec from /`; dùng `unzip -x /`.
- Đừng grep file patch theo **tên**: 1.3.13 tách chunk, ads slice nằm ở
  `pip-mini-player-snapshot.js`; tìm theo nội dung `initialState:{adsEnabled:`.
- Đếm byte patch bằng `cmp -l` cả file ra ~87 KB vì CodeDirectory đổi khi ký lại; chỉ tính phần
  dưới 98% filesize.
- CSS ẩn ad của SpotX (class hash) **không dùng được** cho 1.3.13 — hash không tồn tại ở bản này.
- Patch string `/ads/v1`, `/ads/v2/t`, `/ads/v2/se` của SpotX-Bash bị gate ≤ 1.2.60.564, không áp
  dụng cho 1.3.x. Grep không thấy chúng **không** có nghĩa là patch fail.
- Không chặn `spclient.wg.spotify.com` hay `audio-ak-spotify-com.akamaized.net` bằng hosts —
  chặn là app chết.
- launchd không chạy được script trong `~/Documents` (TCC) → phải copy sang Application Support.

---

## 9. Revert

```bash
./spotify-no-ads.sh uninstall                                # về bản gốc đúng version
./spotify-no-ads.sh daemon off                               # tắt tự patch
rm -rf ~/Library/Application\ Support/spotify-no-ads         # xoá backup + tool copy
rm -rf ~/Library/Caches/spotify-no-ads                       # xoá dmg cache
```

Sạch tuyệt đối: xoá `/Applications/Spotify.app` rồi tải lại từ spotify.com.
