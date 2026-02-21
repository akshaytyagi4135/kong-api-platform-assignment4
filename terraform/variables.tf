variable "kubeconfig_path" {
  description = "Path to kubeconfig file"
  type        = string
  default     = "~/.kube/config"
}

variable "kubeconfig_context" {
  description = "Kubeconfig context to use"
  type        = string
  default     = "kind-kong-assignment4"
}

variable "namespace" {
  description = "Namespace for deploying the platform"
  type        = string
  default     = "assignment4"
}

variable "user_service_release_name" {
  description = "Helm release name for user-service"
  type        = string
  default     = "user-service"
}

variable "kong_release_name" {
  description = "Helm release name for kong stack"
  type        = string
  default     = "kong"
}

variable "user_service_image_repository" {
  description = "Container image repository for user-service"
  type        = string
  default     = "user-service"
}

variable "user_service_image_tag" {
  description = "Container image tag for user-service"
  type        = string
  default     = "latest"
}

variable "user_service_port" {
  description = "Service port for user-service"
  type        = number
  default     = 8000
}

variable "jwt_secret" {
  description = "Shared JWT secret used by user-service and Kong consumer"
  type        = string
  sensitive   = true
}

variable "jwt_issuer" {
  description = "JWT issuer expected by Kong JWT plugin key"
  type        = string
  default     = "kong-user-service-client"
}

variable "allowed_cidrs" {
  description = "CIDRs allowed through Kong ip-restriction plugin"
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "rate_limit_per_minute" {
  description = "Per-IP requests per minute"
  type        = number
  default     = 10
}

variable "waf_enabled" {
  description = "Enable NGINX ModSecurity front layer"
  type        = bool
  default     = true
}

variable "waf_node_port" {
  description = "NodePort for WAF frontend service"
  type        = number
  default     = 30080
}

variable "waf_ingress_class_name" {
  description = "IngressClass name for ingress-nginx WAF controller"
  type        = string
  default     = "kong-waf"
}
