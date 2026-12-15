#!/usr/bin/env bash
# stealth.sh — lớp phòng thủ: audit dấu vết + scrub artifact.
# Không tự patch; chỉ đọc trạng thái và dọn dấu vết trên đĩa.
#
#   stealth.sh footprint <APP> <BACKUP_DIR>
#   stealth.sh strings   <APP> <BACKUP_DIR>
#   stealth.sh artifacts <APP>
#   stealth.sh signature <APP>
#   stealth.sh scrub     <APP>
#
# Exit: 0 = sạch, 1 = có dấu vết cần xử lý.

set -uo pipefail

C_OK=$'\033[32m'; C_BAD=$'\033[31m'; C_WARN=$'\033[33m'; C_DIM=$'\033[2m'; C_0=$'\033[0m'
ok()  { printf "  %sOK  %s %s\n" "$C_OK" "$C_0" "$*"; }
warn(){ printf "  %sWARN%s %s\n" "$C_WARN" "$C_0" "$*"; }
bad() { printf "  %sFAIL%s %s\n" "$C_BAD" "$C_0" "$*"; }
dim() { printf "  %s%s%s\n" "$C_DIM" "$*" "$C_0"; }

cmd=${1:-}; shift || true

case "$cmd" in
# ---------------------------------------------------------------- footprint
footprint)
    APP=$1; BK=$2
    bin="$APP/Contents/MacOS/Spotify"; spa="$APP/Contents/Resources/Apps/xpui.spa"
    rc=0
    [[ -f "$BK/Spotify" && -f "$BK/xpui.spa" ]] || { bad "thiếu backup để so"; exit 1; }

    # 1. binary: đếm byte khác trong phần code (bỏ CodeDirectory cuối file)
    sz=$(stat -f%z "$bin"); lim=$(( sz * 98 / 100 ))
    n=$( (cmp -l "$bin" "$BK/Spotify" 2>/dev/null || true) | awk -v L="$lim" '$1<L' | wc -l | tr -d ' ')
    printf "  binary       : %s byte code khác bản gốc\n" "$n"

    # 2. UI bundle: file nào bị sửa
    tmp=$(mktemp -d "${TMPDIR:-/tmp}/snads-audit.XXXXXX")
    mkdir -p "$tmp/new" "$tmp/old"
    unzip -qo "$spa"     -x / -d "$tmp/new" 2>/dev/null || unzip -qo "$spa"     -d "$tmp/new" 2>/dev/null
    unzip -qo "$BK/xpui.spa" -x / -d "$tmp/old" 2>/dev/null || unzip -qo "$BK/xpui.spa" -d "$tmp/old" 2>/dev/null
    changed=$(diff -rq "$tmp/old" "$tmp/new" 2>/dev/null | sed 's/.*Files .* and //; s/ differ$//' | xargs -n1 basename 2>/dev/null | sort -u)
    cnt=$(printf "%s\n" "$changed" | grep -c . || true)
    printf "  ui bundle    : %s file khác\n" "$cnt"
    if (( cnt > 3 )); then
        bad "nhiều file bị sửa hơn dự kiến (max 3: snapshot.js, snapshot.css, modals.js)"; rc=1
    fi
    printf "%s\n" "$changed" | grep . | sed 's/^/    /'

    # 3. điểm patch trong JS: đúng 3 vị trí, không dư
    f=$(grep -rl 'initialState:{adsEnabled:' "$tmp/new" --include='*.js' 2>/dev/null | head -1 || true)
    if [[ -n "$f" ]]; then
        dim "  ads slice    : $(basename "$f")"
        dim "    adsEnabled:!1 ×$(grep -o 'adsEnabled:!1' "$f" | wc -l | tr -d ' ')  isPremium:!0 ×$(grep -o 'isPremium:!0' "$f" | wc -l | tr -d ' ')"
    fi
    rm -rf "$tmp"
    exit $rc
    ;;

# ------------------------------------------------------------- string-level
strings)
    APP=$1; BK=$2
    bin="$APP/Contents/MacOS/Spotify"
    tmp=$(mktemp -d "${TMPDIR:-/tmp}/snads-str.XXXXXX")
    strings -a -n 8 "$BK/Spotify" | sort -u > "$tmp/old.txt"
    strings -a -n 8 "$bin"        | sort -u > "$tmp/new.txt"
    n=$(diff "$tmp/old.txt" "$tmp/new.txt" | grep -c '^[<>]' || true)
    printf "  string khác  : %s\n" "$n"
    diff "$tmp/old.txt" "$tmp/new.txt" | grep '^[<>]' | sed 's/^/    /' | head -10
    # chuỗi được phép đổi: các URL/slot ad bị vô hiệu hoá + tên updater ở profile hard
    unexpected=$(diff "$tmp/old.txt" "$tmp/new.txt" | grep '^[<>]' \
        | grep -vE 'gabo-receiver|abo-receiver|spclient\.wg\.spotify\.com|desktop-update|esktop-update|^[<>] ?$' || true)
    if [[ -z "$unexpected" ]]; then
        ok "$n chuỗi đổi, tất cả là URL/slot ad bị vô hiệu hoá (không đụng analytics/product-state)"
    else
        bad "có chuỗi ngoài phạm vi ad bị đổi:"; printf "%s\n" "$unexpected" | sed 's/^/    /'
    fi
    rm -rf "$tmp"
    ;;

# ---------------------------------------------------------------- artifacts
artifacts)
    APP=$1
    rc=0
    hits=$(find "$APP" -name '*.bak' -o -name '*.info' -o -name '*.orig' -o -name '*.marker' 2>/dev/null)
    if [[ -n "$hits" ]]; then bad "còn file backup/marker trong bundle:"; printf "%s\n" "$hits" | sed 's/^/    /'; rc=1
    else ok "không có .bak / .info / marker trong bundle"; fi

    q=$(find "$APP" -exec xattr -p com.apple.quarantine {} \; 2>/dev/null | head -1)
    [[ -z "$q" ]] && ok "không còn cờ quarantine" || { bad "còn quarantine flag"; rc=1; }

    # chuỗi nhận diện của chính project trong bundle
    spam=$(unzip -p "$APP/Contents/Resources/Apps/xpui.spa" 2>/dev/null | grep -ac 'spotify-no-ads\|spotx' || true)
    binh=$(strings -a "$APP/Contents/MacOS/Spotify" 2>/dev/null | grep -ac 'spotify-no-ads\|spotx' || true)
    (( spam == 0 && binh == 0 )) && ok "không có chuỗi nhận diện project trong bundle" \
                                 || { bad "bundle còn chứa chuỗi 'spotx'/'spotify-no-ads'"; rc=1; }
    exit $rc
    ;;

# ---------------------------------------------------------------- signature
signature)
    APP=$1
    info=$(codesign -dv --verbose=4 "$APP" 2>&1 || true)
    if grep -q 'Signature=adhoc' <<<"$info"; then
        ok "ký ad-hoc (không có Team ID, không có cert Apple) — không gửi gì lên server"
        dim "    $(grep -E '^(Identifier|Format|Signature|CDHash)' <<<"$info" | tr '\n' ' ')"
    else
        warn "chữ ký không phải ad-hoc — app có thể chưa bị sửa hoặc đã ký lại bằng cert"
    fi
    if codesign --verify --deep --strict "$APP" >/dev/null 2>&1; then ok "chữ ký hợp lệ nội bộ"
    else bad "chữ ký gãy"; exit 1; fi
    ;;

# ------------------------------------------------------------------- scrub
scrub)
    APP=$1
    [[ -d "$APP" ]] || { bad "không thấy $APP"; exit 1; }
    removed=0
    while IFS= read -r f; do [[ -n "$f" ]] && { rm -f "$f"; removed=$((removed+1)); }; done < <(
        find "$APP" \( -name '*.bak' -o -name '*.info' -o -name '*.orig' -o -name '*.marker' \) 2>/dev/null
    )
    (( removed )) && ok "đã xoá $removed file backup/marker trong bundle" || ok "không có gì để xoá"
    xattr -cr "$APP" 2>/dev/null || true
    ok "đã xoá toàn bộ xattr (quarantine, provenance)"
    codesign -f --deep -s - "$APP" 2>/dev/null
    codesign --verify --deep --strict "$APP" >/dev/null 2>&1 && ok "ký lại ad-hoc ok" || bad "ký lại fail"
    exit 0
    ;;

*)
    sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//'
    exit 2
    ;;
esac
