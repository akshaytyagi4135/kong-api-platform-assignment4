locals {
  user_service_chart_path = "${path.module}/../helm/user-service"
  kong_chart_path         = "${path.module}/../helm/kong"

  user_service_upstream_host = "${var.user_service_release_name}-user-service.${var.namespace}.svc.cluster.local"
}

resource "kubernetes_namespace" "platform" {
  metadata {
    name = var.namespace
  }
}

resource "helm_release" "user_service" {
  name             = var.user_service_release_name
  repository       = ""
  chart            = local.user_service_chart_path
  namespace        = kubernetes_namespace.platform.metadata[0].name
  create_namespace = false

  set {
    name  = "image.repository"
    value = var.user_service_image_repository
  }

  set {
    name  = "image.tag"
    value = var.user_service_image_tag
  }

  set {
    name  = "service.port"
    value = tostring(var.user_service_port)
  }

  set {
    name  = "env.jwtSecret"
    value = var.jwt_secret
  }

  set {
    name  = "env.jwtIssuer"
    value = var.jwt_issuer
  }

  set {
    name  = "env.sqlitePath"
    value = "/data/sqlite.db"
  }

  depends_on = [kubernetes_namespace.platform]
}

resource "helm_release" "kong" {
  name             = var.kong_release_name
  repository       = ""
  chart            = local.kong_chart_path
  namespace        = kubernetes_namespace.platform.metadata[0].name
  create_namespace = false

  set {
    name  = "upstream.host"
    value = local.user_service_upstream_host
  }

  set {
    name  = "upstream.port"
    value = tostring(var.user_service_port)
  }

  set {
    name  = "jwt.consumerUsername"
    value = "user-service-client"
  }

  set {
    name  = "jwt.consumerKey"
    value = var.jwt_issuer
  }

  set {
    name  = "jwt.secret"
    value = var.jwt_secret
  }

  dynamic "set" {
    for_each = var.allowed_cidrs
    content {
      name  = "allowedCIDRs[${set.key}]"
      value = set.value
    }
  }

  set {
    name  = "rateLimit.minute"
    value = tostring(var.rate_limit_per_minute)
  }

  set {
    name  = "waf.enabled"
    value = tostring(var.waf_enabled)
  }

  set {
    name  = "waf.nodePort"
    value = tostring(var.waf_node_port)
  }

  set {
    name  = "waf.ingressClassName"
    value = var.waf_ingress_class_name
  }

  depends_on = [helm_release.user_service]
}
