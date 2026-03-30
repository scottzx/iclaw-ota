package service

import (
	"encoding/json"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
)

var scriptBase string

func init() {
	execPath, _ := os.Executable()
	scriptBase = filepath.Join(filepath.Dir(filepath.Dir(execPath)), "script")
}

// SetScriptBase for external use
func SetScriptBase(base string) {
	scriptBase = base
}

// UpdateRequest 更新请求
type UpdateRequest struct {
	Type string `json:"type"` // "api" or "web", empty means both
}

// VersionInfo 版本信息
type VersionInfo struct {
	CurrentAPI  string `json:"current_api_version"`
	CurrentWeb  string `json:"current_web_version"`
	LatestAPI   string `json:"latest_api_version"`
	LatestWeb   string `json:"latest_web_version"`
	DownloadURL string `json:"download_url,omitempty"`
	Size        int64  `json:"size,omitempty"`
	SHA256      string `json:"sha256,omitempty"`
	Changelog   string `json:"changelog,omitempty"`
}

// UpdateResult 更新结果
type UpdateResult struct {
	Success   bool   `json:"success"`
	Message   string `json:"message"`
	APIUpdate bool   `json:"api_updated"`
	WebUpdate bool   `json:"web_updated"`
}

// CheckVersion 检测版本
func CheckVersion() (*VersionInfo, error) {
	cmd := exec.Command(filepath.Join(scriptBase, "check-ota.sh"))
	output, err := cmd.Output()
	if err != nil {
		return nil, err
	}

	var info VersionInfo
	if err := json.Unmarshal(output, &info); err != nil {
		return parseCheckOutput(string(output))
	}

	return &info, nil
}

// ExecuteUpdate 执行更新
func ExecuteUpdate(req UpdateRequest) (*UpdateResult, error) {
	var cmd *exec.Cmd

	if req.Type == "api" {
		cmd = exec.Command(filepath.Join(scriptBase, "update-ota.sh"), "api")
	} else if req.Type == "web" {
		cmd = exec.Command(filepath.Join(scriptBase, "update-ota.sh"), "web")
	} else {
		cmd = exec.Command(filepath.Join(scriptBase, "update-ota.sh"))
	}

	output, err := cmd.CombinedOutput()
	if err != nil {
		return &UpdateResult{
			Success: false,
			Message: string(output),
		}, err
	}

	return parseUpdateOutput(string(output))
}

// parseCheckOutput 解析 check-ota.sh 输出
func parseCheckOutput(output string) (*VersionInfo, error) {
	info := &VersionInfo{}

	lines := strings.Split(strings.TrimSpace(output), "\n")
	for _, line := range lines {
		if strings.Contains(line, "Current API version:") {
			info.CurrentAPI = strings.TrimSpace(strings.Replace(line, "Current API version:", "", 1))
		} else if strings.Contains(line, "Current Web version:") {
			info.CurrentWeb = strings.TrimSpace(strings.Replace(line, "Current Web version:", "", 1))
		} else if strings.Contains(line, "New API version:") {
			info.LatestAPI = strings.TrimSpace(strings.Replace(line, "New API version:", "", 1))
		} else if strings.Contains(line, "New Web version:") {
			info.LatestWeb = strings.TrimSpace(strings.Replace(line, "New Web version:", "", 1))
		}
	}

	return info, nil
}

// parseUpdateOutput 解析 update-ota.sh 输出
func parseUpdateOutput(output string) (*UpdateResult, error) {
	result := &UpdateResult{
		Success: true,
	}

	lines := strings.Split(strings.TrimSpace(output), "\n")
	for _, line := range lines {
		if strings.Contains(line, "API update completed") {
			result.APIUpdate = true
		} else if strings.Contains(line, "Web update completed") {
			result.WebUpdate = true
		} else if strings.Contains(line, "ERROR:") {
			result.Success = false
			result.Message += line + "\n"
		}
	}

	if result.Message == "" {
		result.Message = "Update completed"
	}

	return result, nil
}
