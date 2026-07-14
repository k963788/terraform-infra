output "alb_dns_name" {
  value       = aws_lb.external.dns_name
  description = "Public URL to access the application"
}

output "rds_endpoint" {
  value       = aws_db_instance.mysql.endpoint
  description = "The database endpoint connection string"
}
