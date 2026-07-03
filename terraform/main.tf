data "oci_identity_availability_domains" "ads" {
  compartment_id = var.tenancy_ocid
}

data "oci_identity_regions" "all" {}

data "oci_objectstorage_namespace" "this" {
  compartment_id = var.compartment_ocid
}

data "oci_identity_tenancy" "current" {
  tenancy_id = var.tenancy_ocid
}

locals {
  matching_region_keys = [
    for region in data.oci_identity_regions.all.regions : lower(region.key)
    if lower(region.name) == lower(var.region)
  ]

  ocir_region_key = length(local.matching_region_keys) > 0 ? local.matching_region_keys[0] : lower(substr(var.region, 0, 3))
  ocir_endpoint   = "${local.ocir_region_key}.ocir.io"
}

module "networking" {
  source = "./modules/networking"

  compartment_id            = var.compartment_ocid
  vcn_cidr                  = var.vcn_cidr
  display_name              = local.safe_project_name
  control_plane_subnet_cidr = var.control_plane_subnet_cidr
  worker_subnet_cidr        = var.worker_subnet_cidr
  lb_subnet_cidr            = var.lb_subnet_cidr
  freeform_tags             = local.common_freeform_tags
}

module "iam" {
  source = "./modules/iam"

  tenancy_id                     = var.tenancy_ocid
  compartment_id                 = var.compartment_ocid
  project_name                   = var.project_name
  service_user_email             = var.service_user_email
  oke_cluster_id                 = module.oke.cluster_id
  k8s_observability_namespace    = var.k8s_observability_namespace
  kafka_connect_service_account  = var.kafka_connect_service_account
  otel_collector_service_account = var.otel_collector_service_account
  mgmt_agent_service_account     = var.mgmt_agent_service_account
  stream_id_server               = module.streaming.stream_id_server
  stream_id_audit                = module.streaming.stream_id_audit
  freeform_tags                  = local.common_freeform_tags
  enabled                        = var.runtime_credentials_enabled
  minio_metrics_namespace        = var.minio_metrics_namespace
}

module "streaming" {
  source = "./modules/streaming"

  compartment_id         = var.compartment_ocid
  project_name           = var.project_name
  stream_partitions      = var.stream_partitions
  stream_retention_hours = var.stream_retention_hours
}

module "oke" {
  source = "./modules/oke"

  project_name               = var.project_name
  compartment_id             = var.compartment_ocid
  vcn_id                     = module.networking.vcn_id
  control_plane_subnet_id    = module.networking.control_plane_subnet_id
  worker_subnet_id           = module.networking.worker_subnet_id
  lb_subnet_id               = module.networking.lb_subnet_id
  availability_domains       = data.oci_identity_availability_domains.ads.availability_domains
  kubernetes_version         = var.kubernetes_version
  node_count                 = var.node_count
  node_shape                 = var.node_shape
  node_ocpus                 = var.node_ocpus
  node_memory_in_gbs         = var.node_memory_in_gbs
  node_image_id              = var.node_image_id
  node_image_name_filter     = var.node_image_name_filter
  node_pool_os_type          = var.node_pool_os_type
  node_pool_os_arch_override = var.node_pool_os_arch_override
  ssh_public_key             = var.ssh_public_key
  pods_cidr                  = var.pods_cidr
  services_cidr              = var.services_cidr
  freeform_tags              = local.common_freeform_tags
}

module "observability" {
  source = "./modules/observability"

  project_name   = var.project_name
  compartment_id = var.compartment_ocid
}

module "container_registry" {
  source = "./modules/container-registry"

  compartment_id   = var.compartment_ocid
  project_name     = local.safe_project_name
  repository_names = ["${local.safe_project_name}/hello-function", "${local.safe_project_name}/connector-task-function", "${local.safe_project_name}/kafka-connect"]
  is_public        = false
  freeform_tags    = local.common_freeform_tags
}
