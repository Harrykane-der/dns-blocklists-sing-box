#!/bin/bash
set -euo pipefail

# Configuration
# Set SING_BOX_CHANNEL="testing" (default) to always track the newest
# prerelease (alpha/beta/rc) on GitHub Releases, or set SING_BOX_VERSION to pin
# a specific version (e.g. "1.15.0-alpha.16").
SING_BOX_CHANNEL="${SING_BOX_CHANNEL:-testing}"
SING_BOX_VERSION="${SING_BOX_VERSION:-}"
WORK_DIR="rule-set"
PARALLEL_JOBS="${PARALLEL_JOBS:-8}"

mkdir -p "$WORK_DIR"
# Keep TMP_DIR on the same filesystem as WORK_DIR so the final `mv` stays atomic.
TMP_DIR="$(mktemp -d "${WORK_DIR}/.tmp-XXXXXX")"
trap 'rm -rf "$TMP_DIR"' EXIT

# Per-rule conversion stats are written as TSV from parallel workers (atomic
# small-line appends), then formatted into the release body Markdown at the end.
STATS_FILE="${TMP_DIR}/_stats.tsv"
: > "$STATS_FILE"
RELEASE_BODY="${RELEASE_BODY:-conversion-stats.md}"
RULE_NAMES="${RULE_NAMES:-rule-names.txt}"

# URLs for DNS Blocklists (AdGuard Home / domain list format).
declare -A RULES
RULES=(
    # Harrykane-der
    ["adblock"]="https://github.com/Harrykane-der/AdRules/raw/refs/heads/main/dns.txt"
    # HaGeZi Multi-Purpose
    ["hagezi-light"]="https://raw.githubusercontent.com/hagezi/dns-blocklists/main/adblock/light.txt"
    ["hagezi-normal"]="https://raw.githubusercontent.com/hagezi/dns-blocklists/main/adblock/multi.txt"
    ["hagezi-pro"]="https://raw.githubusercontent.com/hagezi/dns-blocklists/main/adblock/pro.txt"
    ["hagezi-pro-plus"]="https://raw.githubusercontent.com/hagezi/dns-blocklists/main/adblock/pro.plus.txt"
    ["hagezi-ultimate"]="https://raw.githubusercontent.com/hagezi/dns-blocklists/main/adblock/ultimate.txt"

    # Conventional
    ["1hosts-lite"]="https://cdn.jsdelivr.net/gh/badmojr/1Hosts@master/Lite/adblock.txt"
    ["1hosts-xtra"]="https://cdn.jsdelivr.net/gh/badmojr/1Hosts@master/Xtra/adblock.txt"
    ["adaway"]="https://adaway.org/hosts.txt"
    ["adguard-dns-filter"]="https://adguardteam.github.io/AdGuardSDNSFilter/Filters/filter.txt"
    ["aw-avenue-ads"]="https://raw.githubusercontent.com/TG-Twilight/AWAvenue-Ads-Rule/main/AWAvenue-Ads-Rule.txt"
    ["dan-pollock"]="https://someonewhocares.org/hosts/zero/hosts"
    ["disconnect-ads"]="https://s3.amazonaws.com/lists.disconnect.me/simple_ad.txt"
    ["goodbye-ads"]="https://raw.githubusercontent.com/jerryn70/GoodbyeAds/master/Hosts/GoodbyeAds.txt"
    ["oisd-small"]="https://small.oisd.nl/"
    ["oisd-big"]="https://big.oisd.nl/"
    ["peter-lowe"]="https://pgl.yoyo.org/adservers/serverlist.php?hostformat=adblockplus&showintro=1&mimetype=plaintext"
    ["shadowwhisperer-tracking"]="https://raw.githubusercontent.com/ShadowWhisperer/BlockLists/master/Lists/Tracking"
    ["steven-black"]="https://raw.githubusercontent.com/StevenBlack/hosts/master/hosts"
    ["frogeye-firstparty"]="https://hostfiles.frogeye.fr/firstparty-trackers-hosts.txt"

    # Other
    ["dandelion-sprout-push"]="https://raw.githubusercontent.com/DandelionSprout/adfilt/master/AdGuard%20Home%20Compilation%20List/AdGuardHomeCompilationList-Notifications.txt"
    ["hagezi-allowlist-referral"]="https://raw.githubusercontent.com/hagezi/dns-blocklists/main/adblock/whitelist-referral.txt"
    ["hagezi-anti-piracy"]="https://raw.githubusercontent.com/hagezi/dns-blocklists/main/adblock/anti.piracy.txt"
    ["hagezi-tracker-apple"]="https://raw.githubusercontent.com/hagezi/dns-blocklists/main/adblock/native.apple.txt"
    ["hagezi-gambling"]="https://raw.githubusercontent.com/hagezi/dns-blocklists/main/adblock/gambling.txt"
    ["hagezi-tracker-oppo-realme"]="https://raw.githubusercontent.com/hagezi/dns-blocklists/main/adblock/native.oppo-realme.txt"
    ["hagezi-tracker-samsung"]="https://raw.githubusercontent.com/hagezi/dns-blocklists/main/adblock/native.samsung.txt"
    ["hagezi-tracker-vivo"]="https://raw.githubusercontent.com/hagezi/dns-blocklists/main/adblock/native.vivo.txt"
    ["hagezi-tracker-windows"]="https://raw.githubusercontent.com/hagezi/dns-blocklists/main/adblock/native.winoffice.txt"
    ["hagezi-tracker-xiaomi"]="https://raw.githubusercontent.com/hagezi/dns-blocklists/main/adblock/native.xiaomi.txt"
    ["mullvad-social"]="https://raw.githubusercontent.com/mullvad/dns-blocklists/main/output/doh/doh_social.txt"
    ["no-google"]="https://raw.githubusercontent.com/nickspaargaren/no-google/master/pihole-google-adguard.txt"
    ["oisd-nsfw"]="https://nsfw.oisd.nl/"
    ["smart-tv"]="https://raw.githubusercontent.com/Perflyst/PiHoleBlocklist/master/SmartTV-AGH.txt"
    ["shadowwhisperer-dating"]="https://raw.githubusercontent.com/ShadowWhisperer/BlockLists/master/Lists/Dating"
    ["hagezi-nsfw"]="https://raw.githubusercontent.com/hagezi/dns-blocklists/main/adblock/nsfw.txt"
    ["hagezi-popup-ads"]="https://raw.githubusercontent.com/hagezi/dns-blocklists/main/adblock/popupads.txt"
    ["hagezi-safesearch"]="https://raw.githubusercontent.com/hagezi/dns-blocklists/main/adblock/nosafesearch.txt"
    ["hagezi-social"]="https://raw.githubusercontent.com/hagezi/dns-blocklists/main/adblock/social.txt"
    ["hagezi-tracker-amazon"]="https://raw.githubusercontent.com/hagezi/dns-blocklists/main/adblock/native.amazon.txt"
    ["hagezi-tracker-huawei"]="https://raw.githubusercontent.com/hagezi/dns-blocklists/main/adblock/native.huawei.txt"
    ["hagezi-tracker-lg-webos"]="https://raw.githubusercontent.com/hagezi/dns-blocklists/main/adblock/native.lgwebos.txt"
    ["hagezi-tracker-roku"]="https://raw.githubusercontent.com/hagezi/dns-blocklists/main/adblock/native.roku.txt"
    ["hagezi-tracker-tiktok"]="https://raw.githubusercontent.com/hagezi/dns-blocklists/main/adblock/native.tiktok.txt"
    ["oisd-nsfw-small"]="https://nsfw-small.oisd.nl/"
    ["windows-spy-blocker"]="https://raw.githubusercontent.com/crazy-max/WindowsSpyBlocker/master/data/hosts/spy.txt"

    # Regional
    ["chn-adrules"]="https://raw.githubusercontent.com/Cats-Team/AdRules/main/dns.txt"
    ["chn-anti-ad"]="https://anti-ad.net/adguard.txt"
    ["hun-hufilter"]="https://cdn.jsdelivr.net/gh/hufilter/hufilter@gh-pages/hufilter-dns.txt"
    ["idn-abpindo"]="https://raw.githubusercontent.com/ABPindo/indonesianadblockrules/master/subscriptions/aghome.txt"
    ["irn-persianblocker"]="https://raw.githubusercontent.com/MasterKia/PersianBlocker/main/PersianBlockerHosts.txt"
    ["isr-easylist-hebrew"]="https://raw.githubusercontent.com/easylist/EasyListHebrew/master/hosts.txt"
    ["kor-list-kr"]="https://cdn.jsdelivr.net/gh/adguardteam/HostlistsRegistry@main/assets/filter_25.txt"
    ["kor-youlist"]="https://raw.githubusercontent.com/yous/YousList/master/hosts.txt"
    ["mkd-macedonian"]="https://raw.githubusercontent.com/cchevy/macedonian-pi-hole-blocklist/master/hosts.txt"
    ["nor-dandelion-sprout"]="https://raw.githubusercontent.com/DandelionSprout/adfilt/master/NorwegianExperimentalList%20alternate%20versions/NordicFiltersAdGuardHome.txt"
    ["pol-filters"]="https://raw.githubusercontent.com/MajkiIT/polish-ads-filter/master/polish-pihole-filters/hostfile.txt"
    ["swe-frellwits"]="https://raw.githubusercontent.com/lassekongo83/Frellwits-filter-lists/master/Frellwits-Swedish-Hosts-File.txt"
    ["tur-turkish-ad-hosts"]="https://raw.githubusercontent.com/symbuzzer/Turkish-Ad-Hosts/main/adguard/filter.txt"
    ["vnm-abpvn"]="https://abpvn.com/android/abpvn.txt"
    ["pol-cert-polska"]="https://adguardteam.github.io/HostlistsRegistry/assets/filter_41.txt"

    # Security
    ["security-phishing"]="https://malware-filter.gitlab.io/malware-filter/phishing-filter-agh.txt"
    ["dandelion-sprout-anti-malware"]="https://raw.githubusercontent.com/DandelionSprout/adfilt/master/Alternate%20versions%20Anti-Malware%20List/AntiMalwareAdGuardHome.txt"
    ["hagezi-badware-hoster"]="https://raw.githubusercontent.com/hagezi/dns-blocklists/main/adblock/hoster.txt"
    ["hagezi-dyndns"]="https://raw.githubusercontent.com/hagezi/dns-blocklists/main/adblock/dyndns.txt"
    ["hagezi-bypass"]="https://raw.githubusercontent.com/hagezi/dns-blocklists/main/adblock/doh-vpn-proxy-bypass.txt"
    ["hagezi-abused-tlds"]="https://raw.githubusercontent.com/hagezi/dns-blocklists/main/adblock/spam-tlds.txt"
    ["hagezi-tif"]="https://raw.githubusercontent.com/hagezi/dns-blocklists/main/adblock/tif.txt"
    ["hagezi-url-shortener"]="https://raw.githubusercontent.com/hagezi/dns-blocklists/main/adblock/urlshortener.txt"
    ["mullvad-privacy"]="https://raw.githubusercontent.com/mullvad/dns-blocklists/main/output/doh/doh_privacy.txt"
    ["nocoin"]="https://raw.githubusercontent.com/hoshsadiq/adblock-nocoin-list/master/hosts.txt"
    ["phishing-army"]="https://phishing.army/download/phishing_army_blocklist_extended.txt"
    ["scam-blocklist"]="https://raw.githubusercontent.com/durablenapkin/scamblocklist/master/adguard.txt"
    ["shadowwhisperer-malware"]="https://raw.githubusercontent.com/ShadowWhisperer/BlockLists/master/Lists/Malware"
    ["stalkerware"]="https://raw.githubusercontent.com/AssoEchap/stalkerware-indicators/master/generated/hosts"
    ["big-list-hacked-malware"]="https://raw.githubusercontent.com/mitchellkrogza/The-Big-List-of-Hacked-Malware-Web-Sites/master/hosts"
    ["hagezi-doh"]="https://raw.githubusercontent.com/hagezi/dns-blocklists/main/adblock/doh.txt"
    ["hagezi-fake"]="https://raw.githubusercontent.com/hagezi/dns-blocklists/main/adblock/fake.txt"
    ["ublock-badware"]="https://adguardteam.github.io/HostlistsRegistry/assets/filter_50.txt"
)

# Resolve latest sing-box release tag from GitHub Releases API.
# When SING_BOX_CHANNEL="testing", pick the newest prerelease/testing tag
# (alpha/beta/rc) instead of /releases/latest (stable only).
resolve_sing_box_version() {
    local -a curl_opts=(-fsSL --retry 3 --retry-delay 2 --connect-timeout 10 --max-time 30
        -H "Accept: application/vnd.github+json"
        -A "Mozilla/5.0 (dns-blocklists-sing-box)")
    if [ -n "${GITHUB_TOKEN:-}" ]; then
        curl_opts+=(-H "Authorization: Bearer ${GITHUB_TOKEN}")
    fi

    if [ "$SING_BOX_CHANNEL" = "testing" ]; then
        local json tag
        json=$(curl "${curl_opts[@]}" "https://api.github.com/repos/SagerNet/sing-box/releases?per_page=30" 2>/dev/null) || return 1
        if command -v jq >/dev/null 2>&1; then
            tag=$(printf '\%s' "$json" | jq -r '
                [.[] | select(.draft == false)
                 | select(.prerelease == true or (.tag_name | test("-(alpha|beta|rc|testing)"; "i")))]
                | first
                | .tag_name // empty
            ' 2>/dev/null)
        else
            tag=$(printf '\%s' "$json" \
                | grep -oE '"tag_name"[[:space:]]*:[[:space:]]*"v?[^"]+"' \
                | sed -E 's/.*"v?([^"]+)".*/\1/' \
                | grep -iE -- '-(alpha|beta|rc|testing)' \
                | head -n1)
        fi
        tag="${tag#v}"
        [ -n "$tag" ] && printf '\%s\n' "$tag"
    else
        local tag
        tag=$(curl "${curl_opts[@]}" "https://api.github.com/repos/SagerNet/sing-box/releases/latest" 2>/dev/null \
            | sed -n 's/.*"tag_name"[[:space:]]*:[[:space:]]*"v\{0,1\}\([^"]*\)".*/\1/p' \
            | head -n1)
        [ -n "$tag" ] && printf '\%s\n' "$tag"
    fi
}

if [ -z "$SING_BOX_VERSION" ]; then
    latest_ver=$(resolve_sing_box_version || true)
    if [ -n "$latest_ver" ]; then
        SING_BOX_VERSION="$latest_ver"
    elif [ -x "./sing-box" ]; then
        local_ver=$(./sing-box version 2>/dev/null | awk '/version/ {print $3; exit}')
        [ -n "$local_ver" ] && SING_BOX_VERSION="$local_ver"
    fi
    if [ -z "$SING_BOX_VERSION" ]; then
        echo "Error: Failed to resolve latest sing-box (${SING_BOX_CHANNEL}) version from GitHub."
        exit 1
    fi
fi

# 1. Download sing-box if missing, or if the local binary is a different version
# than $SING_BOX_VERSION.
need_sing_box=1
if [ -x "./sing-box" ] && ./sing-box version 2>/dev/null | grep -qF "$SING_BOX_VERSION"; then
    need_sing_box=0
fi
if [ "$need_sing_box" -eq 1 ]; then
    echo "Downloading sing-box v${SING_BOX_VERSION} (${SING_BOX_CHANNEL})..."
    ARCH=$(uname -m)
    case $ARCH in
        x86_64)  SB_ARCH="amd64" ;;
        aarch64) SB_ARCH="arm64" ;;
        *)       echo "Unsupported architecture: $ARCH"; exit 1 ;;
    esac

    curl -fsSL --retry 3 --retry-delay 2 --connect-timeout 10 --max-time 120 \
        "
