#Cross
variable "tenancy_ocid" {
  description = "Tenancy OCID."
  type        = string
}

variable "user_ocid" {
  description = "User OCID for local Terraform execution. Leave null when using Resource Manager or instance principal."
  type        = string
  default     = null
}

variable "fingerprint" {
  description = "API key fingerprint for local Terraform execution."
  type        = string
  default     = null
}

variable "private_key_path" {
  description = "Path to the OCI API private key for local Terraform execution."
  type        = string
  default     = null
}

variable "region" {
  description = "OCI region where the data plane resources will be created."
  type        = string
}

variable "compartment_ocid" {
  description = "Compartment OCID for Streaming, Cache, Logging and Object Storage."
  type        = string
}

variable "project_name" {
  description = "Project name used for resource display names."
  type        = string
  default     = "minio-obs"
}

#Networking
variable "vcn_cidr" {
  description = "VCN CIDR."
  type        = string
  default     = "10.1.0.0/16"
}

variable "control_plane_subnet_cidr" {
  description = "Public regional subnet for the OKE Kubernetes API endpoint."
  type        = string
  default     = "10.1.0.0/24"
}

variable "worker_subnet_cidr" {
  description = "Public regional subnet for OKE worker nodes."
  type        = string
  default     = "10.1.10.0/24"
}

variable "lb_subnet_cidr" {
  description = "Public regional subnet for OCI load balancers."
  type        = string
  default     = "10.1.20.0/24"
}

variable "fn_subnet_cidr" {
  description = "Public regional subnet for OCI Functions."
  type        = string
  default     = "10.1.30.0/24"
}

#IAM
variable "runtime_credentials_enabled" {
  description = "Generate Auth Token OCI to lab. Warning: Terraform Secrets stay in Terraform State."
  type        = bool
  default     = false
}

variable "service_user_email" {
  description = "E-mail of Service User."
  type        = string
}

variable "minio_metrics_namespace" {
  description = "Custom namespace metrics of MinIO."
  type        = string
}

#Streaming
variable "stream_partitions" {
  description = "Partition numbers of principal stream and of Kafka pool."
  type        = number
  default     = 3
}

variable "stream_retention_hours" {
  description = "Principal stream retention in hours."
  type        = number
  default     = 24
}

#OKE
variable "kubernetes_version" {
  type    = string
  default = ""
}

variable "node_count" {
  type = number
}

variable "node_shape" {
  type = string
}

variable "node_ocpus" {
  type = number
}

variable "node_memory_in_gbs" {
  type = number
}

variable "node_image_id" {
  type    = string
  default = ""
}

variable "node_image_name_filter" {
  type    = string
  default = ""
}

variable "ssh_public_key" {
  type    = string
  default = ""
}

variable "pods_cidr" {
  type = string
}

variable "services_cidr" {
  type = string
}

variable "freeform_tags" {
  type    = map(string)
  default = {}
}

variable "node_pool_os_type" {
  description = "Operating system family used to query OKE worker node images. OCI accepts OL7, OL8 and UBUNTU."
  type        = string
  default     = "OL8"

  validation {
    condition     = contains(["OL7", "OL8", "UBUNTU"], var.node_pool_os_type)
    error_message = "node_pool_os_type must be one of: OL7, OL8, UBUNTU."
  }
}

variable "node_pool_os_arch_override" {
  description = "Optional override for OKE worker image architecture. Leave empty to detect from node_shape metadata. Valid values: X86_64 or AARCH64."
  type        = string
  default     = ""

  validation {
    condition     = contains(["", "X86_64", "AARCH64"], var.node_pool_os_arch_override)
    error_message = "node_pool_os_arch_override must be empty, X86_64, or AARCH64."
  }
}

variable "k8s_observability_namespace" {
  description = "Kubernetes namespace used by the observability manifests."
  type        = string
  default     = "observability"
}

variable "kafka_connect_service_account" {
  description = "Kubernetes service account used by the Kafka Connect."
  type        = string
  default     = "kafka-connect-minio-logs"
}

variable "otel_collector_service_account" {
  description = "Kubernetes service account used by the Otel Collector."
  type        = string
  default     = "otel-collector-minio-logs"
}

variable "mgmt_agent_service_account" {
  description = "Kubernetes service account used by the Management Agent."
  type        = string
  default     = "oci-onm"
}