# AI-Native DevOps Assignment 4: Secure API Platform using Kong on Kubernetes

## Tech Stack
- Microservice: Python FastAPI
- DB: SQLite (PVC-backed file)
- Password hashing: bcrypt
- Token auth: JWT HS256 (`JWT_SECRET` from Kubernetes Secret)
- API Gateway: Kong OSS in DB-less mode
- WAF/DDoS layer: NGINX Ingress Controller with ModSecurity + OWASP CRS

## Architecture
```text
Client
  |
  v
NGINX Ingress + ModSecurity (NodePort)
  |
  v
Kong Gateway (DB-less, route/plugins)
  |
  v
user-service (FastAPI) + SQLite (PVC)
```

## Repository Structure
```text
.
├── microservice/
│   ├── app/
│   ├── Dockerfile
│   └── sqlite.db (optional runtime)
├── helm/
│   ├── user-service/
│   └── kong/
├── kong/
│   ├── plugins/
│   │   └── custom.lua
│   └── kong.yaml
├── k8s/
│   └── deployment.yaml
├── terraform/
├── README.md
└── ai-usage.md
```

## Prerequisites
- Docker
- kind
- kubectl
- Helm v3+

## Local Run (microservice only)
```bash
cd microservice
python3 -m venv .venv
source .venv/bin/activate
pip install -r app/requirements.txt
export JWT_SECRET='replace-this-jwt-shared-secret'
export JWT_ISSUER='kong-user-service-client'
export SQLITE_PATH='./sqlite.db'
uvicorn app.main:app --host 0.0.0.0 --port 8000
```

## Kubernetes Deployment (kind)

### 1) Create cluster
```bash
kind create cluster --name kong-assignment4
```

### 2) Build and load service image
```bash
docker build -t user-service:latest ./microservice
kind load docker-image user-service:latest --name kong-assignment4
```

### 3) Install user-service chart
```bash
helm upgrade --install user-service ./helm/user-service \
  --set image.repository=user-service \
  --set image.tag=latest \
  --set env.jwtSecret='replace-this-jwt-shared-secret' \
  --set env.jwtIssuer='kong-user-service-client'
```

### 4) Install Kong + WAF chart
```bash
helm upgrade --install kong ./helm/kong \
  --set upstream.host='user-service-user-service' \
  --set upstream.port=8000 \
  --set jwt.consumerUsername='user-service-client' \
  --set jwt.consumerKey='kong-user-service-client' \
  --set jwt.secret='replace-this-jwt-shared-secret' \
  --set allowedCIDRs[0]='0.0.0.0/0'
```

### 5) Access endpoint
Use the kind node IP with NodePort `30080` (default):
```bash
NODE_IP=$(docker inspect -f '{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}' kong-assignment4-control-plane)
BASE_URL="http://${NODE_IP}:30080"
echo "$BASE_URL"
```

## API Flow and Validation

### Public routes (`/health`, `/verify`, `/login`)
```bash
curl -i "$BASE_URL/health"
curl -i "$BASE_URL/verify"
```

### JWT flow (`/login` then `/users`)
```bash
TOKEN=$(curl -s -X POST "$BASE_URL/login" \
  -H 'Content-Type: application/json' \
  -d '{"username":"demo","password":"demo123"}' | sed -n 's/.*"access_token":"\([^"]*\)".*/\1/p')

echo "$TOKEN"

curl -i "$BASE_URL/users" \
  -H "Authorization: Bearer $TOKEN"
```

### Protected route behavior (without JWT)
```bash
curl -i "$BASE_URL/users"
```
Expected: 401/403 from Kong JWT plugin.

### Auth bypass strategy
- JWT plugin is attached only to `/users` route in `kong/kong.yaml`.
- `/health`, `/verify`, and `/login` do not have route-level JWT plugin.

### Rate limiting test (10 req/min/IP)
```bash
for i in $(seq 1 12); do
  code=$(curl -s -o /dev/null -w "%{http_code}" "$BASE_URL/health")
  echo "$i -> $code"
done
```
Expected: request 11+ in a 1-minute window returns `429`.

### IP allowlist test
- Allowed CIDRs configured by `helm/kong/values.yaml` -> `allowedCIDRs`.
- Example to restrict to localhost only:
```bash
helm upgrade kong ./helm/kong --reuse-values --set allowedCIDRs[0]='127.0.0.1/32'
```
Expected: traffic not matching allowlist is blocked by Kong `ip-restriction` plugin.

### WAF/ModSecurity block test
```bash
curl -i "$BASE_URL/health?input=<script>alert(1)</script>"
curl -i "$BASE_URL/health?id=1%20UNION%20SELECT%201"
```
Expected: `403` blocked by ModSecurity/OWASP CRS before Kong upstream handling.

## Custom Lua behavior
`kong/plugins/custom.lua` is mounted into Kong pod and executed via the `pre-function` plugin.

Verification:
```bash
curl -i "$BASE_URL/health" | grep -i 'X-Platform'
```
Expected header:
```text
X-Platform: kong-secure-api
```

## Troubleshooting
```bash
kubectl get pods
kubectl get svc
kubectl logs deploy/user-service-user-service
kubectl logs deploy/kong-kong
kubectl logs deploy/kong-kong-nginx
```

## Security Notes
- Default secrets in `values.yaml` are placeholders.
- Override `env.jwtSecret` and `jwt.secret` for non-local use.
- Keep JWT issuer/key/secret aligned across microservice and Kong consumer config.
