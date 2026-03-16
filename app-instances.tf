/* Setup our aws provider */
provider "aws" {
  access_key  = "${var.access_key}"
  secret_key  = "${var.secret_key}"
  region      = "${var.region}"
}
resource "aws_instance" "master" {
  ami           = data.aws_ami.amazon_linux.id
  instance_type = "t2.micro"
  subnet_id = aws_subnet.default.id
  vpc_security_group_ids = [aws_security_group.swarm.id]
  key_name = "${aws_key_pair.deployer.key_name}"
  associate_public_ip_address = true
  connection {
    host        = self.public_ip
    type        = "ssh"
    user        = "ec2-user"
    private_key = file("Path-to-ssh-private-key") # Update with the path to your private key
  }
  provisioner "remote-exec" {
   inline = [
      # Install Docker on Amazon Linux 2
      "sudo amazon-linux-extras install docker -y",
      "sudo service docker start",
      "sudo systemctl enable docker",
      "sudo usermod -a -G docker ec2-user",
      # Initialize Swarm and save join token
      "sudo docker swarm init",
      "sudo docker swarm join-token --quiet worker > /home/ec2-user/token"
    ]
  }
  provisioner "file" {
    source = "proj"
    destination = "/home/ec2-user/"
  }
  tags = { 
    Name = "swarm-master"
  }
}

resource "aws_instance" "slave" {
  count         = 2
  ami           = data.aws_ami.amazon_linux.id
  instance_type = "t2.micro"
  subnet_id = aws_subnet.default.id
  vpc_security_group_ids = [aws_security_group.swarm.id]
  key_name = "${aws_key_pair.deployer.key_name}"
  associate_public_ip_address = true
  connection {
    host        = self.public_ip
    type        = "ssh"
    user        = "ec2-user"
    private_key = file("Path-to-ssh-private-key") # Update with the path to your private key
  }
  provisioner "file" {
    source = "key.pem"
    destination = "/home/ec2-user/key.pem"
  }
  provisioner "remote-exec" {
     inline = [
      # Install Docker
      "sudo amazon-linux-extras install docker -y",
      "sudo service docker start",
      "sudo systemctl enable docker",
      "sudo usermod -a -G docker ec2-user",

      # Wait for master token (retry until successful)
      "echo 'Waiting for master token...'",
      "until scp -o StrictHostKeyChecking=no -i /home/ec2-user/key.pem ec2-user@${aws_instance.master.private_ip}:/home/ec2-user/token /home/ec2-user/token 2>/dev/null; do sleep 5; done",

      # Join Swarm
      "sudo docker swarm join --token $(cat /home/ec2-user/token) ${aws_instance.master.private_ip}:2377"
    ]
  }
  tags = { 
    Name = "swarm-${count.index}"
  }
  depends_on = [aws_instance.master]
}