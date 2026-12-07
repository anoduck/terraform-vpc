# write the VPC, one public and one private subnet, an internet gateway, and a public route table in main.tf
# ---------------------------------
data "aws_ami" "debian" {
  most_recent = true
  owners      = ["136693071363"] # Debian's official account
  filter {
    name   = "name"
    values = ["debian-12-amd64-*"]
  }
}

data "aws_caller_identity" "current" {}

resource "aws_vpc" "main" {
  cidr_block           = var.vpc_cidr
  enable_dns_hostnames = true
  tags                 = { Name = "starter-vpc" }
  instance_tenancy     = "default"
}

resource "aws_subnet" "public" {
  vpc_id                  = aws_vpc.main.id
  cidr_block              = var.public_subnet
  availability_zone       = "${var.region}a"
  map_public_ip_on_launch = true
}

resource "aws_subnet" "private" {
  vpc_id            = aws_vpc.main.id
  cidr_block        = var.private_subnet
  availability_zone = "${var.region}a"
}

resource "aws_internet_gateway" "igw" {
  vpc_id = aws_vpc.main.id
}

resource "aws_s3_bucket" "terraform-vpc" {
  bucket           = format("%s-%s-%s-an", var.bucket_name, data.aws_caller_identity.current.account_id, var.region)
  bucket_namespace = "account-regional"
}

resource "aws_s3_bucket_public_access_block" "terraform-vpc" {
  bucket                  = aws_s3_bucket.terraform-vpc.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_vpc_endpoint" "s3" {
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.${var.region}.s3"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = [aws_route_table.public.id]
}

resource "aws_iam_role" "terraform-vpc_instance" {
  name = "terraform-vpc-instance-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy" "terraform-vpc_s3" {
  name = "app-bucket-access"
  role = aws_iam_role.terraform-vpc_instance.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["s3:ListBucket"]
        Resource = aws_s3_bucket.terraform-vpc.arn
      },
      {
        Effect   = "Allow"
        Action   = ["s3:GetObject", "s3:PutObject"]
        Resource = "${aws_s3_bucket.terraform-vpc.arn}/*"
      }
    ]
  })
}

resource "aws_s3_bucket_versioning" "terraform_vpc" {
  bucket = aws_s3_bucket.terraform-vpc.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "terraform_vpc" {
  bucket = aws_s3_bucket.terraform-vpc.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_iam_instance_profile" "terraform-vpc" {
  name = "terraform-vpc-profile"
  role = aws_iam_role.terraform-vpc_instance.name
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id
  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.igw.id
  }
}

resource "aws_route_table_association" "public" {
  subnet_id      = aws_subnet.public.id
  route_table_id = aws_route_table.public.id
}

resource "aws_security_group" "viking" {
  vpc_id      = aws_vpc.main.id
  name        = "ssh-in-web-out"
  description = "SSH in from my IP, HTTP/HTTPS out"

  ingress {
    description = "SSH from my IP"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.my_ip]
  }

  dynamic "egress" {
    for_each = var.egress_ports
    content {
      from_port   = egress.value
      to_port     = egress.value
      protocol    = "tcp"
      cidr_blocks = ["0.0.0.0/0"]
    }
  }

  egress {
    description = "NTP out to Net"
    from_port   = 123
    to_port     = 123
    protocol    = "udp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "SSH in, HTTP Out"
  }
}

resource "aws_key_pair" "me" {
  key_name   = "starter-key"
  public_key = file("~/.ssh/id_ed25519.pub")
}

resource "aws_instance" "main" {
  ami                    = data.aws_ami.debian.id
  instance_type          = var.instance_type
  subnet_id              = aws_subnet.public.id
  vpc_security_group_ids = [aws_security_group.viking.id]
  key_name               = aws_key_pair.me.key_name
  tags                   = { Name = "starter-debian" }
  iam_instance_profile   = aws_iam_instance_profile.terraform-vpc.name
  user_data              = <<-EOF
    #!/bin/sh
    apt-get update
    apt-get install -y python3 chrony
    hostnamectl set-hostname starter-debian
  EOF
}

output "instance_ip" {
  value = aws_instance.main.public_ip
}
