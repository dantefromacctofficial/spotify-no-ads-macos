#!/usr/bin/env bash
# spotify-no-ads — patch Spotify desktop macOS: không quảng cáo audio/video/banner.
#
#   ./spotify-no-ads.sh install     tải bản chính thức mới nhất rồi cài đè và patch
#   ./spotify-no-ads.sh patch       patch bản đang cài (offline)
#   ./spotify-no-ads.sh verify      kiểm tra từng tầng
#   ./spotify-no-ads.sh audit       soi dấu vết: byte đổi, string đổi, artifact, chữ ký
#   ./spotify-no-ads.sh scrub       dọn dấu vết + ký lại
#   ./spotify-no-ads.sh uninstall   trả về bản gốc từ backup
#   ./spotify-no-ads.sh daemon on|off|status   tự patch lại khi Spotify update
#   ./spotify-no-ads.sh info        version + profile + tình trạng
#
# Profile:
#   stealth (mặc định) — update tự động để nguyên, daemon patch lại sau update
#   hard              — chặn update ở tầng byte, version đóng băng
#
# Không cần sudo nếu /Applications/Spotify.app thuộc user hiện tại.
# Backup gốc giữ NGOÀI bundle: ~/Library/Application Support/spotify-no-ads/backup/<ver>/

set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
APP=${SPOTIFY_APP:-/Applications/Spotify.app}
ENGINE="$HERE/lib/engine.pl"
JSPATCH="$HERE/lib/js.pl"
STEALTH="$HERE/lib/stealth.sh"
TABLE="$HERE/patches/native-arm64.tsv"
CACHE="$HOME/Library/Caches/spotify-no-ads"
BKROOT="$HOME/Library/Application Support/spotify-no-ads/backup"
PROFILE=${SPOTIFY_NOADS_PROFILE:-stealth}
AGENT_LABEL="com.spotify-no-ads.repatch"
AGENT_PLIST="$HOME/Library/LaunchAgents/$AGENT_LABEL.plist"
AGENT_LOG="$HOME/Library/Logs/spotify-no-ads.log"
# launchd không đọc được ~/Documents (TCC) → agent chạy bản copy trong Application Support
TOOLDIR="$HOME/Library/Application Support/spotify-no-ads/tool"

BIN="$APP/Contents/MacOS/Spotify"
SPA="$APP/Contents/Resources/Apps/xpui.spa"

c_ok=$'\033[32m'; c_bad=$'\033[31m'; c_dim=$'\033[2m'; c_0=$'\033[0m'
ok()  { printf "  %sOK  %s %s\n" "$c_ok" "$c_0" "$*"; }
bad() { printf "  %sFAIL%s %s\n" "$c_bad" "$c_0" "$*"; }
dim() { printf "  %s%s%s\n" "$c_dim" "$*" "$c_0"; }

need_profile() {
    case "$PROFILE" in hard|stealth) ;; *) echo "profile không hợp lệ: $PROFILE (hard|stealth)"; exit 2 ;; esac
}

app_version() { /usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist" 2>/dev/null; }
app_arch()    { file -b "$BIN" 2>/dev/null | grep -oE 'arm64|x86_64' | head -1; }
app_running() { pgrep -f "Spotify.app/Contents/MacOS/Spotify$" >/dev/null 2>&1; }
backup_dir()  { echo "$BKROOT/$(app_version)"; }

stop_app() {
    app_running || return 0
    osascript -e 'quit app "Spotify"' >/dev/null 2>&1 || true
    for _ in $(seq 1 15); do app_running || return 0; sleep 0.4; done
    pkill -f "Spotify.app/Contents/MacOS/Spotify$" 2>/dev/null || true
    sleep 1
}

# ---------------------------------------------------------------- install
dl_url() {
    case "$(uname -m)" in
        arm64) echo "https://download.scdn.co/SpotifyARM64.dmg" ;;
        *)     echo "https://download.scdn.co/Spotify.dmg" ;;
    esac
}

cmd_install() {
    need_profile
    local url; url=$(dl_url)
    local dmg="$CACHE/$(basename "$url")"
    mkdir -p "$CACHE"

    echo "== tải bản chính thức: $url"
    if [[ -f "$dmg" ]] && hdiutil verify "$dmg" >/dev/null 2>&1 && \
       [[ -z "${SPOTIFY_NOADS_REFRESH:-}" ]] && (( $(date +%s) - $(stat -f%m "$dmg") < 604800 )); then
        ok "dùng lại dmg trong cache: $dmg"
    else
        curl -fSL --retry 2 -o "$dmg.part" "$url"
        mv "$dmg.part" "$dmg"
        ok "dmg $(du -h "$dmg" | cut -f1) → $dmg"
    fi

    local mnt; mnt=$(mktemp -d "${TMPDIR:-/tmp}/spotify-no-ads.XXXXXX")
    trap 'hdiutil detach "$mnt" >/dev/null 2>&1 || true; rmdir "$mnt" 2>/dev/null || true' EXIT
    hdiutil attach -readonly -nobrowse -mountpoint "$mnt" "$dmg" >/dev/null
    [[ -d "$mnt/Spotify.app" ]] || { echo "dmg không có Spotify.app"; exit 1; }

    local ver arch
    ver=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$mnt/Spotify.app/Contents/Info.plist")
    arch=$(file -b "$mnt/Spotify.app/Contents/MacOS/Spotify" | grep -oE 'arm64|x86_64' | head -1)
    ok "bản tải về: $ver ($arch)"

    stop_app
    echo "== xoá bản đang cài: $APP"
    rm -rf "$APP"
    ditto "$mnt/Spotify.app" "$APP"
    xattr -cr "$APP"
    ok "đã cài $ver vào $APP"

    hdiutil detach "$mnt" >/dev/null 2>&1 || true
    rmdir "$mnt" 2>/dev/null || true
    trap - EXIT

    cmd_patch
}

# ------------------------------------------------------------------ patch
cmd_patch() {
    need_profile
    [[ -d "$APP" ]] || { echo "không thấy $APP — chạy: $0 install"; exit 1; }
    stop_app

    local ver arch bdir
    ver=$(app_version); arch=$(app_arch); bdir="$BKROOT/$ver"
    echo "== Spotify $ver ($arch) — profile $PROFILE"

    # 1. backup gốc, giữ ngoài bundle (codesign --deep sẽ ký lại cả .bak trong bundle)
    if [[ ! -f "$bdir/Spotify" || ! -f "$bdir/xpui.spa" ]]; then
        mkdir -p "$bdir"
        cp -p "$BIN" "$bdir/Spotify"
        cp -p "$SPA" "$bdir/xpui.spa"
        shasum -a 256 "$bdir/Spotify" "$bdir/xpui.spa" > "$bdir/SHA256SUMS"
        ok "backup gốc $ver → $bdir"
    else
        ok "backup gốc $ver có sẵn"
    fi

    # 2. patch native
    echo "== patch native"
    chmod u+w "$BIN"
    perl "$ENGINE" --bin "$BIN" --table "$TABLE" \
        --version "$ver" --os macOS --arch "$arch" --profile "$PROFILE"

    # 3. patch UI bundle
    local tmp f
    tmp=$(mktemp -d "${TMPDIR:-/tmp}/spotify-no-ads-spa.XXXXXX")
    unzip -qo "$SPA" -x / -d "$tmp" 2>/dev/null || unzip -qo "$SPA" -d "$tmp"
    f=$(grep -rl 'initialState:{adsEnabled:' "$tmp" --include='*.js' | head -1 || true)
    if [[ -z "$f" ]]; then bad "không thấy ads slice trong bundle UI"; rm -rf "$tmp"; exit 1; fi
    echo "== patch UI: $(basename "$f")"
    perl "$JSPATCH" "$f" || { bad "patch JS trượt"; rm -rf "$tmp"; exit 1; }
    ( cd "$tmp" && zip -qr -X "$SPA.new" . && mv "$SPA.new" "$SPA" )
    ok "xpui.spa đã patch"
    rm -rf "$tmp"

    # 4. scrub + ký
    echo "== scrub + re-sign"
    bash "$STEALTH" scrub "$APP" >/dev/null
    ok "sạch artifact, ký ad-hoc"

    echo
    cmd_verify || true
    echo
    cmd_audit || true
}

# ----------------------------------------------------------------- verify
cmd_verify() {
    local fail=0 ver bdir
    [[ -d "$APP" ]] || { bad "không thấy $APP"; return 1; }
    ver=$(app_version); bdir="$BKROOT/$ver"
    ok "Spotify $ver ($(app_arch))"

    if [[ -f "$bdir/SHA256SUMS" ]] && ( cd "$bdir" && shasum -a 256 -c SHA256SUMS >/dev/null 2>&1 ); then
        ok "backup gốc khớp hash"
    else
        bad "backup gốc thiếu hoặc sai hash ($bdir)"; fail=1
    fi

    if [[ -f "$bdir/Spotify" ]]; then
        local sz lim n off b
        sz=$(stat -f%z "$BIN"); lim=$(( sz * 98 / 100 ))
        n=$( (cmp -l "$BIN" "$bdir/Spotify" 2>/dev/null || true) | awk -v L="$lim" '$1<L' | wc -l | tr -d ' ')
        (( n >= 10 && n <= 400 )) && ok "$n byte patch native trong code" \
                                  || { bad "$n byte khác bản gốc — patch native sai"; fail=1; }
        off=$(grep -abo "desktop-up" "$bdir/Spotify" | head -1 | cut -d: -f1)
        if [[ -n "$off" ]]; then
            b=$(xxd -s "$off" -l 1 -p "$BIN")
            if [[ "$b" == "00" ]]; then dim "updater: đã chặn (profile hard)"
            else dim "updater: để nguyên (profile stealth — update rồi daemon patch lại)"; fi
        fi
    fi

    local tmp f
    tmp=$(mktemp -d "${TMPDIR:-/tmp}/spotify-no-ads-v.XXXXXX")
    unzip -qo "$SPA" -x / -d "$tmp" 2>/dev/null || unzip -qo "$SPA" -d "$tmp" 2>/dev/null
    f=$(grep -rl 'initialState:{adsEnabled:' "$tmp" --include='*.js' 2>/dev/null | head -1 || true)
    if [[ -z "$f" ]]; then
        bad "không thấy ads slice trong xpui.spa"; fail=1
    elif grep -q 'initialState:{adsEnabled:!1,isPremium:!0' "$f"; then
        ok "ads slice: isPremium bật, adsEnabled tắt"
        grep -qE 'setAdsEnabled:[A-Za-z_$]+=>\{[A-Za-z_$]+\.adsEnabled=!1\}' "$f" \
            && ok "setAdsEnabled ép false" || { bad "setAdsEnabled chưa ép false"; fail=1; }
        grep -qE 'setPremium:\([^)]*\)=>\{[A-Za-z_$]+\.isPremium=!0\}' "$f" \
            && ok "setPremium ép true (UI premium)" || { bad "setPremium chưa ép true"; fail=1; }
    else
        bad "ads slice chưa patch"; fail=1
    fi
    rm -rf "$tmp"

    codesign --verify --deep --strict "$APP" >/dev/null 2>&1 && ok "codesign ok" || { bad "codesign fail"; fail=1; }
    app_running && dim "Spotify đang chạy — quit rồi mở lại để nạp patch"

    echo
    if (( fail )); then echo "KẾT LUẬN: chưa sạch."; return 1; fi
    echo "KẾT LUẬN: sạch quảng cáo."
}

# ------------------------------------------------------------------ audit
cmd_audit() {
    [[ -d "$APP" ]] || { echo "chưa cài"; exit 1; }
    local bdir; bdir=$(backup_dir)
    [[ -f "$bdir/Spotify" ]] || { echo "không có backup để audit"; exit 1; }
    echo "== dấu vết trên đĩa (những gì máy này thấy được)"
    bash "$STEALTH" footprint "$APP" "$bdir" || true
    bash "$STEALTH" strings   "$APP" "$bdir" || true
    bash "$STEALTH" artifacts "$APP" || true
    bash "$STEALTH" signature "$APP" || true
    echo
    dim "server Spotify không đọc được: file trên đĩa, chữ ký, byte trong binary."
    dim "server chỉ thấy: request/response, telemetry, app_version, và việc không có ad impression."
}

# ------------------------------------------------------------------ scrub
cmd_scrub() {
    [[ -d "$APP" ]] || { echo "chưa cài"; exit 1; }
    bash "$STEALTH" scrub "$APP"
}

# --------------------------------------------------------------- uninstall
cmd_uninstall() {
    stop_app
    local ver bdir
    ver=$(app_version); bdir="$BKROOT/$ver"
    if [[ ! -f "$bdir/Spotify" || ! -f "$bdir/xpui.spa" ]]; then
        echo "không có backup cho $ver trong $bdir — cài lại từ dmg: $0 install"
        exit 1
    fi
    cp -p "$bdir/Spotify" "$BIN"   && ok "restore binary"
    cp -p "$bdir/xpui.spa" "$SPA"  && ok "restore UI bundle"
    xattr -cr "$APP"
    codesign -f --deep -s - "$APP" 2>/dev/null || true
    codesign --verify --deep --strict "$APP" >/dev/null 2>&1 && ok "codesign ok" || bad "codesign fail"
    echo "đã trả về bản gốc $ver."
}

# ----------------------------------------------------------------- agent
cmd_daemon() {
    local action=${1:-status}
    case "$action" in
    on)
        mkdir -p "$(dirname "$AGENT_PLIST")" "$(dirname "$AGENT_LOG")"
        # copy tool ra ngoài thư mục bị TCC chặn để launchd chạy được
        rm -rf "$TOOLDIR"
        mkdir -p "$TOOLDIR"
        ditto "$HERE" "$TOOLDIR"
        chmod +x "$TOOLDIR/spotify-no-ads.sh" "$TOOLDIR"/lib/*.sh "$TOOLDIR"/lib/*.pl 2>/dev/null || true
        cat > "$AGENT_PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key><string>$AGENT_LABEL</string>
    <key>ProgramArguments</key>
    <array>
        <string>/bin/bash</string>
        <string>-lc</string>
        <string>SPOTIFY_NOADS_PROFILE=${PROFILE} "$TOOLDIR/spotify-no-ads.sh" autopatch</string>
    </array>
    <key>WatchPaths</key>
    <array><string>$APP</string></array>
    <key>RunAtLoad</key><true/>
    <key>ThrottleInterval</key><integer>300</integer>
    <key>StandardOutPath</key><string>$AGENT_LOG</string>
    <key>StandardErrorPath</key><string>$AGENT_LOG</string>
</dict>
</plist>
PLIST
        plutil -lint "$AGENT_PLIST" >/dev/null || { bad "plist lỗi"; exit 1; }
        launchctl bootout "gui/$(id -u)/$AGENT_LABEL" >/dev/null 2>&1 || true
        launchctl bootstrap "gui/$(id -u)" "$AGENT_PLIST"
        ok "đã bật: tự verify khi $APP đổi (update xong → patch lại)"
        dim "tool copy: $TOOLDIR"
        dim "log      : $AGENT_LOG"
        ;;
    off)
        launchctl bootout "gui/$(id -u)/$AGENT_LABEL" >/dev/null 2>&1 || true
        rm -f "$AGENT_PLIST"
        ok "đã tắt daemon"
        ;;
    status)
        if launchctl print "gui/$(id -u)/$AGENT_LABEL" >/dev/null 2>&1; then
            ok "daemon đang chạy ($AGENT_LABEL)"
            launchctl print "gui/$(id -u)/$AGENT_LABEL" 2>/dev/null | grep -E 'state|program|path' | head -4 | sed 's/^/    /'
        else
            dim "daemon: tắt"
        fi
        ;;
    *) echo "dùng: $0 daemon on|off|status"; exit 2 ;;
    esac
}

# -------------------------------------------------------------- autopatch
cmd_autopatch() {
    [[ -d "$APP" ]] || exit 0
    local lock="${TMPDIR:-/tmp}/spotify-no-ads.autopatch.lock"
    mkdir "$lock" 2>/dev/null || exit 0
    trap 'rmdir "$lock" 2>/dev/null || true' EXIT

    if cmd_verify >/dev/null 2>&1; then
        echo "$(date '+%F %T') verify ok — không cần patch"
        exit 0
    fi
    echo "$(date '+%F %T') verify fail — patch lại ($(app_version))"
    cmd_patch >>"$AGENT_LOG" 2>&1 || { echo "$(date '+%F %T') patch fail — xem $AGENT_LOG"; exit 1; }
    echo "$(date '+%F %T') patch xong"
}

# -------------------------------------------------------------------- info
cmd_info() {
    [[ -d "$APP" ]] || { echo "chưa cài"; exit 1; }
    local ver bdir
    ver=$(app_version); bdir="$BKROOT/$ver"
    echo "app      : $APP"
    echo "version  : $ver"
    echo "arch     : $(app_arch)"
    echo "profile  : $PROFILE"
    echo "backup   : $( [[ -f "$bdir/Spotify" ]] && echo "$bdir" || echo none )"
    cmd_verify >/dev/null 2>&1 && echo "state    : sạch" || echo "state    : CHƯA patch"
    if launchctl print "gui/$(id -u)/$AGENT_LABEL" >/dev/null 2>&1; then echo "daemon   : on"; else echo "daemon   : off"; fi
}

# Bảng tính năng: cái gì client mở được thì báo ON, cái gì server giữ thì báo phụ thuộc.
cmd_features() {
    [[ -d "$APP" ]] || { echo "chưa cài"; exit 1; }
    local on=0
    cmd_verify >/dev/null 2>&1 && on=1
    if (( on )); then
        ok "Chặn quảng cáo audio + banner"
        ok "Ẩn upsell Premium (isPremium UI)"
        ok "Repeat / loop 1 bài + loop danh sách"
        ok "Skip tới/lui không giới hạn, seek tự do"
        ok "Crossfade"
        ok "Music video không cần Premium"
        echo "LIMIT: Chất lượng 320 kbps / lossless — server cấp theo tài khoản"
        echo "LIMIT: Tải offline — server cấp theo tài khoản"
    else
        bad "chưa patch — chưa có tính năng nào"
    fi
}

case "${1:-}" in
    install)   cmd_install ;;
    patch)     cmd_patch ;;
    verify)    cmd_verify ;;
    audit)     cmd_audit ;;
    scrub)     cmd_scrub ;;
    uninstall) cmd_uninstall ;;
    daemon)    shift; cmd_daemon "${1:-status}" ;;
    autopatch) cmd_autopatch ;;
    info)      cmd_info ;;
    features)  cmd_features ;;
    *) sed -n '2,22p' "$0" | sed 's/^# \{0,1\}//' ;;
esac
