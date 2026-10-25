# GitHub → Cognito via custom OIDC shim (GitHub is not a first-party Cognito IdP).
# Only when local.github_federation_enabled (PreSignUp + GitHub secrets + federation flag).

data "archive_file" "cognito_github_oidc" {
  count = local.github_federation_enabled ? 1 : 0

  type        = "zip"
  source_file = "${path.module}/lambda/github_oidc/index.py"
  output_path = "${path.module}/.build/cognito_github_oidc.zip"
}

resource "aws_kms_key" "cognito_github_oidc" {
  count = local.github_federation_enabled ? 1 : 0

  description              = "papita-edge GitHub OIDC shim ID-token signing"
  key_usage                = "SIGN_VERIFY"
  customer_master_key_spec = "RSA_2048"
  deletion_window_in_days  = 7

  tags = {
    "papita:purpose" = "cognito-github-oidc"
  }
}

resource "aws_kms_alias" "cognito_github_oidc" {
  count = local.github_federation_enabled ? 1 : 0

  name          = "alias/papita-edge-cognito-github-oidc"
  target_key_id = aws_kms_key.cognito_github_oidc[0].key_id
}

data "aws_iam_policy_document" "cognito_github_oidc_assume" {
  count = local.github_federation_enabled ? 1 : 0

  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "cognito_github_oidc" {
  count = local.github_federation_enabled ? 1 : 0

  name                 = "papita-cognito-github-oidc"
  assume_role_policy   = data.aws_iam_policy_document.cognito_github_oidc_assume[0].json
  permissions_boundary = data.aws_iam_policy.boundary.arn

  tags = {
    "papita:purpose" = "cognito-github-oidc"
  }
}

resource "aws_iam_role_policy_attachment" "cognito_github_oidc_basic" {
  count = local.github_federation_enabled ? 1 : 0

  role       = aws_iam_role.cognito_github_oidc[0].name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

resource "aws_iam_role_policy" "cognito_github_oidc_kms" {
  count = local.github_federation_enabled ? 1 : 0

  name = "papita-cognito-github-oidc-kms"
  role = aws_iam_role.cognito_github_oidc[0].id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "SignAndGetPublicKey"
        Effect   = "Allow"
        Action   = ["kms:Sign", "kms:GetPublicKey"]
        Resource = [aws_kms_key.cognito_github_oidc[0].arn]
      }
    ]
  })
}

resource "aws_apigatewayv2_api" "cognito_github_oidc" {
  count = local.github_federation_enabled ? 1 : 0

  name          = "papita-edge-cognito-github-oidc"
  protocol_type = "HTTP"

  tags = {
    "papita:purpose" = "cognito-github-oidc"
  }
}

resource "aws_lambda_function" "cognito_github_oidc" {
  count = local.github_federation_enabled ? 1 : 0

  function_name    = "papita-edge-cognito-github-oidc"
  role             = aws_iam_role.cognito_github_oidc[0].arn
  handler          = "index.handler"
  runtime          = "python3.12"
  filename         = data.archive_file.cognito_github_oidc[0].output_path
  source_code_hash = data.archive_file.cognito_github_oidc[0].output_base64sha256
  timeout          = 15
  memory_size      = 256

  environment {
    variables = {
      GITHUB_CLIENT_ID     = var.cognito_github_client_id
      GITHUB_CLIENT_SECRET = var.cognito_github_client_secret
      KMS_KEY_ID           = aws_kms_key.cognito_github_oidc[0].arn
      ISSUER               = aws_apigatewayv2_api.cognito_github_oidc[0].api_endpoint
    }
  }

  tags = {
    "papita:purpose" = "cognito-github-oidc"
  }

  depends_on = [aws_iam_role_policy.cognito_github_oidc_kms]
}

resource "aws_apigatewayv2_integration" "cognito_github_oidc" {
  count = local.github_federation_enabled ? 1 : 0

  api_id                 = aws_apigatewayv2_api.cognito_github_oidc[0].id
  integration_type       = "AWS_PROXY"
  integration_uri        = aws_lambda_function.cognito_github_oidc[0].invoke_arn
  payload_format_version = "2.0"
}

resource "aws_apigatewayv2_route" "cognito_github_oidc_default" {
  count = local.github_federation_enabled ? 1 : 0

  api_id    = aws_apigatewayv2_api.cognito_github_oidc[0].id
  route_key = "$default"
  target    = "integrations/${aws_apigatewayv2_integration.cognito_github_oidc[0].id}"
}

resource "aws_apigatewayv2_stage" "cognito_github_oidc" {
  count = local.github_federation_enabled ? 1 : 0

  api_id      = aws_apigatewayv2_api.cognito_github_oidc[0].id
  name        = "$default"
  auto_deploy = true
}

resource "aws_lambda_permission" "cognito_github_oidc_apigw" {
  count = local.github_federation_enabled ? 1 : 0

  statement_id  = "AllowAPIGatewayInvoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.cognito_github_oidc[0].function_name
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_apigatewayv2_api.cognito_github_oidc[0].execution_arn}/*/*"
}

resource "aws_cognito_identity_provider" "github" {
  count = local.github_federation_enabled ? 1 : 0

  user_pool_id  = aws_cognito_user_pool.edge[0].id
  provider_name = "GitHub"
  provider_type = "OIDC"

  provider_details = {
    client_id                     = var.cognito_github_client_id
    client_secret                 = var.cognito_github_client_secret
    attributes_request_method     = "GET"
    attributes_url_add_attributes = "false"
    oidc_issuer                   = aws_apigatewayv2_api.cognito_github_oidc[0].api_endpoint
    authorize_scopes              = "openid read:user user:email"
    authorize_url                 = "${aws_apigatewayv2_api.cognito_github_oidc[0].api_endpoint}/authorize"
    token_url                     = "${aws_apigatewayv2_api.cognito_github_oidc[0].api_endpoint}/token"
    attributes_url                = "${aws_apigatewayv2_api.cognito_github_oidc[0].api_endpoint}/userinfo"
    jwks_uri                      = "${aws_apigatewayv2_api.cognito_github_oidc[0].api_endpoint}/.well-known/jwks.json"
  }

  attribute_mapping = {
    email          = "email"
    email_verified = "email_verified"
    username       = "sub"
    name           = "name"
    picture        = "picture"
  }

  depends_on = [
    aws_lambda_permission.cognito_presignup,
    aws_apigatewayv2_stage.cognito_github_oidc,
    aws_lambda_permission.cognito_github_oidc_apigw,
  ]
}
