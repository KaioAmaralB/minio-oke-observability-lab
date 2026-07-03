terraform {
  required_providers {
    oci = {
      source  = "oracle/oci"
      version = "~> 8.20"
    }
    random = {
      source  = "hashicorp/random"
      version = ">= 3.6.0"
    }
  }
}
