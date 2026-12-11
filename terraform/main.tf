# --------------------------------------------------------------------------
# Data resource blocks
# --------------------------------------------------------------------------
data "google_project" "project" {
  project_id = var.project_id
}

data "google_compute_image" "ubuntu_2404" {
  family  = var.image_family
  project = var.image_project
}

# --------------------------------------------------------------------------
# Workload Configuration
# --------------------------------------------------------------------------
module "workload_vpc" {
  source                          = "./modules/vpc"
  vpc_name                        = var.workload_vpc_name
  delete_default_routes_on_create = false
  auto_create_subnetworks         = false
  routing_mode                    = "REGIONAL"
  subnets = [
    {
      name                     = var.workload_subnet_name
      region                   = var.region
      purpose                  = "PRIVATE"
      private_ip_google_access = true
      ip_cidr_range            = var.workload_subnet_cidr
    },
    {
      name                     = var.workload_lb_subnet_name
      region                   = var.region
      purpose                  = "PRIVATE"
      private_ip_google_access = true
      ip_cidr_range            = var.workload_lb_subnet_cidr
    }
  ]
  firewall_data = [
    {
      name        = "workload-vpc-firewall-http"
      target_tags = [var.producer_instance_tag]
      source_ranges = concat(
        var.workload_proxy_only_subnet_cidr != null ? [var.workload_proxy_only_subnet_cidr] : [], # proxy-only subnet (Envoy -> backend)
        var.health_check_source_ranges                                                            # GCP health check probe ranges
      )
      allow_list = [
        {
          protocol = "tcp"
          ports    = [tostring(var.http_port)]
        }
      ]
    },
    {
      name          = "workload-vpc-firewall-ssh"
      target_tags   = [var.producer_instance_tag]
      source_ranges = var.iap_ssh_source_ranges
      allow_list = [
        {
          protocol = "tcp"
          ports    = [tostring(var.ssh_port)]
        }
      ]
    }
  ]
}

module "workload_cloud_nat" {
  source = "./modules/cloud-nat"

  project_id = var.project_id
  region     = var.region

  create_router = true
  router        = var.workload_router_name
  network       = module.workload_vpc.self_link
  type          = "PUBLIC"
  name          = var.workload_router_nat_name

  source_subnetwork_ip_ranges_to_nat = "LIST_OF_SUBNETWORKS"

  subnetworks = [
    {
      name                     = module.workload_vpc.subnets_by_name[var.workload_subnet_name].self_link
      source_ip_ranges_to_nat  = ["ALL_IP_RANGES"]
      secondary_ip_range_names = []
    }
  ]

  log_config_enable = true
  log_config_filter = "ALL"
}

module "workload_instance_template" {
  source = "./modules/instance-template"

  region     = var.region
  project_id = data.google_project.project.project_id

  name_prefix       = var.workload_instance_template_name_prefix
  machine_type      = var.workload_instance_template_machine_type
  source_image      = data.google_compute_image.ubuntu_2404.self_link
  boot_disk_size_gb = var.workload_boot_disk_size_gb
  boot_disk_type    = var.workload_boot_disk_type

  network          = module.workload_vpc.self_link
  subnetwork       = module.workload_vpc.subnets_by_name[var.workload_subnet_name].self_link
  assign_public_ip = false
  network_tags     = [var.producer_instance_tag]

  create_service_account = true
  service_account_roles  = var.service_account_roles

  startup_script             = var.startup_script
  key_revocation_action_type = "NONE"

  labels = var.common_labels
}

module "workload_mig" {
  source = "./modules/mig"

  project_id = var.project_id
  name       = var.workload_mig_name
  region     = var.region

  instance_template = module.workload_instance_template.self_link_unique

  named_ports = [
    { name = var.workload_mig_named_port_name, port = var.workload_mig_named_port_number }
  ]

  health_check = {
    type         = var.workload_mig_health_check_type
    port         = var.workload_mig_health_check_port
    request_path = var.workload_mig_health_check_request_path
  }

  autoscaling_enabled = true
  autoscaler_name     = "${var.workload_mig_name}-autoscaler"
  min_replicas        = var.workload_mig_autoscaling_min_replicas
  max_replicas        = var.workload_mig_autoscaling_max_replicas
  autoscaling_cpu = [
    {
      target            = 0.6
      predictive_method = "NONE"
    }
  ]

  labels = var.common_labels
}

module "workload_lb" {
  source             = "./modules/load-balancer"
  project_id         = var.project_id
  name               = var.workload_lb_name
  load_balancer_type = var.workload_lb_type
  region             = var.region
  network            = module.workload_vpc.self_link
  subnetwork         = module.workload_vpc.subnets_by_name[var.workload_lb_subnet_name].self_link

  create_proxy_only_subnet = var.workload_lb_type == "INTERNAL"
  proxy_only_subnet_cidr   = var.workload_proxy_only_subnet_cidr

  backends = {
    lb = {
      is_default          = true
      protocol            = var.workload_lb_backend_protocol
      port_name           = var.workload_lb_backend_port_name
      health_check_id     = module.workload_mig.health_check_id
      manage_health_check = false
      groups = [
        {
          group           = module.workload_mig.instance_group_self_link
          balancing_mode  = var.workload_lb_balancing_mode
          capacity_scaler = var.workload_lb_capacity_scaler
          max_utilization = var.workload_lb_max_utilization
        }
      ]
    }
  }

  allow_global_access     = var.workload_lb_allow_global_access
  enable_ssl              = var.workload_lb_enable_ssl
  enable_http             = var.workload_lb_enable_http
  managed_ssl_certificate = var.workload_lb_managed_ssl_certificate
  enable_cloud_armor      = var.workload_lb_enable_cloud_armor
  depends_on              = [module.workload_mig]
}


# --------------------------------------------------------------------------
# Hub VPC (Trusted NVA Network)
# --------------------------------------------------------------------------
module "hub_vpc" {
  source                          = "./modules/vpc"
  vpc_name                        = var.producer_vpc_name
  delete_default_routes_on_create = false
  auto_create_subnetworks         = false
  routing_mode                    = "REGIONAL"
  subnets = [
    {
      name                     = var.mig_subnet_name
      region                   = var.region
      purpose                  = "PRIVATE"
      private_ip_google_access = true
      ip_cidr_range            = var.mig_subnet_cidr
    }
  ]
  firewall_data = []
}

###############################################################################
# Firewall NVA Configuration
#
# Pattern: 2-NIC firewall NVA (pfSense / OPNsense / Linux) in 2 zones
#   nic0 = untrusted (egress via Cloud NAT, mgmt via IAP)
#   nic1 = trusted   (module.hub_vpc; spokes peer to it)
# Internal PASSTHROUGH NLB (L4) in trusted VPC = next hop for 0.0.0.0/0 and
# the internal supernet. Routes are exported to spokes over VPC peering.
###############################################################################

# -------------------------------- locals ------------------------------------
locals {
  fw_tag          = "fw-nva"
  trusted_network = module.hub_vpc.self_link
  trusted_subnet  = module.hub_vpc.subnets_by_name[var.mig_subnet_name].self_link
  trusted_gw      = cidrhost(var.mig_subnet_cidr, 1) # GCP subnet gateway = .1

  hc_ranges = ["35.191.0.0/16", "130.211.0.0/22"]
  iap_range = ["35.235.240.0/20"]
  fw_nodes  = { for i, z in var.fw_zones : "fw-nva-${i + 1}" => z }

  # spokes that get NVA routes. Add every VPC that should be inspected.
  fw_spokes = {
    workload = module.workload_vpc.self_link
  }

  fw_steer_cidrs = concat(local.hc_ranges, var.fw_internal_supernets)

  fw_linux_startup = <<-EOT
    #!/bin/bash
    set -eu
    export DEBIAN_FRONTEND=noninteractive
    apt-get update -y
    apt-get install -y nftables nginx

    printf '%s\n' 'net.ipv4.ip_forward=1' 'net.ipv4.conf.all.rp_filter=2' 'net.ipv4.conf.default.rp_filter=2' > /etc/sysctl.d/90-fw.conf
    sysctl --system

    # Resolve nic0 (untrusted) and nic1 (trusted) dynamically from GCE metadata MACs
    find_iface_by_idx() {
      local mac
      mac=$(curl -fsS -H "Metadata-Flavor: Google" "http://metadata.google.internal/computeMetadata/v1/instance/network-interfaces/$1/mac")
      for dev in /sys/class/net/*; do
        if [ "$(cat "$dev/address")" = "$mac" ]; then
          basename "$dev"
          return 0
        fi
      done
      return 1
    }
    NIC0=$(find_iface_by_idx 0 || echo ens4)
    NIC1=$(find_iface_by_idx 1 || echo ens5)
    ip link set dev "$NIC1" up || true

    # ILB VIP must be local, otherwise health-check packets get forwarded not answered
    ip addr replace ${google_compute_address.fw_ilb.address}/32 dev lo

    # replies to health checks + spoke traffic leave via nic1
    ${join("\n", [for c in local.fw_steer_cidrs : "ip route replace ${c} via ${local.trusted_gw} dev \"$NIC1\" onlink"])}

    # health check listener
    sed -i 's/80 default_server/${var.fw_health_check_port} default_server/' /etc/nginx/sites-enabled/default
    systemctl enable nginx && systemctl restart nginx

    cat > /etc/nftables.conf <<NFT
    flush ruleset
    table inet fw {
      chain input {
        type filter hook input priority 0; policy drop;
        ct state established,related accept
        iifname "lo" accept
        ip saddr { ${join(", ", local.hc_ranges)} } tcp dport ${var.fw_health_check_port} accept
        ip saddr { ${join(", ", local.iap_range)} } tcp dport 22 accept
        icmp type echo-request accept
      }
      chain forward {
        type filter hook forward priority 0; policy drop;
        ct state established,related accept
        # spokes -> internet
        iifname "$NIC1" oifname "$NIC0" ip saddr { ${join(", ", var.fw_internal_supernets)} } accept
        # spoke <-> spoke (hairpin on nic1). Add real policy here.
        iifname "$NIC1" oifname "$NIC1" ip saddr { ${join(", ", var.fw_internal_supernets)} } ip daddr { ${join(", ", var.fw_internal_supernets)} } accept
      }
      chain postrouting {
        type nat hook postrouting priority 100; policy accept;
        oifname "$NIC0" masquerade
      }
    }
    NFT
    systemctl enable nftables && systemctl restart nftables
  EOT
}

# ---------------------------- untrusted VPC + NAT ---------------------------
resource "google_compute_network" "fw_untrusted" {
  project                 = var.project_id
  name                    = "fw-untrusted-vpc"
  auto_create_subnetworks = false
  routing_mode            = "REGIONAL"
  mtu                     = 1460
}

resource "google_compute_subnetwork" "fw_untrusted" {
  project                  = var.project_id
  name                     = "fw-untrusted-subnet"
  region                   = var.region
  network                  = google_compute_network.fw_untrusted.id
  ip_cidr_range            = var.fw_untrusted_cidr
  private_ip_google_access = true

  log_config {
    aggregation_interval = "INTERVAL_5_SEC"
    flow_sampling        = 0.5
    metadata             = "INCLUDE_ALL_METADATA"
  }
}

resource "google_compute_router" "fw" {
  project = var.project_id
  name    = "fw-untrusted-router"
  region  = var.region
  network = google_compute_network.fw_untrusted.id
}

# static egress IPs = allow-listable by partners
resource "google_compute_address" "fw_nat" {
  count        = var.fw_nat_ip_count
  project      = var.project_id
  name         = "fw-nat-ip-${count.index + 1}"
  region       = var.region
  address_type = "EXTERNAL"
}

resource "google_compute_router_nat" "fw" {
  project                            = var.project_id
  name                               = "fw-untrusted-nat"
  router                             = google_compute_router.fw.name
  region                             = var.region
  nat_ip_allocate_option             = "MANUAL_ONLY"
  nat_ips                            = google_compute_address.fw_nat[*].self_link
  source_subnetwork_ip_ranges_to_nat = "ALL_SUBNETWORKS_ALL_IP_RANGES"

  # every spoke flow is SNAT'd to just 2 NVA IPs -> needs a lot of ports each
  enable_dynamic_port_allocation      = true
  enable_endpoint_independent_mapping = false
  min_ports_per_vm                    = 8192
  max_ports_per_vm                    = 65536

  log_config {
    enable = true
    filter = "ERRORS_ONLY"
  }
}

# --------------------------------- instances --------------------------------
resource "google_service_account" "fw" {
  project      = var.project_id
  account_id   = "fw-nva"
  display_name = "Firewall NVA"
}

resource "google_project_iam_member" "fw" {
  for_each = toset(["roles/logging.logWriter", "roles/monitoring.metricWriter"])
  project  = var.project_id
  role     = each.value
  member   = "serviceAccount:${google_service_account.fw.email}"
}

# fixed IPs: firewall config (gateways, VIPs) references them
resource "google_compute_address" "fw_untrusted_ip" {
  for_each     = local.fw_nodes
  project      = var.project_id
  name         = "${each.key}-untrusted-ip"
  region       = var.region
  address_type = "INTERNAL"
  subnetwork   = google_compute_subnetwork.fw_untrusted.id
}

resource "google_compute_address" "fw_trusted_ip" {
  for_each     = local.fw_nodes
  project      = var.project_id
  name         = "${each.key}-trusted-ip"
  region       = var.region
  address_type = "INTERNAL"
  subnetwork   = local.trusted_subnet
}

resource "google_compute_instance" "fw" {
  for_each = local.fw_nodes

  project        = var.project_id
  name           = each.key
  zone           = each.value
  machine_type   = var.fw_machine_type
  can_ip_forward = true # mandatory for any NVA
  tags           = [local.fw_tag]
  labels         = var.common_labels

  deletion_protection       = true
  allow_stopping_for_update = true

  boot_disk {
    initialize_params {
      image = var.fw_flavor == "linux" ? data.google_compute_image.ubuntu_2404.self_link : var.fw_image
      size  = 40
      type  = "pd-ssd"
    }
  }

  # nic0 = untrusted (IAP + default route live here)
  network_interface {
    subnetwork = google_compute_subnetwork.fw_untrusted.id
    network_ip = google_compute_address.fw_untrusted_ip[each.key].address
    nic_type   = "VIRTIO_NET" # FreeBSD-based images: stay off gVNIC
  }

  # nic1 = trusted (ILB backend NIC)
  network_interface {
    subnetwork = local.trusted_subnet
    network_ip = google_compute_address.fw_trusted_ip[each.key].address
    nic_type   = "VIRTIO_NET"
  }

  metadata = {
    serial-port-enable = "TRUE" # only console you have on FreeBSD images
  }
  metadata_startup_script = var.fw_flavor == "linux" ? local.fw_linux_startup : null

  service_account {
    email  = google_service_account.fw.email
    scopes = ["cloud-platform"]
  }

  shielded_instance_config {
    enable_secure_boot          = var.fw_flavor == "linux" # FreeBSD: no secure boot
    enable_vtpm                 = true
    enable_integrity_monitoring = true
  }

  scheduling {
    automatic_restart   = true
    on_host_maintenance = "MIGRATE"
  }

  lifecycle {
    precondition {
      condition     = var.fw_flavor == "linux" || var.fw_image != null
      error_message = "var.fw_image must be set when var.fw_flavor is pfsense or opnsense."
    }
  }

  depends_on = [
    google_project_iam_member.fw,
    google_compute_router_nat.fw,
  ]
}

# stateful firewall => unmanaged groups, no autoscaler
# network must explicitly match nic1 (trusted_network), otherwise GCP defaults to nic0
resource "google_compute_instance_group" "fw" {
  for_each  = local.fw_nodes
  project   = var.project_id
  name      = "${each.key}-ig"
  zone      = each.value
  network   = local.trusted_network
  instances = [google_compute_instance.fw[each.key].self_link]
}

# ---------------------- internal passthrough NLB (next hop) ------------------
resource "google_compute_region_health_check" "fw" {
  project             = var.project_id
  name                = "fw-nva-hc"
  region              = var.region
  check_interval_sec  = 5
  timeout_sec         = 3
  healthy_threshold   = 2
  unhealthy_threshold = 2

  tcp_health_check {
    port = var.fw_health_check_port
  }
}

resource "google_compute_region_backend_service" "fw" {
  project               = var.project_id
  name                  = "fw-nva-backend"
  region                = var.region
  load_balancing_scheme = "INTERNAL"
  protocol              = "UNSPECIFIED"         # all protocols
  network               = local.trusted_network # selects nic1 on the backends
  health_checks         = [google_compute_region_health_check.fw.id]

  # symmetric hashing on src/dst IP: both directions of a flow hit the same NVA
  session_affinity                = "CLIENT_IP"
  connection_draining_timeout_sec = 30

  dynamic "backend" {
    for_each = google_compute_instance_group.fw
    content {
      group          = backend.value.self_link
      balancing_mode = "CONNECTION"
    }
  }
}

resource "google_compute_address" "fw_ilb" {
  project      = var.project_id
  name         = "fw-nva-ilb-ip"
  region       = var.region
  address_type = "INTERNAL"
  subnetwork   = local.trusted_subnet
}

resource "google_compute_forwarding_rule" "fw" {
  project               = var.project_id
  name                  = "fw-nva-ilb"
  region                = var.region
  load_balancing_scheme = "INTERNAL"
  backend_service       = google_compute_region_backend_service.fw.id
  ip_address            = google_compute_address.fw_ilb.address
  ip_protocol           = "L3_DEFAULT"
  all_ports             = true
  network               = local.trusted_network
  subnetwork            = local.trusted_subnet
  allow_global_access   = true
}

# ---------------------------------- routes ----------------------------------
# priority 800 beats the default internet gateway route (1000) in every spoke.
# NO network tags: tagged routes are not exported over peering.
resource "google_compute_route" "fw_default" {
  project      = var.project_id
  name         = "fw-default-via-nva"
  network      = local.trusted_network
  dest_range   = "0.0.0.0/0"
  priority     = 800
  next_hop_ilb = google_compute_forwarding_rule.fw.id
}

# spoke<->spoke: peering isn't transitive, so the spoke has no route to other
# spokes; the supernet catches it and sends it to the NVA.
resource "google_compute_route" "fw_east_west" {
  for_each     = toset(var.fw_internal_supernets)
  project      = var.project_id
  name         = "fw-eastwest-${replace(replace(each.value, ".", "-"), "/", "-")}"
  network      = local.trusted_network
  dest_range   = each.value
  priority     = 800
  next_hop_ilb = google_compute_forwarding_rule.fw.id
}

# ------------------------------ peering (spokes) ----------------------------
resource "google_compute_network_peering" "hub_to_spoke" {
  for_each             = local.fw_spokes
  name                 = "hub-to-${each.key}"
  network              = local.trusted_network
  peer_network         = each.value
  export_custom_routes = true
  import_custom_routes = false
}

resource "google_compute_network_peering" "spoke_to_hub" {
  for_each             = local.fw_spokes
  name                 = "${each.key}-to-hub"
  network              = each.value
  peer_network         = local.trusted_network
  export_custom_routes = false
  import_custom_routes = true # pulls the ILB next-hop routes into the spoke

  depends_on = [google_compute_network_peering.hub_to_spoke]
}

# -------------------------------- firewall rules ----------------------------
resource "google_compute_firewall" "fw_allow_hc" {
  project       = var.project_id
  name          = "fw-nva-allow-healthcheck"
  network       = local.trusted_network
  direction     = "INGRESS"
  source_ranges = local.hc_ranges
  target_tags   = [local.fw_tag]

  allow {
    protocol = "tcp"
    ports    = [tostring(var.fw_health_check_port)]
  }
}

resource "google_compute_firewall" "fw_allow_transit" {
  project       = var.project_id
  name          = "fw-nva-allow-transit"
  network       = local.trusted_network
  direction     = "INGRESS"
  source_ranges = var.fw_internal_supernets
  target_tags   = [local.fw_tag]

  allow {
    protocol = "all"
  }
}

# IAP TCP forwarding only reaches nic0 -> that's why mgmt lives on untrusted
resource "google_compute_firewall" "fw_allow_iap" {
  project       = var.project_id
  name          = "fw-nva-allow-iap"
  network       = google_compute_network.fw_untrusted.id
  direction     = "INGRESS"
  source_ranges = local.iap_range
  target_tags   = [local.fw_tag]

  allow {
    protocol = "tcp"
    ports    = ["22", "443"]
  }
}