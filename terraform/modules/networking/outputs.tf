output "vcn_id" {
  value = oci_core_vcn.this.id
}

output "control_plane_subnet_id" {
  value = oci_core_subnet.control_plane.id
}

output "worker_subnet_id" {
  value = oci_core_subnet.workers.id
}

output "lb_subnet_id" {
  value = oci_core_subnet.load_balancers.id
}

output "nat_gateway_id" {
  value = oci_core_nat_gateway.this.id
}

output "service_gateway_id" {
  value = oci_core_service_gateway.this.id
}