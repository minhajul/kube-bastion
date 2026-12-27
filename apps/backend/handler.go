package main

import (
	"encoding/json"
	"log"
	"net/http"
)

const (
	serviceName = "backend"
	apiVersion  = "v1.0.0"
)

type healthResponse struct {
	Status  string `json:"status"`
	Service string `json:"service"`
}

type infoResponse struct {
	ServiceName string `json:"service_name"`
	Message     string `json:"message"`
	APIVersion  string `json:"api_version"`
}

func newHandler() http.Handler {
	mux := http.NewServeMux()

	mux.HandleFunc("GET /health", func(w http.ResponseWriter, _ *http.Request) {
		writeJSON(w, http.StatusOK, healthResponse{Status: "healthy", Service: serviceName})
	})

	mux.HandleFunc("GET /api/v1/info", func(w http.ResponseWriter, _ *http.Request) {
		writeJSON(w, http.StatusOK, infoResponse{
			ServiceName: serviceName,
			Message:     "Welcome to the " + serviceName + " API",
			APIVersion:  apiVersion,
		})
	})

	return mux
}

func writeJSON(w http.ResponseWriter, status int, v any) {
	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	w.Header().Set("X-Content-Type-Options", "nosniff")
	w.WriteHeader(status)
	if err := json.NewEncoder(w).Encode(v); err != nil {
		log.Printf("Failed to encode response: %v", err)
	}
}
