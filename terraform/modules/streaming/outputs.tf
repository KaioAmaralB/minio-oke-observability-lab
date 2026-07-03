output "stream_pool_id" {
  value = oci_streaming_stream_pool.this.id
}

output "stream_id_server" {
  value = oci_streaming_stream.server.id
}

output "stream_id_audit" {
  value = oci_streaming_stream.audit.id
}

output "stream_name_server" {
  value = oci_streaming_stream.server.name
}

output "stream_name_audit" {
  value = oci_streaming_stream.audit.name
}

output "connect_harness_id" {
  value = oci_streaming_connect_harness.this.id
}

output "kafka_bootstrap_servers" {
  value = "${oci_streaming_stream_pool.this.endpoint_fqdn}:9092"
}

output "connect_config_topic" {
  value = "${oci_streaming_connect_harness.this.id}-config"
}

output "connect_offset_topic" {
  value = "${oci_streaming_connect_harness.this.id}-offset"
}

output "connect_status_topic" {
  value = "${oci_streaming_connect_harness.this.id}-status"
}

output "messages_endpoint_server" {
  value = oci_streaming_stream.server.messages_endpoint
}

output "messages_endpoint_audit" {
  value = oci_streaming_stream.audit.messages_endpoint
}