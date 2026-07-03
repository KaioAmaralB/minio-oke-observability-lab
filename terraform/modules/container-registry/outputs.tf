output "repository_names" {
  value = [for repository in oci_artifacts_container_repository.this : repository.display_name]
}

output "repository_ids" {
  value = { for name, repository in oci_artifacts_container_repository.this : name => repository.id }
}
