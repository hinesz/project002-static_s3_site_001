//creats local variables
locals {
  s3_origin_id = "myorigin"
  my_domain    = "nimbusunboxed.com"
}

// Provider alias for ACM (must be us-east-1 for CloudFront)
provider "aws" {
  alias  = "us_east_1"
  region = "us-east-1"
}

//create SSL cert for nimbusunboxed.com
resource "aws_acm_certificate" "nim_cert" {
  provider          = aws.us_east_1
  domain_name       = local.my_domain
  validation_method = "DNS"

  subject_alternative_names = [
    "www.${local.my_domain}" //provides altrntive name so both nimbusunboxed.com and www.nimbusunboxed.com are checked
  ]

  tags = {
    Environment = "dev"
  }

  lifecycle {
    create_before_destroy = true //makes sure no new cert is created until any previous ones are destroyed
  }


}

// Route53 hosted zone for nimbusunboxed.com is brought into terraform
data "aws_route53_zone" "my_domain" {
  name = local.my_domain
}

//DNS validation record to verify the cert
resource "aws_route53_record" "cert_validation" {
  for_each = {
    for dvo in aws_acm_certificate.nim_cert.domain_validation_options : dvo.domain_name => dvo
  }

  zone_id = data.aws_route53_zone.my_domain.zone_id
  name    = each.value.resource_record_name
  type    = each.value.resource_record_type
  records = [each.value.resource_record_value]
  ttl     = 60
}

//Wait for validation to complete
resource "aws_acm_certificate_validation" "nim_cert_validation" {
  provider                = aws.us_east_1
  certificate_arn         = aws_acm_certificate.nim_cert.arn
  validation_record_fqdns = [for record in aws_route53_record.cert_validation : record.fqdn]
}
//cloud front ACL creation
resource "aws_cloudfront_origin_access_control" "default" {
  name                              = "default-oac"
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}


// Creation of CloudFront Distribution
resource "aws_cloudfront_distribution" "s3_distribution" {
  depends_on = [aws_acm_certificate_validation.nim_cert_validation] //forces CloudFront to wait until cert validation is complete as it will throw error if not.

  origin {
    domain_name              = aws_s3_bucket.site_bucket.bucket_regional_domain_name
    origin_access_control_id = aws_cloudfront_origin_access_control.default.id
    origin_id                = local.s3_origin_id
  }

  enabled             = true
  is_ipv6_enabled     = true
  comment             = "Static site for ${local.my_domain}"
  default_root_object = "index.html"

  aliases = [local.my_domain, "www.${local.my_domain}"]

  default_cache_behavior {
    allowed_methods  = ["DELETE", "GET", "HEAD", "OPTIONS", "PATCH", "POST", "PUT"]
    cached_methods   = ["GET", "HEAD"]
    target_origin_id = local.s3_origin_id

    viewer_protocol_policy = "redirect-to-https"

    forwarded_values {
      query_string = false

      cookies {
        forward = "none"
      }
    }

    /* viewer_protocol_policy = "allow-all" */
    min_ttl     = 0
    default_ttl = 3600
    max_ttl     = 86400
  }

  //Cache behavior with precedence 0
  ordered_cache_behavior {
    path_pattern     = "/content/immutable/*"
    allowed_methods  = ["GET", "HEAD", "OPTIONS"]
    cached_methods   = ["GET", "HEAD", "OPTIONS"]
    target_origin_id = local.s3_origin_id

    forwarded_values {
      query_string = false
      headers      = ["Origin"]

      cookies {
        forward = "none"
      }
    }

    min_ttl                = 0
    default_ttl            = 86400
    max_ttl                = 31536000
    compress               = true
    viewer_protocol_policy = "redirect-to-https"
  }

  //Cache behavior with precedence 1
  ordered_cache_behavior {
    path_pattern     = "/content/*"
    allowed_methods  = ["GET", "HEAD", "OPTIONS"]
    cached_methods   = ["GET", "HEAD"]
    target_origin_id = local.s3_origin_id

    forwarded_values {
      query_string = false

      cookies {
        forward = "none"
      }
    }

    min_ttl                = 0
    default_ttl            = 3600
    max_ttl                = 86400
    compress               = true
    viewer_protocol_policy = "redirect-to-https"
  }

  price_class = "PriceClass_200"

  restrictions {
    geo_restriction {
      restriction_type = "whitelist"
      locations        = ["US", "CA", "GB", "DE"]
    }
  }

  tags = {
    Environment = "production"
  }

  viewer_certificate {
    acm_certificate_arn = aws_acm_certificate.nim_cert.arn
    ssl_support_method  = "sni-only"
  }

}

//Create Route53 records for the CloudFront distribution aliases
data "aws_route53_zone" "my_domain_alias" {
  name = local.my_domain
}

//Create Route53 alias A record so the nimbus.com maps to CloudFront
resource "aws_route53_record" "site_alias_record" {
  for_each = {
    for alias in aws_cloudfront_distribution.s3_distribution.aliases : alias => alias
  }

  zone_id = data.aws_route53_zone.my_domain.zone_id
  name    = each.value
  type    = "A"

  alias {
    name                   = aws_cloudfront_distribution.s3_distribution.domain_name
    zone_id                = aws_cloudfront_distribution.s3_distribution.hosted_zone_id
    evaluate_target_health = false
  }
}