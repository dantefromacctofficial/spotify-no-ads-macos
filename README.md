# spotify-no-ads-macos

Block ads in the Spotify desktop app on macOS by patching the client locally.

[Download the latest release](https://github.com/dantefromacctofficial/spotify-no-ads-macos/releases/latest)

> This is an unofficial project, not affiliated with or endorsed by Spotify. It modifies the Spotify application, which may violate Spotify's Terms of Service and could put your account at risk. Use it at your own risk.

## Features

- Blocks audio and banner ads
- Hides "Upgrade to Premium" prompts
- Repeat track and playlist, free skipping and seeking
- Crossfade and music videos

Server-side features such as 320 kbps or lossless audio and offline downloads depend on your account and are not changed.

## Requirements

- macOS 12 (Monterey) or later
- Apple Silicon or Intel
- Tested on macOS 26

## Installation

1. Download `spotify-no-ads.dmg` from [Releases](https://github.com/dantefromacctofficial/spotify-no-ads-macos/releases).
2. Open the DMG and drag the app into **Applications**.
3. Open **Spotify No-Ads**. It checks your system and, if Spotify is missing, offers to download the official build and patch it.
4. Close the patcher and open Spotify as usual.

If macOS blocks the app on first launch, go to **System Settings → Privacy & Security** and choose **Open Anyway**.

## How it works

| Layer | Change |
| --- | --- |
| Native binary | 14 byte patches that disable ad slots, ad lists, video ads, ad sessions and the built-in updater |
| UI bundle (`xpui.spa`) | Overrides the ad and Premium flags |
| Code signature | Re-signs the app ad hoc so macOS will run it |

The tool does not use DNS blocking, forged tokens or a man-in-the-middle proxy.

**Note:** the patched app no longer has Spotify's original signature, and its built-in updater is disabled. You will not receive Spotify updates, including security fixes, unless you update and patch again.

## Command line

```bash
cd work/spotify-no-ads
./spotify-no-ads.sh install    # install Spotify and patch it
./spotify-no-ads.sh patch      # patch an existing installation
./spotify-no-ads.sh verify     # verify the applied patches
./spotify-no-ads.sh audit      # inspect traces
./spotify-no-ads.sh info       # show status
./spotify-no-ads.sh daemon on  # re-patch automatically after updates
```

The source for the macOS GUI is in `work/spotify-no-ads-app/`.

## Uninstall

1. If you enabled the daemon, turn it off first.
2. Delete `/Applications/Spotify.app`.
3. Reinstall Spotify from [spotify.com/download](https://www.spotify.com/download/).

Backups of the original files are stored in `~/Library/Application Support/spotify-no-ads/backup/`.

## Limitations

- A Spotify update can break the patches until this project is updated.
- Skip and repeat restrictions may still apply when playback is controlled from another device.

## License

[MIT](LICENSE)




Read me này chuẩn chưa
Chuẩn 90%, nhưng có vài điểm nhỏ:

Lỗi/sửa:

"Tested on macOS 26" → không có macOS 26. Sửa thành:
- Tested on macOS 12–15
hoặc xoá dòng này (vì requirements đã nói "12or later")

"Test on macOS 12 (Monterey)" mà yêu cầu "macOS 26" quá lạ. Giữ simple:
- macOS 12 (Monterey) or later
Thêm một chút về daemon trong installation (vì nó là feature quan trọng):
Optional: To automatically re-patch after Spotify updates, enable the daemon:
cd work/spotify-no-ads && ./spotify-no-ads.sh daemon on
Troubleshooting section sẽ hữu ích:
## Troubleshooting

- **App won't open**: Try moving it to `/Applications` again or check System Settings → Privacy & Security.
- **Patches fail**: Make sure Spotify is not running. Quit it completely and try again.
- **Ads still show**: The patches may be outdated. Check if a new Spotify version exists and [create an issue](https://github.com/dantefromacctofficial/spotify-no-ads-macos/issues).
Giữ lại (tốt):

Disclaimer rõ ràng
Features list chính xác
Installation step-by-step
How it works table
Uninstall clear
Đề xuất cuối: Thêm badge GitHub star / download count nếu muốn:

![GitHub Stars](https://img.shields.io/github/stars/dantefromacctofficial/spotify-no-ads-macos)
![Latest Release](https://img.shields.io/github/v/release/dantefromacctofficial/spotify-no-ads-macos)
Muốn mình sửa không?

