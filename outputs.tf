output "instance_id" {
  value = aws_instance.ec2.id
}

output "public_ip" {
  value = aws_instance.ec2.public_ip
}

output "key_pair_used" {
  value = var.existing_key_pair_name != "" ? var.existing_key_pair_name : aws_key_pair.generated[0].key_name
}

output "jenkins_url" {
  value = "http://${aws_instance.ec2.public_ip}:8080"
}
