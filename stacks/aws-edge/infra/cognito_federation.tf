# Google federation + PreSignUp — only when local.federation_enabled (see locals.tf).
# GitHub uses a custom OIDC shim (cognito_github_oidc.tf); same PreSignUp gate.

check "cognito_federation_inputs" {
  assert {
    condition = (
      !var.enable_cognito_federation ||
      !local.enabled ||
      local.federation_enabled
    )
    error_message = "enable_cognito_federation=true requires a non-empty cognito_presignup_allowlist_emails and at least one IdP (Google and/or GitHub client id+secret). PreSignUp must land with the IdPs."
  }
}

data "archive_file" "cognito_presignup" {
  count = local.federation_enabled ? 1 : 0

  type        = "zip"
  source_file = "${path.module}/lambda/presignup/index.py"
  output_path = "${path.module}/.build/cognito_presignup.zip"
}

data "aws_iam_policy_document" "cognito_presignup_assume" {
  count = local.federation_enabled ? 1 : 0

  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "cognito_presignup" {
  count = local.federation_enabled ? 1 : 0

  name                 = "papita-cognito-presignup"
  assume_role_policy   = data.aws_iam_policy_document.cognito_presignup_assume[0].json
  permissions_boundary = data.aws_iam_policy.boundary.arn

  tags = {
    "papita:purpose" = "cognito-presignup"
  }
}

resource "aws_iam_role_policy_attachment" "cognito_presignup_basic" {
  count = local.federation_enabled ? 1 : 0

  role       = aws_iam_role.cognito_presignup[0].name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

resource "aws_lambda_function" "cognito_presignup" {
  count = local.federation_enabled ? 1 : 0

  function_name    = "papita-edge-cognito-presignup"
  role             = aws_iam_role.cognito_presignup[0].arn
  handler          = "index.handler"
  runtime          = "python3.12"
  filename         = data.archive_file.cognito_presignup[0].output_path
  source_code_hash = data.archive_file.cognito_presignup[0].output_base64sha256
  timeout          = 5

  environment {
    variables = {
      ALLOWLIST_EMAILS = join(",", [for e in var.cognito_presignup_allowlist_emails : lower(trimspace(e))])
    }
  }

  tags = {
    "papita:purpose" = "cognito-presignup"
  }
}

resource "aws_lambda_permission" "cognito_presignup" {
  count = local.federation_enabled ? 1 : 0

  statement_id  = "AllowCognitoPreSignUp"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.cognito_presignup[0].function_name
  principal     = "cognito-idp.amazonaws.com"
  source_arn    = aws_cognito_user_pool.edge[0].arn
}

resource "aws_cognito_identity_provider" "google" {
  count = local.google_federation_enabled ? 1 : 0

  user_pool_id  = aws_cognito_user_pool.edge[0].id
  provider_name = "Google"
  provider_type = "Google"

  provider_details = {
    client_id                     = var.cognito_google_client_id
    client_secret                 = var.cognito_google_client_secret
    authorize_scopes              = "openid email profile"
    attributes_url_add_attributes = "true"
    # Cognito persists these after create; keep them set so plans stay quiet.
    attributes_url       = "https://people.googleapis.com/v1/people/me?personFields="
    authorize_url        = "https://accounts.google.com/o/oauth2/v2/auth"
    oidc_issuer          = "https://accounts.google.com"
    token_request_method = "POST"
    token_url            = "https://www.googleapis.com/oauth2/v4/token"
  }

  attribute_mapping = {
    email          = "email"
    email_verified = "email_verified"
    username       = "sub"
  }

  depends_on = [aws_lambda_permission.cognito_presignup]
}
