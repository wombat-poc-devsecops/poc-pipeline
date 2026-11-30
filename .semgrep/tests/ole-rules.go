// Casos de prueba para .semgrep/ole-rules.yml (no es código de la aplicación).
package tests

import (
	"net/http"

	"github.com/gin-gonic/gin"
)

func perfil(w http.ResponseWriter, r *http.Request) {
	// ruleid: ole-identidad-desde-header-go
	user := r.Header.Get("x-user")
	_ = user
}

func tenant(w http.ResponseWriter, r *http.Request) {
	// ruleid: ole-identidad-desde-header-go
	t := r.Header["X-Tenant-Id"]
	_ = t
}

func perfilGin(c *gin.Context) {
	// ruleid: ole-identidad-desde-header-go
	user := c.GetHeader("X-User")
	_ = user
}

func traza(w http.ResponseWriter, r *http.Request) {
	// ok: ole-identidad-desde-header-go
	id := r.Header.Get("x-request-id")
	_ = id
}
