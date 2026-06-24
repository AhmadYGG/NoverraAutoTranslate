package main

import (
	"log"
	"net/http"
	"os"
	"time"

	"noverra/translate/internal/handler"
	"noverra/translate/internal/service"
)

func main() {
	// Endpoint LibreTranslate bisa di-override lewat env LIBRE_URL
	libreURL := os.Getenv("LIBRE_URL")
	if libreURL == "" {
		libreURL = "http://libre:5000"
	}

	translateService := service.NewTranslateService(
		libreURL,
		5*time.Second,
	)

	translateHandler := handler.NewTranslateHandler(translateService)

	// API Endpoints
	http.HandleFunc("/translate", translateHandler.Translate)
	http.HandleFunc("/detect", translateHandler.DetectLanguage)
	http.HandleFunc("/languages", translateHandler.GetLanguages)
	
	// Health check
	http.HandleFunc("/health", func(w http.ResponseWriter, r *http.Request) {
		w.WriteHeader(http.StatusOK)
		w.Write([]byte("OK"))
	})

	log.Println("🚀 Translate API running on :8080")
	log.Printf("📡 LibreTranslate endpoint: %s", libreURL)
	log.Println("📋 Available endpoints:")
	log.Println("   GET /translate?text=...&from=id&to=en")
	log.Println("   GET /detect?text=...")
	log.Println("   GET /languages")
	log.Println("   GET /health")

	if err := http.ListenAndServe(":8080", nil); err != nil {
		log.Fatal(err)
	}
}
