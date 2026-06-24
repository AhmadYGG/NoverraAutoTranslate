package service

import (
	"bytes"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"strings"
	"sync"
	"time"

	"github.com/patrickmn/go-cache"
)

type TranslateService struct {
	libreURL    string
	httpClient  *http.Client
	cache       *cache.Cache
	rateLimiter *RateLimiter
}

type RateLimiter struct {
	mu       sync.Mutex
	requests map[string][]time.Time
	limit    int
	window   time.Duration
}

// LibreTranslate API Request/Response structures
type LibreTranslateRequest struct {
	Q      string `json:"q"`
	Source string `json:"source"`
	Target string `json:"target"`
	Format string `json:"format"`
}

type LibreTranslateResponse struct {
	TranslatedText string `json:"translatedText"`
}

type DetectRequest struct {
	Q string `json:"q"`
}

type DetectResponse struct {
	Confidence float64 `json:"confidence"`
	Language   string  `json:"language"`
}

type Language struct {
	Code    string   `json:"code"`
	Name    string   `json:"name"`
	Targets []string `json:"targets"`
}

func NewTranslateService(libreURL string, timeout time.Duration) *TranslateService {
	return &TranslateService{
		libreURL: libreURL,
		httpClient: &http.Client{
			Timeout: timeout,
		},
		cache: cache.New(5*time.Minute, 10*time.Minute),
		rateLimiter: &RateLimiter{
			requests: make(map[string][]time.Time),
			limit:    30,
			window:   time.Minute,
		},
	}
}

// Translate text from source to target language
func (s *TranslateService) Translate(text, sourceLang, targetLang string) (string, error) {
	// Auto-detect if source is "auto"
	if sourceLang == "auto" {
		detected, err := s.DetectLanguage(text)
		if err == nil && detected != "" {
			sourceLang = detected
		} else {
			sourceLang = "id" // Default to Indonesian
		}
	}

	// Check cache
	cacheKey := fmt.Sprintf("%s:%s:%s", text, sourceLang, targetLang)
	if cached, found := s.cache.Get(cacheKey); found {
		return cached.(string), nil
	}

	// Prepare request
	reqBody := LibreTranslateRequest{
		Q:      text,
		Source: sourceLang,
		Target: targetLang,
		Format: "text",
	}

	jsonData, err := json.Marshal(reqBody)
	if err != nil {
		return "", fmt.Errorf("marshal error: %w", err)
	}

	// Send request to LibreTranslate
	req, err := http.NewRequest("POST", s.libreURL+"/translate", bytes.NewBuffer(jsonData))
	if err != nil {
		return "", fmt.Errorf("request creation error: %w", err)
	}

	req.Header.Set("Content-Type", "application/json")

	resp, err := s.httpClient.Do(req)
	if err != nil {
		return "", fmt.Errorf("request error: %w", err)
	}
	defer resp.Body.Close()

	if resp.StatusCode != http.StatusOK {
		body, _ := io.ReadAll(resp.Body)
		return "", fmt.Errorf("libre error %d: %s", resp.StatusCode, string(body))
	}

	var libreResp LibreTranslateResponse
	if err := json.NewDecoder(resp.Body).Decode(&libreResp); err != nil {
		return "", fmt.Errorf("decode error: %w", err)
	}

	// Clean up response
	result := strings.TrimSpace(libreResp.TranslatedText)

	// Cache result
	s.cache.Set(cacheKey, result, cache.DefaultExpiration)

	return result, nil
}

// DetectLanguage detects the language of the given text
func (s *TranslateService) DetectLanguage(text string) (string, error) {
	reqBody := DetectRequest{
		Q: text,
	}

	jsonData, err := json.Marshal(reqBody)
	if err != nil {
		return "", fmt.Errorf("marshal error: %w", err)
	}

	req, err := http.NewRequest("POST", s.libreURL+"/detect", bytes.NewBuffer(jsonData))
	if err != nil {
		return "", fmt.Errorf("request creation error: %w", err)
	}

	req.Header.Set("Content-Type", "application/json")

	resp, err := s.httpClient.Do(req)
	if err != nil {
		return "", fmt.Errorf("request error: %w", err)
	}
	defer resp.Body.Close()

	if resp.StatusCode != http.StatusOK {
		return "", fmt.Errorf("detect error: status %d", resp.StatusCode)
	}

	var detectResp []DetectResponse
	if err := json.NewDecoder(resp.Body).Decode(&detectResp); err != nil {
		return "", fmt.Errorf("decode error: %w", err)
	}

	if len(detectResp) > 0 {
		return detectResp[0].Language, nil
	}

	return "", fmt.Errorf("no language detected")
}

// GetLanguages returns list of supported languages
func (s *TranslateService) GetLanguages() ([]Language, error) {
	// Check cache
	if cached, found := s.cache.Get("languages"); found {
		return cached.([]Language), nil
	}

	resp, err := s.httpClient.Get(s.libreURL + "/languages")
	if err != nil {
		return nil, fmt.Errorf("request error: %w", err)
	}
	defer resp.Body.Close()

	if resp.StatusCode != http.StatusOK {
		return nil, fmt.Errorf("languages error: status %d", resp.StatusCode)
	}

	var languages []Language
	if err := json.NewDecoder(resp.Body).Decode(&languages); err != nil {
		return nil, fmt.Errorf("decode error: %w", err)
	}

	// Cache for 1 hour
	s.cache.Set("languages", languages, 1*time.Hour)

	return languages, nil
}

func (rl *RateLimiter) Allow(key string) bool {
	rl.mu.Lock()
	defer rl.mu.Unlock()

	now := time.Now()
	cutoff := now.Add(-rl.window)

	requests := rl.requests[key]
	var validRequests []time.Time
	for _, t := range requests {
		if t.After(cutoff) {
			validRequests = append(validRequests, t)
		}
	}

	if len(validRequests) >= rl.limit {
		return false
	}

	validRequests = append(validRequests, now)
	rl.requests[key] = validRequests

	return true
}
