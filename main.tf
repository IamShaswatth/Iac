terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = var.aws_region
}

data "aws_vpc" "default" {
  default = true
}

data "aws_subnets" "default_in_vpc" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.default.id]
  }
}

# Amazon Linux 2023 AMI (official AWS SSM parameter)
data "aws_ssm_parameter" "al2023_ami" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}

# Create key pair only when you do NOT provide an existing key pair name
resource "aws_key_pair" "generated" {
  count      = var.existing_key_pair_name == "" ? 1 : 0
  key_name   = var.generated_key_pair_name
  public_key = file(pathexpand(var.public_key_path))
}

resource "aws_security_group" "ec2_sg" {
  name_prefix = "terraform-ec2-sg-"
  description = "Allow SSH and HTTP"
  vpc_id      = data.aws_vpc.default.id

  ingress {
    description = "SSH"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.allowed_ssh_cidr]
  }

  ingress {
    description = "HTTP"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "Jenkins"
    from_port   = 8080
    to_port     = 8080
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "terraform-ec2-sg"
  }
}

resource "aws_instance" "ec2" {
  ami                         = data.aws_ssm_parameter.al2023_ami.value
  instance_type               = var.instance_type
  subnet_id                   = data.aws_subnets.default_in_vpc.ids[0]
  vpc_security_group_ids      = [aws_security_group.ec2_sg.id]
  associate_public_ip_address = true
  user_data_replace_on_change = true

  user_data = <<-EOF
    #!/bin/bash
    set -euxo pipefail

    dnf update -y
    dnf install -y java-21-amazon-corretto-headless wget
    alternatives --set java /usr/lib/jvm/java-21-amazon-corretto/bin/java || true

    wget -O /etc/yum.repos.d/jenkins.repo https://pkg.jenkins.io/redhat-stable/jenkins.repo
    rpm --import https://pkg.jenkins.io/redhat-stable/jenkins.io-2023.key

    dnf install -y jenkins

    # Make Jenkins startup stable on smaller instances.
    mkdir -p /etc/systemd/system/jenkins.service.d
    cat >/etc/systemd/system/jenkins.service.d/override.conf <<'EOC'
    [Service]
    Environment="JAVA_HOME=/usr/lib/jvm/java-21-amazon-corretto"
    Environment="JENKINS_JAVA_OPTIONS=-Djava.awt.headless=true -Xms256m -Xmx512m"
    EOC

    systemctl daemon-reload
    systemctl enable jenkins

    # Retry start to handle first-boot race conditions.
    for i in {1..5}; do
      if systemctl start jenkins; then
        break
      fi
      sleep 8
    done

    if ! systemctl is-active --quiet jenkins; then
      systemctl status jenkins --no-pager || true
      journalctl -u jenkins --no-pager -n 200 || true
      [ -f /var/log/jenkins/jenkins.log ] && tail -n 200 /var/log/jenkins/jenkins.log || true
      exit 1
    fi
  EOF

  # IMPORTANT: This must be AWS key pair name, not .pem file name.
  key_name = var.existing_key_pair_name != "" ? var.existing_key_pair_name : aws_key_pair.generated[0].key_name

  tags = {
    Name = "terraform-ec2"
  }
}
