#Cross
output "oci_region" {
  description = "OCI Region."
  value       = var.region
}

output "project_name" {
  description = "Name of project."
  value       = var.project_name
}

output "tenancy_name" {
  value = data.oci_identity_tenancy.current.name
}

#Streaming
output "stream_id_server" {
  description = "OCI Streaming server OCID."
  value       = module.streaming.stream_id_server
}

output "stream_id_audit" {
  description = "OCI Streaming audit OCID."
  value       = module.streaming.stream_id_server
}

output "stream_name_server" {
  description = "OCI Streaming server name."
  value       = module.streaming.stream_name_server
}

output "stream_name_audit" {
  description = "OCI Streaming audit name."
  value       = module.streaming.stream_name_audit
}

output "stream_messages_endpoint_server" {
  description = "OCI Streaming server messages endpoint used by the ingest API."
  value       = module.streaming.messages_endpoint_server
}

output "stream_messages_endpoint_audit" {
  description = "OCI Streaming audit messages endpoint used by the ingest API."
  value       = module.streaming.messages_endpoint_audit
}

output "kafka_bootstrap_servers" {
  description = "Bootstrap servers Kafka-compatible of OCI Streaming."
  value       = module.streaming.kafka_bootstrap_servers
}

output "connect_harness_id" {
  description = "OCID do Connect Harness do OCI Streaming. Connect Harness OCID of OCI Streaming."
  value       = module.streaming.connect_harness_id
}

output "connect_config_topic" {
  description = "Kafka Connect configuration internal topic of OCI Streaming."
  value       = module.streaming.connect_config_topic
}

output "connect_offset_topic" {
  description = "Kafka Connect offsets internal topic of OCI Streaming"
  value       = module.streaming.connect_offset_topic
}

output "connect_status_topic" {
  description = "Kafka Connect status internal topic of OCI Streaming"
  value       = module.streaming.connect_status_topic
}

output "kafka_sasl_username" {
  description = "Username SASL/PLAIN of OCI Streaming Kafka API."
  value       = "${data.oci_identity_tenancy.current.name}/${module.iam.service_user}/${module.streaming.stream_pool_id}"
}

#OCIR
output "container_repositories" {
  description = "OCIR repository names."
  value       = module.container_registry.repository_names
}

#OKE
output "kubernetes_config_values" {
  description = "Values to copy into k8s/configmap.yaml."
  value = {
    cluster_ocid         = module.oke.cluster_id
    cluster_name         = module.oke.cluster_name
    namespace            = "${var.k8s_observability_namespace}"
    bootstrap_servers    = module.streaming.kafka_bootstrap_servers
    stream_name_server   = module.streaming.stream_name_server
    stream_name_audit    = module.streaming.stream_name_audit
    connect_config_topic = module.streaming.connect_config_topic
    connect_offset_topic = module.streaming.connect_offset_topic
    connect_status_topic = module.streaming.connect_status_topic
    kafka_sasl_username  = "${data.oci_identity_tenancy.current.name}/${module.iam.service_user}/${module.streaming.stream_pool_id}"
  }
}

#IAM
output "runtime_streaming_auth_token" {
  description = "Auth token used by Kafka Connect to access OCI Streaming. This value is available only when enable_runtime_credentials=true."
  value       = module.iam.service_user_auth_token
  sensitive   = true
}

#Observability
output "mgmt_agent_key" {
  description = "Key for Management Agent to sync telemetry."
  value       = module.observability.mgmt_agent_key
  sensitive   = true
}
