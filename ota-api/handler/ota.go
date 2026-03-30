package handler

import (
	"iclaw-ota/service"
	"net/http"

	"github.com/gin-gonic/gin"
)

// CheckOtaUpdate 检测 OTA 版本
func CheckOtaUpdate(c *gin.Context) {
	result, err := service.CheckVersion()
	if err != nil {
		c.JSON(http.StatusOK, gin.H{
			"success": false,
			"error":   err.Error(),
		})
		return
	}

	c.JSON(http.StatusOK, gin.H{
		"success": true,
		"data":    result,
	})
}

// ExecuteUpdate 执行 OTA 更新
func ExecuteUpdate(c *gin.Context) {
	var req service.UpdateRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		// 如果没有 body，使用默认更新流程
		req = service.UpdateRequest{}
	}

	result, err := service.ExecuteUpdate(req)
	if err != nil {
		c.JSON(http.StatusOK, gin.H{
			"success": false,
			"error":   err.Error(),
		})
		return
	}

	c.JSON(http.StatusOK, gin.H{
		"success": true,
		"data":    result,
	})
}
