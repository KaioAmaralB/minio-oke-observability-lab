resource "oci_artifacts_container_repository" "this" {
  for_each = toset(var.repository_names)

  compartment_id = var.compartment_id
  display_name   = each.value
  is_public      = var.is_public
  freeform_tags  = var.freeform_tags
}
