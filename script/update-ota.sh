#!/bin/bash
#
# update-ota.sh - OTA 更新执行
# 执行下载、解压、部署、删除 tmp
#

set -euo pipefail

# 配置
OTA_HOST="${OTA_HOST:-www.dreammate.work}"
OTA_URL="https://${OTA_HOST}/api/ota"
OTA_RELEASES="https://${OTA_HOST}/ota/releases"
CHANNEL="${OTA_CHANNEL:-stable}"

# 设备路径配置
API_BINARY="/opt/iclaw/iclaw-manager/admin-api"
WEB_DIST_DIR="/opt/iclaw/iclaw-manager"
SERVICE_NAME="iclaw-manager"

# 日志函数
log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*"
}

error() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] ERROR: $*" >&2
}

# 获取当前版本
get_current_api_version() {
    if [[ -x "$API_BINARY" ]]; then
        # 版本输出在 stderr，提取纯版本号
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

# 获取版本信息
get_version_info() {
    local response
    response=$(curl -s "${OTA_URL}/version/latest?channel=${CHANNEL}" 2>/dev/null) || {
        error "Failed to connect to OTA server"
        return 1
    }
    echo "$response"
}

# 更新 API
update_api() {
    local github_url="$1"
    local version="$2"
    local tmp_dir="/tmp/release/${version}"
    local tmp_file="${tmp_dir}/admin-api"
    local backup_file="${API_BINARY}.bak"

    # 确保目录存在
    mkdir -p "$tmp_dir"

    # 检查缓存
    if [[ -f "$tmp_file" ]] && [[ -s "$tmp_file" ]]; then
        log "Found cached admin-api for $version, using it"
    else
        # 优先使用服务器下载
        local server_url="${OTA_RELEASES}/${version}/admin-api"
        local download_url="$server_url"

        log "Downloading admin-api from server: $server_url"

        if ! curl -s -L -o "$tmp_file" "$server_url" --connect-timeout 10 --max-time 120; then
            log "Server download failed, trying GitHub fallback: $github_url"
            download_url="$github_url"
            if ! curl -s -L -o "$tmp_file" "$github_url" --connect-timeout 10 --max-time 120; then
                error "Failed to download admin-api from both server and GitHub"
                rm -rf "$tmp_dir"
                return 1
            fi
        fi
    fi

    # 验证文件（如果有 file 命令）
    if command -v file &>/dev/null; then
        if ! file "$tmp_file" | grep -q "ELF.*ARM.*64"; then
            error "Downloaded file is not a valid ARM64 ELF binary"
            rm -f "$tmp_file"
            return 1
        fi
    else
        log "Skipping ELF validation (file command not available)"
    fi

    # 备份旧版本
    if [[ -f "$API_BINARY" ]]; then
        log "Backing up current version..."
        cp "$API_BINARY" "$backup_file"
    fi

    # 替换文件
    log "Installing new version..."
    chmod +x "$tmp_file"
    mv -f "$tmp_file" "$API_BINARY"

    log "API update completed successfully"
    return 0
}

# 更新 Web
update_web() {
    local github_url="$1"
    local version="$2"
    local tmp_dir="/tmp/release/${version}"
    local tmp_file="${tmp_dir}/dist.zip"
    local tmp_extract_dir="${tmp_dir}/dist"
    local backup_dir="${WEB_DIST_DIR}.bak"

    # 确保目录存在
    mkdir -p "$tmp_dir"

    # 检查缓存
    if [[ -f "$tmp_file" ]] && [[ -s "$tmp_file" ]]; then
        log "Found cached dist.zip for $version, using it"
    else
        # 优先使用服务器下载
        local server_url="${OTA_RELEASES}/${version}/dist.zip"
        local download_url="$server_url"

        log "Downloading web from server: $server_url"

        if ! curl -s -L -o "$tmp_file" "$server_url" --connect-timeout 10 --max-time 120; then
            log "Server download failed, trying GitHub fallback: $github_url"
            download_url="$github_url"
            if ! curl -s -L -o "$tmp_file" "$github_url" --connect-timeout 10 --max-time 120; then
                error "Failed to download web from both server and GitHub"
                rm -rf "$tmp_dir"
                return 1
            fi
        fi
    fi

    # 备份旧版本
    if [[ -d "$WEB_DIST_DIR" ]]; then
        log "Backing up current web..."
        rm -rf "$backup_dir"
        cp -r "$WEB_DIST_DIR" "$backup_dir"
    fi

    # 解压覆盖
    log "Installing new web..."
    rm -rf "$tmp_extract_dir"
    mkdir -p "$tmp_extract_dir"

    # 尝试多种解压方式
    if command -v unzip &>/dev/null; then
        unzip -o "$tmp_file" -d "$tmp_extract_dir"
    elif command -v python3 &>/dev/null; then
        python3 -c "import zipfile; zipfile.ZipFile('$tmp_file').extractall('$tmp_extract_dir')"
    elif command -v python &>/dev/null; then
        python -c "import zipfile; zipfile.ZipFile('$tmp_file').extractall('$tmp_extract_dir')"
    else
        error "No unzip or python available to extract zip file"
        rm -rf "$tmp_dir"
        return 1
    fi

    # 移动文件到目标目录
    if [[ -d "$tmp_extract_dir/dist" ]]; then
        rm -rf "${WEB_DIST_DIR:?}/"*
        cp -r "$tmp_extract_dir/dist/"* "$WEB_DIST_DIR/"
    else
        # 假设 zip 内容直接是文件
        cp -r "$tmp_extract_dir/"* "$WEB_DIST_DIR/"
    fi

    # 清理
    rm -rf "$tmp_dir"

    log "Web update completed successfully"
    return 0
}

# 清理 tmp 文件（保留缓存目录）
cleanup_tmp() {
    # 可选：清理旧版本缓存（保留当前版本）
    log "Cleanup completed"
}

# 比较版本
is_newer_version() {
    local new_version="$1"
    local current_version="$2"

    if [[ "$current_version" == "unknown" ]] || [[ "$current_version" == "not-installed" ]]; then
        return 0
    fi

    if [[ "$new_version" == "$current_version" ]]; then
        return 1
    fi

    echo -e "${new_version}\n${current_version}" | sort -V | tail -1 | grep -q "^${new_version}$"
}

# 主逻辑
main() {
    local update_type="${1:-both}"  # "api", "web", "both"

    log "Starting OTA update... (type: $update_type)"
    log "Current API version: $(get_current_api_version)"
    log "Current Web version: $(get_current_web_version)"

    # 检查网络
    if ! is_network_ready; then
        error "Network not ready"
        exit 1
    fi

    # 获取版本信息
    local version_info
    version_info=$(get_version_info) || {
        error "Failed to get version info"
        exit 1
    }

    # 解析下载链接
    local api_github_url=$(echo "$version_info" | grep -o '"api"[[:space:]]*:[[:space:]]*{[^}]*}' | grep -o '"download_url":"[^"]*"' | cut -d'"' -f4)
    local web_github_url=$(echo "$version_info" | grep -o '"web"[[:space:]]*:[[:space:]]*{[^}]*}' | grep -o '"download_url":"[^"]*"' | cut -d'"' -f4)
    local latest_version=$(echo "$version_info" | grep -o '"api"[[:space:]]*:[[:space:]]*{[^}]*}' | grep -o '"version":"[^"]*"' | cut -d'"' -f4)

    local api_updated=false
    local web_updated=false

    # 更新 API
    if [[ "$update_type" == "api" ]] || [[ "$update_type" == "both" ]]; then
        if [[ -n "$api_github_url" ]] && [[ "$api_github_url" != "null" ]]; then
            if update_api "$api_github_url" "$latest_version"; then
                api_updated=true
            else
                error "API update failed"
            fi
        else
            log "No API update available"
        fi
    fi

    # 更新 Web
    if [[ "$update_type" == "web" ]] || [[ "$update_type" == "both" ]]; then
        if [[ -n "$web_github_url" ]] && [[ "$web_github_url" != "null" ]]; then
            if update_web "$web_github_url" "$latest_version"; then
                web_updated=true
            else
                error "Web update failed"
            fi
        else
            log "No Web update available"
        fi
    fi

    # 重启服务
    if [[ "$api_updated" == "true" ]] || [[ "$web_updated" == "true" ]]; then
        log "Restarting ${SERVICE_NAME} service..."
        systemctl restart "$SERVICE_NAME"
        log "Service restarted"
    fi

    # 清理
    cleanup_tmp

    # 输出结果
    echo ""
    echo "=== Update Summary ==="
    echo "API Updated: $api_updated"
    echo "Web Updated: $web_updated"
    echo "====================="

    if [[ "$api_updated" == "true" ]] || [[ "$web_updated" == "true" ]]; then
        log "Update completed successfully"
    else
        log "No updates were performed"
    fi
}

main "$@"
