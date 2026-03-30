package main

import (
	"iclaw-ota/handler"
	"iclaw-ota/service"
	"os"
	"path/filepath"

	"github.com/gin-gonic/gin"
)

func main() {
	execPath, _ := os.Executable()
	otaBase := filepath.Dir(filepath.Dir(execPath))
	staticPath := filepath.Join(otaBase, "bin")
	scriptBase := filepath.Join(otaBase, "script")

	service.SetScriptBase(scriptBase)

	r := gin.Default()

	r.GET("/", func(c *gin.Context) {
		c.Redirect(301, "/ui/ota.html")
	})

	r.Static("/ui", staticPath)

	r.GET("/ota/check", handler.CheckOtaUpdate)
	r.POST("/ota/update", handler.ExecuteUpdate)

	r.GET("/health", func(c *gin.Context) {
		c.JSON(200, gin.H{"status": "ok"})
	})

	r.Run(":8089")
}
