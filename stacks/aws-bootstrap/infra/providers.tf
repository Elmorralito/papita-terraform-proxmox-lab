provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      "papita:stack"   = "aws-bootstrap"
      "papita:managed" = "terraform"
    }
  }
}
