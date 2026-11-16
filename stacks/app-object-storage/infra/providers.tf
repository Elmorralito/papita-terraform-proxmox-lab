provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      "papita:stack"   = "app-object-storage"
      "papita:managed" = "terraform"
      "papita:purpose" = "piggies-document-store"
    }
  }
}
