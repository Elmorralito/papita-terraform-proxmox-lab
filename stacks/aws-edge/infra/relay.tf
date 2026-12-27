data "aws_ec2_managed_prefix_list" "cloudfront_origin_v6" {
  count = local.relay_enabled ? 1 : 0
  name  = "com.amazonaws.global.ipv6.cloudfront.origin-facing"
}

data "aws_ec2_managed_prefix_list" "cloudfront_origin_v4" {
  count = local.relay_enabled ? 1 : 0
  name  = "com.amazonaws.global.cloudfront.origin-facing"
}

data "aws_ssm_parameter" "al2023_minimal" {
  count = local.relay_enabled ? 1 : 0
  # x86_64 for Free Tier–eligible t3.micro (t4g.* is denied on this Free plan).
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-minimal-kernel-default-x86_64"
}

resource "aws_vpc" "relay" {
  count = local.relay_enabled ? 1 : 0

  cidr_block                       = "10.64.0.0/28"
  assign_generated_ipv6_cidr_block = true
  enable_dns_support               = true
  enable_dns_hostnames             = true

  tags = {
    Name = "papita-relay"
  }
}

resource "aws_internet_gateway" "relay" {
  count = local.relay_enabled ? 1 : 0

  vpc_id = aws_vpc.relay[0].id

  tags = {
    Name = "papita-relay"
  }
}

resource "aws_subnet" "relay" {
  count = local.relay_enabled ? 1 : 0

  vpc_id                                         = aws_vpc.relay[0].id
  cidr_block                                     = cidrsubnet(aws_vpc.relay[0].cidr_block, 0, 0)
  ipv6_cidr_block                                = cidrsubnet(aws_vpc.relay[0].ipv6_cidr_block, 8, 0)
  assign_ipv6_address_on_creation                = true
  enable_resource_name_dns_aaaa_record_on_launch = true
  map_public_ip_on_launch                        = false
  availability_zone                              = "${var.aws_region}a"

  tags = {
    Name = "papita-relay"
  }
}

resource "aws_route_table" "relay" {
  count = local.relay_enabled ? 1 : 0

  vpc_id = aws_vpc.relay[0].id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.relay[0].id
  }

  route {
    ipv6_cidr_block = "::/0"
    gateway_id      = aws_internet_gateway.relay[0].id
  }

  tags = {
    Name = "papita-relay"
  }
}

resource "aws_route_table_association" "relay" {
  count = local.relay_enabled ? 1 : 0

  subnet_id      = aws_subnet.relay[0].id
  route_table_id = aws_route_table.relay[0].id
}

resource "aws_security_group" "relay" {
  count = local.relay_enabled ? 1 : 0

  name        = "papita-relay"
  description = "CloudFront origin-facing IPv6 + Tailscale egress"
  vpc_id      = aws_vpc.relay[0].id

  ingress {
    description     = "HTTPS from CloudFront origin-facing (IPv6)"
    from_port       = 443
    to_port         = 443
    protocol        = "tcp"
    prefix_list_ids = [data.aws_ec2_managed_prefix_list.cloudfront_origin_v6[0].id]
  }

  dynamic "ingress" {
    for_each = var.allowed_ssh_ipv6_cidrs
    content {
      description      = "SSH (optional break-glass)"
      from_port        = 22
      to_port          = 22
      protocol         = "tcp"
      ipv6_cidr_blocks = [ingress.value]
    }
  }

  egress {
    description      = "HTTPS (SSM, dnf, Tailscale control/DERP)"
    from_port        = 443
    to_port          = 443
    protocol         = "tcp"
    cidr_blocks      = ["0.0.0.0/0"]
    ipv6_cidr_blocks = ["::/0"]
  }

  egress {
    description      = "DNS (VPC resolver + Tailscale MagicDNS)"
    from_port        = 53
    to_port          = 53
    protocol         = "udp"
    cidr_blocks      = ["0.0.0.0/0"]
    ipv6_cidr_blocks = ["::/0"]
  }

  egress {
    description      = "DNS TCP"
    from_port        = 53
    to_port          = 53
    protocol         = "tcp"
    cidr_blocks      = ["0.0.0.0/0"]
    ipv6_cidr_blocks = ["::/0"]
  }

  egress {
    description      = "Tailscale DERP / WireGuard"
    from_port        = 3478
    to_port          = 3478
    protocol         = "udp"
    cidr_blocks      = ["0.0.0.0/0"]
    ipv6_cidr_blocks = ["::/0"]
  }

  egress {
    description      = "Tailscale WireGuard direct"
    from_port        = 41641
    to_port          = 41641
    protocol         = "udp"
    cidr_blocks      = ["0.0.0.0/0"]
    ipv6_cidr_blocks = ["::/0"]
  }

  tags = {
    Name = "papita-relay"
  }

  # Fixed name + replace (e.g. description) deadlocks while the ENI holds the SG.
  # Ignore description drift; change rules in place instead of forcing a replace.
  lifecycle {
    ignore_changes = [description]
  }
}

resource "aws_iam_role" "relay" {
  count = local.relay_enabled ? 1 : 0

  name = "papita-relay"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_iam_role_policy" "relay_ssm" {
  count = local.relay_enabled ? 1 : 0

  name = "papita-relay-ssm-minimum"
  role = aws_iam_role.relay[0].id

  # Kept for a future paid/advanced plan. Free-plan org SCP currently denies SSM/SSMMessages.
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "SSMAgent"
        Effect = "Allow"
        Action = [
          "ssm:UpdateInstanceInformation",
          "ssmmessages:CreateControlChannel",
          "ssmmessages:CreateDataChannel",
          "ssmmessages:OpenControlChannel",
          "ssmmessages:OpenDataChannel",
          "ec2messages:AcknowledgeMessage",
          "ec2messages:DeleteMessage",
          "ec2messages:FailMessage",
          "ec2messages:GetEndpoint",
          "ec2messages:GetMessages",
          "ec2messages:SendReply",
        ]
        Resource = "*"
      },
    ]
  })
}

resource "aws_iam_instance_profile" "relay" {
  count = local.relay_enabled ? 1 : 0

  name = "papita-relay"
  role = aws_iam_role.relay[0].name
}

# Separate SG so the IPv4 CloudFront prefix list does not blow the per-SG rule quota
# on the main relay group (IPv6 prefix list already consumes many slots).
resource "aws_security_group" "relay_cf_v4" {
  count = local.relay_enabled ? 1 : 0

  name        = "papita-relay-cf-v4"
  description = "CloudFront origin-facing IPv4 HTTPS only"
  vpc_id      = aws_vpc.relay[0].id

  ingress {
    description     = "HTTPS from CloudFront origin-facing (IPv4)"
    from_port       = 443
    to_port         = 443
    protocol        = "tcp"
    prefix_list_ids = [data.aws_ec2_managed_prefix_list.cloudfront_origin_v4[0].id]
  }

  egress {
    description = "Allow all egress (instance also has primary SG)"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "papita-relay-cf-v4"
  }
}

resource "aws_instance" "relay" {
  count = local.relay_enabled ? 1 : 0

  ami                    = data.aws_ssm_parameter.al2023_minimal[0].value
  instance_type          = var.relay_instance_type
  subnet_id              = aws_subnet.relay[0].id
  vpc_security_group_ids = [aws_security_group.relay[0].id, aws_security_group.relay_cf_v4[0].id]
  iam_instance_profile   = aws_iam_instance_profile.relay[0].name

  ipv6_address_count = 1

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
    instance_metadata_tags      = "enabled"
  }

  root_block_device {
    volume_type           = "gp3"
    volume_size           = 8
    encrypted             = true
    delete_on_termination = true
  }

  user_data = base64encode(templatefile("${path.module}/templates/relay-userdata.sh.tftpl", {
    domain_name         = var.domain_name
    aws_region          = var.aws_region
    ts_auth_key_b64     = base64encode(var.ts_auth_key)
    ts_advertise_tags   = var.ts_advertise_tags
    relay_backend_hosts = local.relay_backend_hosts
  }))
  # Replace explicitly when rebuilding bootstrap (terraform apply -replace=aws_instance.relay[0]).
  # Ignoring user_data lets you clear ts_auth_key from tfvars after join without destroying the node.
  user_data_replace_on_change = false

  tags = {
    Name           = "papita-relay"
    "papita:stack" = "aws-edge"
  }

  lifecycle {
    ignore_changes = [ami, user_data]
  }
}

# IPv4 Elastic IP so origin.<domain> has an A record. Without it, the wildcard
# *. A alias to CloudFront wins IPv4 lookups and CF tries to use itself as origin
# ("wasn't able to resolve the origin domain name").
resource "aws_eip" "relay" {
  count  = local.relay_enabled ? 1 : 0
  domain = "vpc"

  tags = {
    Name = "papita-relay"
  }
}

resource "aws_eip_association" "relay" {
  count = local.relay_enabled ? 1 : 0

  instance_id   = aws_instance.relay[0].id
  allocation_id = aws_eip.relay[0].id
}
