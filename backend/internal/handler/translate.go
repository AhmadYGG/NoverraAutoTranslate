package handler

import (
	"encoding/json"
	"log"
	"net/http"
	"net/url"

	"noverra/translate/internal/service"
)

type TranslateHandler struct {
	service *service.TranslateService
}

func NewTranslateHandler(service *service.TranslateService) *TranslateHandler {
	return &TranslateHandler{
		service: service,
	}
}

// Translate handles translation requests (GET for SAMP compatibility)
func (h *TranslateHandler) Translate(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodGet {
		http.Error(w, "Method not allowed", http.StatusMethodNotAllowed)
		return
	}

	text := r.URL.Query().Get("text")
	if text == "" {
		http.Error(w, "Missing 'text' parameter", http.StatusBadRequest)
		return
	}

	decodedText, err := url.QueryUnescape(text)
	if err != nil {
		decodedText = text
	}

	sourceLang := r.URL.Query().Get("from")
	if sourceLang == "" {
		sourceLang = "id" // Default Indonesian
	}

	targetLang := r.URL.Query().Get("to")
	if targetLang == "" {
		targetLang = "en" // Default English
	}

	log.Printf("📝 Translating: '%s' (%s -> %s)", decodedText, sourceLang, targetLang)

	translated, err := h.service.Translate(decodedText, sourceLang, targetLang)
	if err != nil {
		log.Printf("❌ Translation error: %v", err)
		// Return original text on error
		w.Header().Set("Content-Type", "text/plain; charset=utf-8")
		w.WriteHeader(http.StatusOK)
		w.Write([]byte(decodedText))
		return
	}

	log.Printf("✅ Result: '%s'", translated)

	w.Header().Set("Content-Type", "text/plain; charset=utf-8")
	w.WriteHeader(http.StatusOK)
	w.Write([]byte(translated))
}

// DetectLanguage handles language detection requests
func (h *TranslateHandler) DetectLanguage(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodGet {
		http.Error(w, "Method not allowed", http.StatusMethodNotAllowed)
		return
	}

	text := r.URL.Query().Get("text")
	if text == "" {
		http.Error(w, "Missing 'text' parameter", http.StatusBadRequest)
		return
	}

	decodedText, err := url.QueryUnescape(text)
	if err != nil {
		decodedText = text
	}

	detected, err := h.service.DetectLanguage(decodedText)
	if err != nil {
		log.Printf("❌ Detection error: %v", err)
		http.Error(w, "Detection failed", http.StatusInternalServerError)
		return
	}

	log.Printf("🔍 Detected language: %s for text: '%s'", detected, decodedText)

	w.Header().Set("Content-Type", "text/plain; charset=utf-8")
	w.WriteHeader(http.StatusOK)
	w.Write([]byte(detected))
}

// GetLanguages returns list of supported languages
func (h *TranslateHandler) GetLanguages(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodGet {
		http.Error(w, "Method not allowed", http.StatusMethodNotAllowed)
		return
	}

	languages, err := h.service.GetLanguages()
	if err != nil {
		log.Printf("❌ Get languages error: %v", err)
		http.Error(w, "Failed to get languages", http.StatusInternalServerError)
		return
	}

	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	w.WriteHeader(http.StatusOK)
	json.NewEncoder(w).Encode(languages)
}
