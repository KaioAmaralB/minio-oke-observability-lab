variable "compartment_id" {
  type = string
}

variable "project_name" {
  type = string
}

variable "repository_names" {
  type = list(string)
}

variable "is_public" {
  type    = bool
  default = false
}

variable "defined_tags" {
  type    = map(string)
  default = {}
}

variable "freeform_tags" {
  type    = map(string)
  default = {}
}
