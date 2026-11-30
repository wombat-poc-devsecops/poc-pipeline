// Pólizas: descarga de documentos. Código inventado para la PoC del pipeline: no es de Olé.
package main

import (
	"crypto/subtle"
	"log"
	"net/http"
	"os"
	"path/filepath"
	"strings"
)

func autorizado(r *http.Request, token string) bool {
	recibido := strings.TrimPrefix(r.Header.Get("Authorization"), "Bearer ")
	return token != "" && subtle.ConstantTimeCompare([]byte(recibido), []byte(token)) == 1
}

func main() {
	token := os.Getenv("SERVICE_TOKEN")
	mux := http.NewServeMux()
	mux.HandleFunc("GET /salud", func(w http.ResponseWriter, r *http.Request) {
		w.Write([]byte("ok"))
	})
	mux.HandleFunc("GET /documentos/{nombre}", func(w http.ResponseWriter, r *http.Request) {
		if !autorizado(r, token) {
			http.Error(w, "no autorizado", http.StatusUnauthorized)
			return
		}
		http.ServeFile(w, r, filepath.Join("documentos", filepath.Base(r.PathValue("nombre"))))
	})
	log.Fatal(http.ListenAndServe(":8080", mux))
}
