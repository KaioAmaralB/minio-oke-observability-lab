resource "oci_identity_dynamic_group" "mgmt_agent" {
  compartment_id = var.tenancy_id
  name           = "${var.project_name}-mgmt-agent-dg"
  description    = "DG for Managament Agent of lab ${var.project_name}."
  matching_rule  = "ALL {resource.type = 'managementagent', resource.compartment.id = '${var.compartment_id}'}"
}

resource "oci_identity_policy" "oke" {
  compartment_id = var.tenancy_id
  name           = "${var.project_name}-oke-policy"
  description    = "Least-privilege policies for services."

  statements = [
    "Allow any-user to use stream-pull in compartment id ${var.compartment_id} where all { request.principal.type = 'workload', request.principal.namespace = '${var.k8s_observability_namespace}', request.principal.service_account = '${var.kafka_connect_service_account}', request.principal.cluster_id = '${var.oke_cluster_id}', target.stream.id='${var.stream_id_server}' }",
    "Allow any-user to read streams in compartment id ${var.compartment_id} where all { request.principal.type = 'workload', request.principal.namespace = '${var.k8s_observability_namespace}', request.principal.service_account = '${var.kafka_connect_service_account}', request.principal.cluster_id = '${var.oke_cluster_id}', target.stream.id='${var.stream_id_server}' }",
    "Allow any-user to use stream-push in compartment id ${var.compartment_id} where all { request.principal.type = 'workload', request.principal.namespace = '${var.k8s_observability_namespace}', request.principal.service_account = '${var.otel_collector_service_account}', request.principal.cluster_id = '${var.oke_cluster_id}', target.stream.id='${var.stream_id_server}' }",
    "Allow any-user to read streams in compartment id ${var.compartment_id} where all { request.principal.type = 'workload', request.principal.namespace = '${var.k8s_observability_namespace}', request.principal.service_account = '${var.otel_collector_service_account}', request.principal.cluster_id = '${var.oke_cluster_id}', target.stream.id='${var.stream_id_server}' }",
    "Allow any-user to use stream-pull in compartment id ${var.compartment_id} where all { request.principal.type = 'workload', request.principal.namespace = '${var.k8s_observability_namespace}', request.principal.service_account = '${var.kafka_connect_service_account}', request.principal.cluster_id = '${var.oke_cluster_id}', target.stream.id='${var.stream_id_audit}' }",
    "Allow any-user to read streams in compartment id ${var.compartment_id} where all { request.principal.type = 'workload', request.principal.namespace = '${var.k8s_observability_namespace}', request.principal.service_account = '${var.kafka_connect_service_account}', request.principal.cluster_id = '${var.oke_cluster_id}', target.stream.id='${var.stream_id_audit}' }",
    "Allow any-user to use stream-push in compartment id ${var.compartment_id} where all { request.principal.type = 'workload', request.principal.namespace = '${var.k8s_observability_namespace}', request.principal.service_account = '${var.otel_collector_service_account}', request.principal.cluster_id = '${var.oke_cluster_id}', target.stream.id='${var.stream_id_audit}' }",
    "Allow any-user to read streams in compartment id ${var.compartment_id} where all { request.principal.type = 'workload', request.principal.namespace = '${var.k8s_observability_namespace}', request.principal.service_account = '${var.otel_collector_service_account}', request.principal.cluster_id = '${var.oke_cluster_id}', target.stream.id='${var.stream_id_audit}' }",
    "Allow any-user to use metrics in tenancy where all { request.principal.type = 'workload', request.principal.namespace = '${var.k8s_observability_namespace}', request.principal.service_account = '${var.mgmt_agent_service_account}', request.principal.cluster_id = '${var.oke_cluster_id}', target.compartment.id in ('${var.compartment_id}') }",
    "Allow dynamic-group ${oci_identity_dynamic_group.mgmt_agent.name} to use metrics in compartment id ${var.compartment_id} where target.metrics.namespace = '${var.minio_metrics_namespace}'",
    "Allow dynamic-group ${oci_identity_dynamic_group.mgmt_agent.name} to use metrics in compartment id ${var.compartment_id}"
  ]
}

resource "oci_identity_policy" "group" {
  compartment_id = var.tenancy_id
  name           = "${var.project_name}-group-policy"
  description    = "Least-privilege policies for service user group."

  statements = [
    "Allow group ${oci_identity_group.service_user_group.name} to manage stream-family in compartment id ${var.compartment_id}",
    "Allow group ${oci_identity_group.service_user_group.name} to read streams in compartment id ${var.compartment_id}"
  ]
}

resource "oci_identity_group" "service_user_group" {
  name           = "${var.project_name}-service-user-group"
  description    = "Service user group"
  compartment_id = var.tenancy_id
}

resource "oci_identity_user" "service_user" {
  name           = "${var.project_name}-service-user"
  description    = "Service user"
  email          = var.service_user_email
  compartment_id = var.tenancy_id
}

resource "oci_identity_user_capabilities_management" "kafka_user_capabilities_management" {
  user_id                      = oci_identity_user.service_user.id
  can_use_api_keys             = "false"
  can_use_auth_tokens          = "true"
  can_use_console_password     = "false"
  can_use_customer_secret_keys = "true"
  can_use_smtp_credentials     = "false"
}

resource "oci_identity_user_group_membership" "service_membership" {
  compartment_id = var.tenancy_id
  user_id        = oci_identity_user.service_user.id
  group_id       = oci_identity_group.service_user_group.id
}

resource "oci_identity_auth_token" "service_user" {
  count       = var.enabled ? 1 : 0
  description = "${var.project_name}-service-user"
  user_id     = oci_identity_user.service_user.id
}


