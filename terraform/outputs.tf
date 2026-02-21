output "namespace" {
  description = "Namespace containing the platform"
  value       = kubernetes_namespace.platform.metadata[0].name
}

output "user_service_release" {
  description = "Helm release name for user-service"
  value       = helm_release.user_service.name
}

output "kong_release" {
  description = "Helm release name for kong stack"
  value       = helm_release.kong.name
}

output "waf_nodeport_url_hint" {
  description = "Use this URL format with your kind control-plane node IP"
  value       = "http://<KIND_NODE_IP>:${var.waf_node_port}"
}

output "next_steps" {
  description = "Post-apply command hints"
  value = [
    "kubectl -n ${var.namespace} get pods",
    "kubectl -n ${var.namespace} get svc",
    "docker inspect -f '{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}' kong-assignment4-control-plane"
  ]
}
