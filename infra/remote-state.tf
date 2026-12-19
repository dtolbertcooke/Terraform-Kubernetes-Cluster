# remote state is populated by the script in .github/workflows/eks.yml
terraform {
  backend "s3" {
  }
}