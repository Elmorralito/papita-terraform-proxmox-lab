# Managed Login branding (teal / ink aligned with Piggies login). Classic Hosted
# UI CSS (cognito_hosted_ui.css) is unused while the domain uses Managed Login.
# Settings are applied live via CLI/API; this resource tracks the style id after
# import so future applies don't recreate defaults.
#
# Import once branding exists:
#   terraform import 'aws_cognito_managed_login_branding.edge[0]' \
#     us-east-2_4Sn5f2nrL,c22a5b48-cc54-4789-8f81-895c74c8dc32
resource "aws_cognito_managed_login_branding" "edge" {
  count = local.enabled ? 1 : 0

  user_pool_id = aws_cognito_user_pool.edge[0].id
  client_id    = aws_cognito_user_pool_client.edge[0].id

  # Keep existing custom settings from API; do not reset to Cognito defaults.
  use_cognito_provided_values = false

  lifecycle {
    ignore_changes = [settings, asset]
  }
}
