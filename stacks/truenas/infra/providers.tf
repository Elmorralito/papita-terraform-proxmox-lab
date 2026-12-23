# Placeholder endpoint for offline validate (adopt=false creates no resources).
# Live plan/apply: set TF_VAR_truenas_endpoint and TRUENAS_API_KEY. Never commit the key.

provider "truenas" {
  endpoint = coalesce(var.truenas_endpoint, "wss://192.0.2.10/api/current")
  api_key  = var.truenas_api_key
  insecure = var.truenas_insecure
}
