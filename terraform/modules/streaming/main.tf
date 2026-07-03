resource "oci_streaming_stream_pool" "this" {
  compartment_id = var.compartment_id
  name           = "${var.project_name}-stream-pool"

  kafka_settings {
    auto_create_topics_enable = false
    log_retention_hours       = var.stream_retention_hours
    num_partitions            = var.stream_partitions
  }
}

resource "oci_streaming_stream" "server" {
  name               = "${var.project_name}-server"
  partitions         = var.stream_partitions
  retention_in_hours = var.stream_retention_hours
  stream_pool_id     = oci_streaming_stream_pool.this.id
}

resource "oci_streaming_stream" "audit" {
  name               = "${var.project_name}-audit"
  partitions         = var.stream_partitions
  retention_in_hours = var.stream_retention_hours
  stream_pool_id     = oci_streaming_stream_pool.this.id
}

resource "oci_streaming_connect_harness" "this" {
  compartment_id = var.compartment_id
  name           = "${var.project_name}-connect-harness"
}
