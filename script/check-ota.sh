#!/bin/bash
#
# check-ota.sh - OTA 版本检测
# 仅检测版本，不执行更新
#

set -euo pipefail

# 配置
OTA_HOST="${OTA_HOST:-www.dreammate.work}"
OTA_URL="https://${OTA_HOST}/api/ota"
CHANNEL="${OTA_CHANNEL:-stable}"
MAX_RETRIES=3
RETRY_INTERVAL=30

# 设备路径配置
API_BINARY="/opt/iclaw/iclaw-manager/admin-api"
WEB_DIST_DIR="/opt/iclaw/iclaw-manager"

# 日志函数
log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*"
}

error() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] ERROR: $*" >&2
}

# 获取当前 admin-api 版本
get_current_api_version() {
    if [[ -x "$API_BINARY" ]]; then
        # 尝试获取版本信息（版本输出在 stderr），提取纯版本号
        local version=$("$API_BINARY" --version 2>&1 | grep -o 'v[0-9]\+\.[0-9]\+\.[0-9]\+-[0-9]\+' | head -1)
        if [[ -n "$version" ]]; then
            echo "$version"
        else
            echo "v0.0.0"
        fi
    else
        echo "not-installed"
    fi
}

# 获取当前前端版本
get_current_web_version() {
    if [[ -d "$WEB_DIST_DIR" ]]; then
        if [[ -f "$WEB_DIST_DIR/index.html" ]]; then
            # 匹配单引号或双引号格式: 'data-version', 'v1.0.0' 或 "data-version", "v1.0.0"
            grep -oE "data-version['\"], ['\"][^'\"]+['\"]" "$WEB_DIST_DIR/index.html" 2>/dev/null | head -1 | grep -oE "v?[0-9]+\.[0-9]+\.[0-9]+-[0-9]+" || echo "unknown"
        else
            echo "unknown"
        fi
    else
        echo "not-installed"
    fi
}

# 检查网络是否就绪
is_network_ready() {
    if ! ip route show default &>/dev/null; then
        return 1
    fi

    if ! curl -s --connect-timeout 3 -k "https://${OTA_HOST}/health" &>/dev/null; then
        return 1
    fi

    return 0
}

# 等待网络就绪
wait_for_network() {
    local attempt=1

    while ! is_network_ready; do
        if [[ $attempt -ge $MAX_RETRIES ]]; then
            error "Network not ready after ${MAX_RETRIES} attempts"
            return 1
        fi

        log "Waiting for network... (${attempt}/${MAX_RETRIES})"
        sleep "$RETRY_INTERVAL"
        ((attempt++))
    done

    return 0
}

# 检查最新版本
check_latest_version() {
    local response
    local status_code

    response=$(curl -s -w "\n%{http_code}" "${OTA_URL}/version/latest?channel=${CHANNEL}" 2>/dev/null) || {
        error "Failed to connect to OTA server"
        return 1
    }

    status_code=$(echo "$response" | tail -1)
    local body
    body=$(echo "$response" | sed '$d')

    if [[ "$status_code" != "200" ]]; then
        error "Failed to check version: HTTP ${status_code}"
        return 1
    fi

    echo "$body"
    return 0
}

# 输出 JSON 格式
output_json() {
    local current_api="$1"
    local current_web="$2"
    local latest_api="$3"
    local latest_web="$4"
    local download_url="$5"
    local size="$6"
    local sha256="$7"
    local changelog="$8"

    cat <<EOF
{
    "current_api_version": "$current_api",
    "current_web_version": "$current_web",
    "latest_api_version": "$latest_api",
    "latest_web_version": "$latest_web",
    "download_url": "$download_url",
    "size": $size,
    "sha256": "$sha256",
    "changelog": "$(echo "$changelog" | tr -d '\n' | sed 's/"/\\"/g')"
}
EOF
}

# 主逻辑
main() {
    local current_api_version=$(get_current_api_version)
    local current_web_version=$(get_current_web_version)

    # 等待网络就绪
    if ! wait_for_network; then
        output_json "$current_api_version" "$current_web_version" "" "" "" 0 "" "Network not ready"
        exit 1
    fi

    # 检查最新版本
    local version_info
    version_info=$(check_latest_version) || {
        output_json "$current_api_version" "$current_web_version" "" "" "" 0 "" "Failed to check version"
        exit 1
    }

    # 解析版本信息
    local latest_api=$(echo "$version_info" | grep -o '"api"[[:space:]]*:[[:space:]]*{[^}]*}' | grep -o '"version":"[^"]*"' | cut -d'"' -f4)
    local latest_web=$(echo "$version_info" | grep -o '"web"[[:space:]]*:[[:space:]]*{[^}]*}' | grep -o '"version":"[^"]*"' | cut -d'"' -f4)
    local api_download_url=$(echo "$version_info" | grep -o '"api"[[:space:]]*:[[:space:]]*{[^}]*}' | grep -o '"download_url":"[^"]*"' | cut -d'"' -f4)
    local web_download_url=$(echo "$version_info" | grep -o '"web"[[:space:]]*:[[:space:]]*{[^}]*}' | grep -o '"download_url":"[^"]*"' | cut -d'"' -f4)
    local api_size=$(echo "$version_info" | grep -o '"api"[[:space:]]*:[[:space:]]*{[^}]*}' | grep -o '"size":[0-9]*' | cut -d':' -f2)
    local web_size=$(echo "$version_info" | grep -o '"web"[[:space:]]*:[[:space:]]*{[^}]*}' | grep -o '"size":[0-9]*' | cut -d':' -f2)
    local changelog=$(echo "$version_info" | grep -o '"changelog":"[^"]*"' | cut -d'"' -f4 | head -c 500)

    # 合并 download_url
    local download_url="$api_download_url"
    if [[ -n "$web_download_url" ]] && [[ "$web_download_url" != "null" ]]; then
        download_url="$api_download_url"  # update-ota.sh 会处理两个下载
    fi

    # 计算总大小
    local total_size=0
    [[ -n "$api_size" ]] && [[ "$api_size" != "null" ]] && total_size=$((total_size + api_size))
    [[ -n "$web_size" ]] && [[ "$web_size" != "null" ]] && total_size=$((total_size + web_size))

    output_json "$current_api_version" "$current_web_version" "$latest_api" "$latest_web" "$download_url" "$total_size" "" "$changelog"
}

main "$@"
