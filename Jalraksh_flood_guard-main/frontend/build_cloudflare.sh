#!/usr/bin/env bash
set -o errexit

# Usage on Cloudflare Pages or locally:
#   API_BASE_URL="https://jalrakshak-backend.onrender.com/api/v1" bash build_cloudflare.sh
API_URL="${API_BASE_URL:-https://jalrakshak-backend.onrender.com/api/v1}"

flutter config --no-analytics
flutter pub get
flutter build web --release --no-wasm-dry-run \
  --dart-define="API_BASE_URL=${API_URL}"
