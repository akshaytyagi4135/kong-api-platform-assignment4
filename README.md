# AI-Native DevOps Assignment 4: Secure API Platform using Kong on Kubernetes

## Stack Decision (Task 0)
- Microservice: Python FastAPI
- DB: SQLite (auto-init at startup)
- Password hashing: `bcrypt`
- JWT: HS256 using `JWT_SECRET` from Kubernetes Secret
- Gateway: Kong OSS (DB-less)
- WAF/DDoS layer: ingress-nginx + ModSecurity + OWASP CRS

## Architecture
```text
Client
  -> NGINX Ingress Controller + ModSecurity (WAF)
  -> Kong (DB-less, declarative plugins/routes)
  -> user-service (FastAPI + SQLite PVC)
```

## Key Security Behavior
- Public routes (no Kong JWT required): `/health`, `/verify`, `/login`
- Protected route (Kong JWT required): `/users`
- Global gateway controls:
  - Rate limit: `10 req/min` per IP
  - IP allowlist via `allowedCIDRs`
- Custom Lua logic via Kong `pre-function` plugin:
  - injects `X-Platform: kong-secure-api`

## Prerequisites
- Docker Desktop running
- `kubectl`
- `helm`
- `kind`
- `terraform`

## Deploy With Helm (Manual)

### 1) Tool checks
```bash
helm version
kind --version
kubectl version --client
```

### 2) Create kind cluster
```bash
kind create cluster --name kong-assignment4
```

### 3) Build and load app image
```bash
docker build -t user-service:latest ./microservice
kind load docker-image user-service:latest --name kong-assignment4
```

### 4) Install charts
```bash
helm upgrade --install user-service ./helm/user-service \
  --set image.repository=user-service \
  --set image.tag=latest \
  --set env.jwtSecret='replace-this-jwt-shared-secret' \
  --set env.jwtIssuer='kong-user-service-client'

helm upgrade --install kong ./helm/kong \
  --set upstream.host='user-service-user-service' \
  --set upstream.port=8000 \
  --set jwt.consumerUsername='user-service-client' \
  --set jwt.consumerKey='kong-user-service-client' \
  --set jwt.secret='replace-this-jwt-shared-secret' \
  --set-string allowedCIDRs\[0\]='0.0.0.0/0'
```

### 5) Wait for readiness
```bash
kubectl get pods -A
kubectl -n default rollout status deploy/user-service-user-service
kubectl -n default rollout status deploy/kong-kong
kubectl -n default rollout status deploy/kong-kong-nginx
```

### 6) Access endpoint (recommended local port-forward)
```bash
kubectl -n default port-forward svc/kong-kong-nginx 8080:80
```
Use `BASE_URL=http://127.0.0.1:8080`.

## Deploy With Terraform

Terraform manages:
- namespace
- `helm_release` for `user-service`
- `helm_release` for `kong`

### Files
- `terraform/versions.tf`
- `terraform/providers.tf`
- `terraform/variables.tf`
- `terraform/main.tf`
- `terraform/outputs.tf`
- `terraform/terraform.tfvars.example`

### Terraform run
```bash
cd terraform
terraform init
terraform validate
terraform plan \
  -var 'jwt_secret=replace-this-jwt-shared-secret' \
  -var 'namespace=assignment4' \
  -var 'user_service_release_name=user-service-tf' \
  -var 'kong_release_name=kong-tf' \
  -var 'waf_node_port=30081' \
  -var 'waf_ingress_class_name=kong-waf-tf'

terraform apply -auto-approve \
  -var 'jwt_secret=replace-this-jwt-shared-secret' \
  -var 'namespace=assignment4' \
  -var 'user_service_release_name=user-service-tf' \
  -var 'kong_release_name=kong-tf' \
  -var 'waf_node_port=30081' \
  -var 'waf_ingress_class_name=kong-waf-tf'
```

### Validate Terraform deployment
```bash
kubectl -n assignment4 get pods,svc
kubectl -n assignment4 port-forward svc/kong-tf-kong-nginx 8081:80
curl -i http://127.0.0.1:8081/health
```

## API Verification Commands
```bash
BASE_URL=http://127.0.0.1:8080

# Public
curl -i "$BASE_URL/health"
curl -i "$BASE_URL/verify"

# Protected without token (expect 401)
curl -i "$BASE_URL/users"

# Login
LOGIN_RESP=$(curl -s -X POST "$BASE_URL/login" \
  -H 'Content-Type: application/json' \
  -d '{"username":"demo","password":"demo123"}')
TOKEN=$(echo "$LOGIN_RESP" | sed -n 's/.*"access_token":"\([^"]*\)".*/\1/p')

# Protected with token (expect 200)
curl -i "$BASE_URL/users" -H "Authorization: Bearer $TOKEN"

# Custom Lua header evidence
curl -i "$BASE_URL/health" | grep -i 'X-Platform'

# Rate limit (expect 429 once limit reached)
for i in $(seq 1 12); do
  code=$(curl -s -o /dev/null -w "%{http_code}" "$BASE_URL/health")
  echo "$i -> $code"
done

# WAF block tests (expect 403)
curl -i "$BASE_URL/health?input=<script>alert(1)</script>"
curl -i "$BASE_URL/health?id=1%20UNION%20SELECT%201"
```

## IP Allowlist Behavior Test
```bash
# Restrict
helm upgrade kong ./helm/kong \
  --set upstream.host='user-service-user-service' \
  --set upstream.port=8000 \
  --set jwt.consumerUsername='user-service-client' \
  --set jwt.consumerKey='kong-user-service-client' \
  --set jwt.secret='replace-this-jwt-shared-secret' \
  --set-string allowedCIDRs\[0\]='127.0.0.1/32'

kubectl -n default rollout restart deploy/kong-kong
kubectl -n default rollout status deploy/kong-kong
curl -i http://127.0.0.1:8080/health
# Expect 403 with "IP address not allowed"

# Re-open
helm upgrade kong ./helm/kong \
  --set upstream.host='user-service-user-service' \
  --set upstream.port=8000 \
  --set jwt.consumerUsername='user-service-client' \
  --set jwt.consumerKey='kong-user-service-client' \
  --set jwt.secret='replace-this-jwt-shared-secret' \
  --set-string allowedCIDRs\[0\]='0.0.0.0/0'

kubectl -n default rollout restart deploy/kong-kong
kubectl -n default rollout status deploy/kong-kong
```

## Validation Evidence (captured)
- `helm version`: `v4.1.1`
- `helm lint ./helm/user-service`: passed
- `helm lint ./helm/kong`: passed
- `helm template` both charts: passed
- Sample live responses:
  - `/health`: `200` + `X-Platform: kong-secure-api`
  - `/verify`: `200`
  - `/users` without token: `401 Unauthorized`
  - `/users` with token: `200`
  - rate limit loop returns `429`
  - WAF payload tests return `403`
  - IP allowlist restrictive mode returns `403` with `IP address not allowed`

## Troubleshooting
- If Helm cannot reach cluster:
  - ensure Docker Desktop is running
  - verify context: `kubectl config current-context` should be `kind-kong-assignment4`
- If Kong returns stale behavior after config changes:
  - `kubectl -n default rollout restart deploy/kong-kong`
- If WAF pod fails probes:
  - `kubectl -n default logs deploy/kong-kong-nginx`
- Useful commands:
```bash
kubectl get pods -A
kubectl -n default get svc,ep
docker inspect -f '{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}' kong-assignment4-control-plane
```

## Demo Script
Use `DEMO.md` for an exact ~5 minute recording script.
