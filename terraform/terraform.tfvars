# ==========================================================================
# Production Configuration — GCP Hub-and-Spoke NVA Firewall Architecture
# ==========================================================================
# Before running `terraform plan` / `apply`, update `project_id` below.

# --------------------------------------------------------------------------
# Project, Region & Metadata
# --------------------------------------------------------------------------
project_id    = "REPLACE_WITH_PROD_GCP_PROJECT_ID"
region        = "us-central1"
image_family  = "ubuntu-2404-lts-amd64"
image_project = "ubuntu-os-cloud"

common_labels = {
  env        = "prod"
  managed_by = "terraform"
  workload   = "nva-firewall"
  owner      = "platform-netsec"
}

# --------------------------------------------------------------------------
# Workload Spoke VPC (10.20.0.0/16)
# --------------------------------------------------------------------------
workload_vpc_name       = "prod-workload-vpc"
workload_subnet_name    = "prod-workload-subnet"
workload_subnet_cidr    = "10.20.1.0/24"
workload_lb_subnet_name = "prod-workload-lb-subnet"
workload_lb_subnet_cidr = "10.20.2.0/24"

# GCP recommends /23 for production REGIONAL_MANAGED_PROXY (Envoy) subnets
workload_proxy_only_subnet_cidr = "10.20.240.0/23"

workload_router_name     = "prod-workload-router"
workload_router_nat_name = "prod-workload-nat"

# --------------------------------------------------------------------------
# Workload Compute, MIG & Internal Load Balancer
# --------------------------------------------------------------------------
workload_instance_template_name_prefix  = "prod-workload"
workload_instance_template_machine_type = "n2-standard-2"
workload_boot_disk_size_gb              = 30
workload_boot_disk_type                 = "pd-ssd"
producer_instance_tag                   = "prod-workload-vm"

service_account_roles = [
  "roles/logging.logWriter",
  "roles/monitoring.metricWriter",
  "roles/monitoring.viewer",
]

# In production, prefer baked golden images over runtime apt-get installs
startup_script = null

workload_mig_name                      = "prod-workload"
workload_mig_named_port_name           = "http"
workload_mig_named_port_number         = 80
workload_mig_health_check_type         = "HTTP"
workload_mig_health_check_port         = 80
workload_mig_health_check_request_path = "/"
workload_mig_autoscaling_min_replicas  = 2
workload_mig_autoscaling_max_replicas  = 10

workload_lb_name                    = "prod-workload-ilb"
workload_lb_type                    = "INTERNAL"
workload_lb_backend_protocol        = "HTTP"
workload_lb_backend_port_name       = "http"
workload_lb_balancing_mode          = "UTILIZATION"
workload_lb_capacity_scaler         = 1.0
workload_lb_max_utilization         = 0.8
workload_lb_allow_global_access     = true
workload_lb_enable_http             = true
workload_lb_enable_ssl              = false # Set true with regional ssl_certificate_ids for HTTPS
workload_lb_managed_ssl_certificate = false # Must be false for INTERNAL load balancers
workload_lb_enable_cloud_armor      = false # Must be false for INTERNAL load balancers

# --------------------------------------------------------------------------
# Firewall Ranges & Ports
# --------------------------------------------------------------------------
health_check_source_ranges = ["35.191.0.0/16", "130.211.0.0/22"]
iap_ssh_source_ranges      = ["35.235.240.0/20"]
http_port                  = "80"
ssh_port                   = "22"

# --------------------------------------------------------------------------
# Hub VPC (Trusted NVA Network — 10.10.0.0/24)
# --------------------------------------------------------------------------
producer_vpc_name = "prod-hub-trusted-vpc"
mig_subnet_name   = "prod-hub-trusted-subnet"
mig_subnet_cidr   = "10.10.0.0/24"

# --------------------------------------------------------------------------
# Firewall NVA (HA across 2 zones; untrusted VPC — 10.250.0.0/28)
# --------------------------------------------------------------------------
# Set fw_flavor = "pfsense" or "opnsense" and supply fw_image to use a commercial/BSD appliance.
fw_flavor             = "linux"
fw_image              = null
fw_machine_type       = "n2-standard-4"
fw_zones              = ["us-central1-a", "us-central1-b"]
fw_untrusted_cidr     = "10.250.0.0/28"
fw_health_check_port  = 443
fw_internal_supernets = ["10.20.0.0/16"]
fw_nat_ip_count       = 2
