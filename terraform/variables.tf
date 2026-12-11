variable "project_id" {
  type        = string
  description = "GCP project ID."
}

variable "region" {
  type        = string
  description = "GCP region for all regional resources."
  default     = "us-central1"
}

variable "image_family" {
  type        = string
  description = "GCE image family for Ubuntu Linux workloads and Linux NVA."
  default     = "ubuntu-2404-lts-amd64"
}

variable "image_project" {
  type        = string
  description = "GCP project hosting the base OS image."
  default     = "ubuntu-os-cloud"
}

variable "common_labels" {
  type        = map(string)
  description = "Common labels applied across resources."
  default     = {}
}

# --------------------------------------------------------------------------
# Workload VPC, NAT, MIG, and Load Balancer
# --------------------------------------------------------------------------
variable "workload_vpc_name" {
  type        = string
  description = "Name of the workload spoke VPC."
  default     = "workload-vpc"
}

variable "workload_subnet_name" {
  type        = string
  description = "Name of the workload VM subnet."
  default     = "workload-subnet"
}

variable "workload_subnet_cidr" {
  type        = string
  description = "CIDR range for the workload VM subnet."
}

variable "workload_lb_subnet_name" {
  type        = string
  description = "Name of the workload load balancer subnet."
  default     = "workload-lb-subnet"
}

variable "workload_lb_subnet_cidr" {
  type        = string
  description = "CIDR range for the workload load balancer subnet."
}

variable "workload_router_name" {
  type        = string
  description = "Cloud Router name in the workload VPC."
  default     = "workload-router"
}

variable "workload_router_nat_name" {
  type        = string
  description = "Cloud NAT name in the workload VPC."
  default     = "workload-nat"
}

variable "workload_instance_template_name_prefix" {
  type        = string
  description = "Name prefix for the workload instance template."
  default     = "workload-tmpl"
}

variable "workload_instance_template_machine_type" {
  type        = string
  description = "Machine type for workload instances."
  default     = "e2-medium"
}

variable "workload_boot_disk_size_gb" {
  type        = number
  description = "Boot disk size in GB for workload instances."
  default     = 20
}

variable "workload_boot_disk_type" {
  type        = string
  description = "Boot disk type for workload instances."
  default     = "pd-balanced"
}

variable "producer_instance_tag" {
  type        = string
  description = "Network tag applied to workload instances for firewall targeting."
  default     = "workload-vm"
}

variable "service_account_roles" {
  type        = list(string)
  description = "IAM roles assigned to the workload instance service account."
  default = [
    "roles/logging.logWriter",
    "roles/monitoring.metricWriter",
    "roles/monitoring.viewer",
  ]
}

variable "startup_script" {
  type        = string
  description = "Startup script content for workload instances."
  default     = null
}

variable "workload_mig_name" {
  type        = string
  description = "Base name for the workload MIG."
  default     = "workload"
}

variable "workload_mig_named_port_name" {
  type        = string
  description = "Named port name exposed by the workload MIG."
  default     = "http"
}

variable "workload_mig_named_port_number" {
  type        = number
  description = "Named port number exposed by the workload MIG."
  default     = 80
}

variable "workload_mig_health_check_type" {
  type        = string
  description = "Health check protocol for the workload MIG."
  default     = "HTTP"
}

variable "workload_mig_health_check_port" {
  type        = number
  description = "Health check port for the workload MIG."
  default     = 80
}

variable "workload_mig_health_check_request_path" {
  type        = string
  description = "HTTP request path for the workload MIG health check."
  default     = "/"
}

variable "workload_mig_autoscaling_min_replicas" {
  type        = number
  description = "Minimum replicas for the workload MIG autoscaler."
  default     = 2
}

variable "workload_mig_autoscaling_max_replicas" {
  type        = number
  description = "Maximum replicas for the workload MIG autoscaler."
  default     = 5
}

variable "workload_lb_name" {
  type        = string
  description = "Name prefix for the workload load balancer."
  default     = "workload-lb"
}

variable "workload_lb_type" {
  type        = string
  description = "Load balancer type for workload: EXTERNAL or INTERNAL."
  default     = "INTERNAL"
}

variable "workload_proxy_only_subnet_cidr" {
  type        = string
  description = "CIDR range for the proxy-only subnet when workload_lb_type is INTERNAL."
  default     = null
}

variable "workload_lb_backend_protocol" {
  type        = string
  description = "Backend protocol for the workload load balancer."
  default     = "HTTP"
}

variable "workload_lb_backend_port_name" {
  type        = string
  description = "Backend port name for the workload load balancer."
  default     = "http"
}

variable "workload_lb_balancing_mode" {
  type        = string
  description = "Balancing mode for the workload load balancer backend."
  default     = "UTILIZATION"
}

variable "workload_lb_capacity_scaler" {
  type        = number
  description = "Capacity scaler for the workload load balancer backend."
  default     = 1.0
}

variable "workload_lb_max_utilization" {
  type        = number
  description = "Max utilization for the workload load balancer backend."
  default     = 0.8
}

variable "workload_lb_allow_global_access" {
  type        = bool
  description = "Allow global access for an INTERNAL workload load balancer."
  default     = false
}

variable "workload_lb_enable_ssl" {
  type        = bool
  description = "Enable HTTPS listener on the workload load balancer."
  default     = false
}

variable "workload_lb_enable_http" {
  type        = bool
  description = "Enable HTTP listener on the workload load balancer."
  default     = true
}

variable "workload_lb_managed_ssl_certificate" {
  type        = bool
  description = "Use a Google-managed SSL certificate (EXTERNAL only)."
  default     = false
}

variable "workload_lb_enable_cloud_armor" {
  type        = bool
  description = "Enable Cloud Armor security policy on the workload load balancer (EXTERNAL only)."
  default     = false
}

variable "health_check_source_ranges" {
  type        = list(string)
  description = "GCP health check probe IP ranges."
  default     = ["35.191.0.0/16", "130.211.0.0/22"]
}

variable "iap_ssh_source_ranges" {
  type        = list(string)
  description = "GCP Identity-Aware Proxy (IAP) TCP forwarding source range."
  default     = ["35.235.240.0/20"]
}

variable "http_port" {
  type        = string
  description = "HTTP port allowed to workload instances."
  default     = "80"
}

variable "ssh_port" {
  type        = string
  description = "SSH port allowed to workload instances."
  default     = "22"
}

# --------------------------------------------------------------------------
# Hub VPC (Trusted NVA Network) & Firewall NVA
# --------------------------------------------------------------------------
variable "producer_vpc_name" {
  type        = string
  description = "Name of the trusted hub VPC."
  default     = "hub-trusted-vpc"
}

variable "mig_subnet_name" {
  type        = string
  description = "Name of the trusted NVA / ILB subnet in the hub VPC."
  default     = "hub-trusted-subnet"
}

variable "mig_subnet_cidr" {
  type        = string
  description = "CIDR range for the trusted NVA / ILB subnet in the hub VPC."
}

variable "fw_flavor" {
  type        = string
  default     = "pfsense" # pfsense | opnsense | linux
  description = "linux = Ubuntu + nftables (fully bootstrapped here). pfsense/opnsense = bring your own image, configure via config.xml"
  validation {
    condition     = contains(["pfsense", "opnsense", "linux"], var.fw_flavor)
    error_message = "fw_flavor must be pfsense, opnsense or linux."
  }
}

variable "fw_image" {
  type        = string
  default     = null
  description = "Self-link of the pfSense (Marketplace) or OPNsense (imported custom) image. Ignored for linux."
  validation {
    condition     = var.fw_flavor == "linux" || var.fw_image != null
    error_message = "var.fw_image must be set when var.fw_flavor is pfsense or opnsense."
  }
}

variable "fw_machine_type" {
  type    = string
  default = "n2-standard-4" # 4 vCPU -> up to 4 NICs, ~10 Gbps egress cap
}

variable "fw_zones" {
  type        = list(string)
  description = "One firewall per zone, e.g. two zones in var.region"
}

variable "fw_untrusted_cidr" {
  type    = string
  default = "10.250.0.0/28"
}

variable "fw_health_check_port" {
  type        = number
  default     = 443 # pfSense/OPNsense GUI on LAN. Use a dedicated listener if you prefer.
  description = "TCP port answering on the trusted NIC"
}

variable "fw_internal_supernets" {
  type        = list(string)
  default     = ["10.0.0.0/8"]
  description = "Summary routes sent to the NVA for east-west. Must cover all spoke CIDRs, narrow it as far as you can."
}

variable "fw_nat_ip_count" {
  type    = number
  default = 2
}