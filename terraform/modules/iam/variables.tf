variable "tenancy_id" {
  type = string
}

variable "compartment_id" {
  type = string
}

variable "project_name" {
  type = string
}

variable "oke_cluster_id" {
  type = string
}

variable "k8s_observability_namespace" {
  type = string
}

variable "kafka_connect_service_account" {
  type = string
}

variable "otel_collector_service_account" {
  type = string
}

variable "mgmt_agent_service_account" {
  type = string
}

variable "service_user_email" {
  type = string
}

variable "stream_id_server" {
  type = string
}

variable "stream_id_audit" {
  type = string
}

variable "enabled" {
  type = bool
}

variable "minio_metrics_namespace" {
  type = string
}

variable "freeform_tags" {
  type    = map(string)
  default = {}
}

