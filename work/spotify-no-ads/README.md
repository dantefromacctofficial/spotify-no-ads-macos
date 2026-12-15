# spotify-no-ads

Patch Spotify desktop macOS: không quảng cáo audio, video, banner. Không cần Premium,
không cần mạng sau khi cài, revert được từng bước.

```bash
cd ~/Documents/Muse\ Spark/work/spotify-no-ads
./spotify-no-ads.sh install     # tải bản chính thức mới nhất → cài → patch
./spotify-no-ads.sh verify      # kiểm từng tầng, exit 1 nếu có tầng mất
./spotify-no-ads.sh audit       # dấu vết: byte/string đổi, artifact, chữ ký
./spotify-no-ads.sh scrub       # dọn dấu vết + ký lại
./spotify-no-ads.sh patch       # patch bản đang cài (offline)
./spotify-no-ads.sh uninstall   # trả binary + UI về bản gốc
./spotify-no-ads.sh daemon on   # tự patch lại khi Spotify update
./spotify-no-ads.sh info        # version, profile, backup, trạng thái
```

Profile: `stealth` (mặc định — update tự động, daemon patch lại) hoặc `hard` (chặn update).
Đặt bằng `SPOTIFY_NOADS_PROFILE=hard ./spotify-no-ads.sh install`.

Hướng dẫn cài đầy đủ: `HUONG-DAN.md`. Chống khoá acc / undetect: `BAO-MAT.md`.

Không cần sudo nếu `/Applications/Spotify.app` thuộc user hiện tại.

Kiểm trên máy này: Spotify **1.3.13.2972 arm64** — 66 byte native / 11 patch, ads slice tắt,
updater chặn, codesign ad-hoc ok, app chạy và phát nhạc.

---

## Vì sao phải patch native, không chỉ CSS

Trên 1.3.13, ads đi qua tầng native (`spotify.ads.esperanto.proto.*`, `core-ad-break-decisioner`,
ad slot builder). Bundle UI chỉ hiển thị slot; JS không quyết định phát ad audio.
Nên patch CSS/JS một mình = mất banner, còn ad audio vẫn phát.

Patch native tác động 4 nhóm:

| Nhóm | Pattern | Việc nó làm |
|---|---|---|
| ad slot | `bSlot`, `bGabo`, `ucsC2` | vô hiệu chuỗi slot/ad URL trong binary |
| player ad | `listPlayerNativeA` (4 chỗ) | zero hoá giá trị ad list khi player dựng queue |
| video ad | `musicVideoPlaybackA`, `musicVideoPremiumA` | tắt nhánh video ad / premium gate |
| ad session | `sGate3`, `re3`, `stateS3` | gate phiên trả `false`, state ad không nạp |
| updater | `blockUpdates` | byte đầu `desktop-update` → `0x00`, update không ghi đè patch |

Cộng thêm tầng UI: ads slice redux trong `pip-mini-player-snapshot.js`
(`setAdsEnabled` ép `false`, `isPremium` khởi tạo `true`, `setPremium` ép `true`) — tắt
container ad ở home, leaderboard, HPTO.

## Patch table

`patches/native-arm64.tsv` — mỗi dòng: `name  pattern  replacement  minver  maxver  os  arch  require`

- `pattern` / `replacement` là perl regex + escape `\xNN`, chạy trên binary.
- `require=1` → pattern không khớp là script fail (không ship bản nửa vời).
- `slot*` có `minver=maxver=1.0.29.605` nên tự bỏ qua trên bản mới — giữ lại để đúng nguồn gốc.
- Thêm version mới: soi binary, thêm dòng, không sửa code.

## Cấu trúc

```
spotify-no-ads/
├── spotify-no-ads.sh          CLI: install|patch|verify|uninstall|info
├── lib/engine.pl              engine patch binary theo bảng, đếm site, fail-closed
├── lib/js.pl                  tắt ads slice trong bundle UI (tìm theo nội dung)
├── patches/native-arm64.tsv   bảng patch
└── README.md
```

Backup gốc: `~/Library/Application Support/spotify-no-ads/backup/<version>/` (binary + xpui.spa + SHA256SUMS).
dmg cache: `~/Library/Caches/spotify-no-ads/`.

## Pitfall

- **`codesign --deep` ký lại cả file `.bak` trong bundle** → hash backup không còn khớp, revert hỏng.
  Vì vậy backup nằm **ngoài** `.app`.
- `download.scdn.co/Spotify.dmg` là bản **x86_64**. Máy Apple Silicon phải dùng `SpotifyARM64.dmg`
  (script tự chọn theo `uname -m`).
- `xpui.spa` có entry `"/"` → `unzip` in `stripped absolute path spec from /`; dùng `unzip -x /`.
- Không tìm file patch theo tên: 1.3.13 tách chunk, ads slice nằm trong `pip-mini-player-snapshot.js`,
  bản sau có thể đổi tên → grep theo nội dung `initialState:{adsEnabled:`.
- CSS của SpotX (`hide ads` bằng class hash) **không dùng được** cho 1.3.13: các hash đó không tồn tại
  trong `xpui-snapshot.css` của bản này. Đừng copy CSS giữa các version.
- Đếm patch bằng `cmp -l` trên cả file sẽ ra ~87KB (CodeDirectory bị đổi khi re-sign). Patch thật
  nằm dưới 98% filesize.
- Version tăng mà `require=1` trượt → `patch` dừng trước khi re-sign. Đừng ép `--skip`; soi lại binary.

## Revert

```bash
./spotify-no-ads.sh uninstall     # về bản gốc đúng version
rm -rf ~/Library/Application\ Support/spotify-no-ads   # xoá luôn backup
```
