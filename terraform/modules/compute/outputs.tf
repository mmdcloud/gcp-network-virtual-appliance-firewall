output "id" {
  value = google_compute_instance.instance.id
}

output "self_link" {
  value = google_compute_instance.instance.self_link
}

output "network_ip" {
  value = google_compute_instance.instance.network_interface[0].network_ip
}
