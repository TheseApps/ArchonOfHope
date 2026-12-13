variable "subscription_id" {
  type    = string
  default = "f2245188-8947-4af1-893d-f53a30cca284" # AzSubTheseApps
}

variable "name" {
  type    = string
  default = "archon"
}

variable "env" {
  type    = string
  default = "dev"
}

variable "location" {
  type    = string
  default = "eastus2"
}

variable "admin_login" {
  type    = string
  default = "jeff@theseapps.net"
}

# One free-offer DB each; max 10 per subscription.
variable "databases" {
  type    = list(string)
  default = ["archon"]
}

# Azure restricts new SQL servers in some busy regions (e.g. eastus2).
# eastus2 and westus2 refused (Dec 2026); centralus works for AzSubTheseApps.
# If you get "ProvisioningDisabled", try another: .\up.ps1 -SqlLocation westus3
variable "sql_location" {
  type    = string
  default = "centralus"
}
