output "service_user" {
  value     = try(oci_identity_user.service_user.name)
  sensitive = true
}

output "service_user_auth_token" {
  value     = try(oci_identity_auth_token.service_user[0].token, null)
  sensitive = true
}
