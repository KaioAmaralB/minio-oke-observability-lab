resource "random_id" "suffix" {
  byte_length = 3
}

locals {
  safe_project_name = substr(replace(replace(lower(var.project_name), "_", "-"), " ", "-"), 0, 32)
  common_freeform_tags = merge(var.freeform_tags, {
    project    = local.safe_project_name
    managed_by = "terraform"
  })
}