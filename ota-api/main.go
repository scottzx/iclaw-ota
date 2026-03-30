package main

import (
	"iclaw-ota/handler"

	"github.com/gin-gonic/gin"
)

func main() {
	r := gin.Default()

	// 根路径重定向到 /ui/ota.html
	r.GET("/", func(c *gin.Context) {
		c.Redirect(301, "/ui/ota.html")
	})

	// 静态文件
	r.Static("/ui", "/opt/iclaw-ota/bin")

	// OTA routes
	r.GET("/ota/check", handler.CheckOtaUpdate)
	r.POST("/ota/update", handler.ExecuteUpdate)

	// Health check
	r.GET("/health", func(c *gin.Context) {
		c.JSON(200, gin.H{"status": "ok"})
	})

	r.Run(":8089")
}
