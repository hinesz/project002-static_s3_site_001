data "aws_route53_zone" "main" {
    name = "numbusunboxed.com"
    private_zone = false
}

resource "aws_route53_record" "root_alias" {
    zone_id = data.aws_route53_zone.main.zone_id
    name = "nimbusunboxed.com"
    type = "A"

    alias {
        name = aws_s3_bucket.site_bucket.website_domain
        zone_id = aws_s3_bucket.site_bucket.hosted_zone_id
        evaluate_target_health = false
    }
}