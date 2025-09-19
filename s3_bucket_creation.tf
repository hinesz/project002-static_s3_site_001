locals {
    common_tags = {
        name = "byekevn-project002-bucket"
        environment = "dev"
        project = "project-002"
    }
    

}

variable "bucket_name" {
    type = string
    default = "www.nimbusunboxed.com"
}

resource "aws_s3_bucket" "site_bucket" {
    bucket = var.bucket_name
    force_destroy = true

    tags = local.common_tags
}

resource "aws_s3_bucket_public_access_block" "allow_s3_public" {
    bucket = aws_s3_bucket.site_bucket.id

      block_public_acls       = false
      block_public_policy     = false
      ignore_public_acls      = false
      restrict_public_buckets = false
}

resource "aws_s3_bucket_versioning" "versioning_enabled" {
    bucket = aws_s3_bucket.site_bucket.id
    versioning_configuration {
      status = "Enabled"
    }
}

resource "aws_s3_object" "object" {
  bucket = aws_s3_bucket.site_bucket.id
  key    = "index.html"
  source = "index.html"
  content_type = "text/html"

}

resource "aws_s3_bucket_website_configuration" "example" {
  bucket = aws_s3_bucket.site_bucket.id

  index_document {
    suffix = "index.html"
  }

}

resource "aws_s3_bucket_policy" "public_access" {
        bucket = aws_s3_bucket.site_bucket.id
        policy = templatefile(("s3_policy.json"), {bucket = var.bucket_name}) 
 
  

}