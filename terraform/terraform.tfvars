#Cross
tenancy_ocid     = "ocid1.tenancy.oc1..aaaaaaaaym76xg74w3gnu5nvagl37kmyi2xu5afpkapqr2xi6qkpefxafe7a"
user_ocid        = "ocid1.user.oc1..aaaaaaaagbc6ccigouy65otzlgvyi7t6hldbyytyftynd5yhkjlmwgyl4uga"
fingerprint      = "36:f4:92:51:fa:48:c7:5b:7a:66:07:17:2d:76:aa:9f"
private_key_path = "C:/Users/kbispo/.oci/oci_api_key.pem"
region           = "sa-saopaulo-1"
compartment_ocid = "ocid1.compartment.oc1..aaaaaaaaix7mdke4sq7vs3dmhanlvsc5wrhdmxbdxqqhx5r3v22noptpcseq"
project_name     = "minio-obs"
freeform_tags = {
  project     = "minio-obs"
  environment = "demo"
}

#Networking
vcn_cidr                  = "10.1.0.0/16"
control_plane_subnet_cidr = "10.1.0.0/24"
worker_subnet_cidr        = "10.1.10.0/24"
lb_subnet_cidr            = "10.1.20.0/24"

#IAM
runtime_credentials_enabled = true
service_user_email          = "kaio411@hotmail.com"
minio_metrics_namespace     = "custom_minio"


#Streaming
stream_partitions      = 3
stream_retention_hours = 24

#Kubernetes
kubernetes_version             = ""
node_count                     = 2
node_shape                     = "VM.Standard.E3.Flex"
node_ocpus                     = 2
node_memory_in_gbs             = 16
node_image_id                  = ""
node_image_name_filter         = ""
ssh_public_key                 = ""
pods_cidr                      = "10.244.0.0/16"
services_cidr                  = "10.96.0.0/16"
node_pool_os_type              = "OL8"
node_pool_os_arch_override     = ""
k8s_observability_namespace    = "observability"
kafka_connect_service_account  = "kafka-connect-minio-logs"
otel_collector_service_account = "otel-collector-minio-logs"
mgmt_agent_service_account     = "oci-onm"
