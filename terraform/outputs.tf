output "fw_ilb_ip" {
  description = "Internal Passthrough NLB VIP in the trusted hub VPC (next-hop for spoke routes)."
  value       = google_compute_address.fw_ilb.address
}

output "fw_egress_ips" {
  description = "Static external NAT IP addresses for firewall NVA internet egress."
  value       = google_compute_address.fw_nat[*].address
}

output "fw_trusted_ips" {
  description = "Static internal IP addresses of firewall NVA trusted NICs (nic1)."
  value       = { for k, v in google_compute_address.fw_trusted_ip : k => v.address }
}
