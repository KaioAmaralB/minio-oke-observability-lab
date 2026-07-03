resource "oci_management_agent_management_agent_install_key" "mgmt_agent" {
  compartment_id = var.compartment_id
  display_name   = "${var.project_name}-key"

  is_unlimited = true
}