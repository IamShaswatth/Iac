variable "aws_region" {
  type    = string
  default = "us-east-1"
}

variable "instance_type" {
  type    = string
  default = "t2.micro"
}

# If you already created a key pair in AWS, put that name here (example: "devops")
variable "existing_key_pair_name" {
  type    = string
  default = "devops"
}

# Used only when existing_key_pair_name is empty
variable "generated_key_pair_name" {
  type    = string
  default = "terraform-ec2-key"
}

# Used only when existing_key_pair_name is empty
variable "public_key_path" {
  type    = string
  default = "~/.ssh/id_rsa.pub"
}

variable "allowed_ssh_cidr" {
  type    = string
  default = "0.0.0.0/0"
}
