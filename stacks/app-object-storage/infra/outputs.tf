output "document_bucket_name" {
  description = "Private S3 bucket for Piggies DocumentStore payloads."
  value       = aws_s3_bucket.documents.id
}

output "document_access_logs_bucket_name" {
  description = "Sibling access-logs bucket when enable_access_logging is true; empty otherwise."
  value       = var.enable_access_logging ? aws_s3_bucket.documents_logs[0].id : ""
}

output "document_bucket_arn" {
  description = "ARN of the Piggies document bucket."
  value       = aws_s3_bucket.documents.arn
}

output "document_bucket_region" {
  description = "Region of the document bucket (selected Region)."
  value       = var.aws_region
}

output "document_s3_endpoint" {
  description = "Regional HTTPS endpoint for the DocumentStore adapter (no trailing slash)."
  value       = "https://s3.${var.aws_region}.amazonaws.com"
}

output "object_key_prefixes" {
  description = "Allowed object key prefixes (ri/, po/)."
  value       = local.object_prefixes
}

output "app_iam_user_arn" {
  description = "Least-privilege IAM user for the app. Create access keys out-of-band."
  value       = aws_iam_user.app_docs.arn
}

output "app_iam_user_name" {
  description = "IAM user name for create-access-key / rotation."
  value       = aws_iam_user.app_docs.name
}

output "helm_secret_hints" {
  description = "Env keys to inject into piggies-vetpharma-app (never commit values)."
  value = {
    DOCUMENT_STORE_BACKEND        = "s3"
    DOCUMENT_S3_BUCKET            = aws_s3_bucket.documents.id
    DOCUMENT_S3_REGION            = var.aws_region
    DOCUMENT_S3_ENDPOINT_URL      = "" # blank = AWS default; set for S3-compatible LAN later
    DOCUMENT_S3_ACCESS_KEY_ID     = "(from aws iam create-access-key)"
    DOCUMENT_S3_SECRET_ACCESS_KEY = "(from aws iam create-access-key)"
  }
}
