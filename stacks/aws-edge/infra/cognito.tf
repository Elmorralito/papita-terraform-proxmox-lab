resource "aws_cognito_user_pool" "edge" {
  count = local.enabled ? 1 : 0

  name = "papita-edge"

  mfa_configuration = "ON"

  software_token_mfa_configuration {
    enabled = true
  }

  admin_create_user_config {
    allow_admin_create_user_only = true
  }

  password_policy {
    minimum_length                   = 16
    require_lowercase                = true
    require_numbers                  = true
    require_symbols                  = true
    require_uppercase                = true
    temporary_password_validity_days = 3
  }

  account_recovery_setting {
    recovery_mechanism {
      name     = "admin_only"
      priority = 1
    }
  }

  username_attributes      = ["email"]
  auto_verified_attributes = ["email"]

  dynamic "lambda_config" {
    for_each = local.federation_enabled ? [1] : []
    content {
      pre_sign_up = aws_lambda_function.cognito_presignup[0].arn
    }
  }

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_cognito_user_pool_domain" "edge" {
  count = local.enabled ? 1 : 0

  domain                = local.cognito_pref
  user_pool_id          = aws_cognito_user_pool.edge[0].id
  managed_login_version = 2
}

resource "aws_cognito_user_pool_client" "edge" {
  count = local.enabled ? 1 : 0

  name         = "papita-edge-envoy"
  user_pool_id = aws_cognito_user_pool.edge[0].id

  generate_secret                      = true
  allowed_oauth_flows_user_pool_client = true
  allowed_oauth_flows                  = ["code"]
  allowed_oauth_scopes                 = ["openid", "email", "profile"]
  # COGNITO always; Google/GitHub only when PreSignUp + secrets land together — see ../FEDERATION.md
  supported_identity_providers = concat(["COGNITO"], local.federation_idp_names)

  callback_urls = flatten([
    for fqdn in local.app_fqdns : [
      "https://${fqdn}/oauth2/callback",
      "https://${fqdn}/api/auth/cognito/callback",
    ]
  ])
  # `/` kept for legacy; `/logged-out` is the post-Cognito landing (OIDC-free route).
  logout_urls = flatten([
    for fqdn in local.app_fqdns : [
      "https://${fqdn}/",
      "https://${fqdn}/logged-out",
    ]
  ])

  prevent_user_existence_errors = "ENABLED"
  explicit_auth_flows = [
    "ALLOW_REFRESH_TOKEN_AUTH",
    "ALLOW_USER_PASSWORD_AUTH",
  ]

  access_token_validity  = 1
  id_token_validity      = 1
  refresh_token_validity = 30

  token_validity_units {
    access_token  = "hours"
    id_token      = "hours"
    refresh_token = "days"
  }

  depends_on = [
    aws_cognito_identity_provider.google,
    aws_cognito_identity_provider.github,
    aws_lambda_permission.cognito_presignup,
  ]
}
