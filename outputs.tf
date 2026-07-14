output "application_url" {
  value       = "http://${module.compute_db.alb_dns_name}"
  description = "Navigate to this URL to reach your application via the load balancer."
}

output "database_endpoint" {
  value = module.compute_db.rds_endpoint
}
