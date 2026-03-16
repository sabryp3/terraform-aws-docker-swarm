resource "aws_key_pair" "deployer" {
  key_name = "deploy"
  # The path to the public key file on your local machine
  public_key = "${file("Path-to-ssh-public-key")}" # Update with the path to your public key
}
