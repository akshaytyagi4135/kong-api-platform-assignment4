# Demo Script (~5 mins)

## 0:00 - 0:30 Setup Proof
```bash
helm version
kind --version
kubectl version --client
```
Say: "Helm, kind, and kubectl are installed and working."

## 0:30 - 1:20 Deploy (Helm path)
```bash
kind create cluster --name kong-assignment4

docker build -t user-service:latest ./microservice
kind load docker-image user-service:latest --name kong-assignment4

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

kubectl -n default rollout status deploy/user-service-user-service
kubectl -n default rollout status deploy/kong-kong
kubectl -n default rollout status deploy/kong-kong-nginx
```
Say: "Traffic path is Client -> WAF -> Kong -> user-service."

## 1:20 - 1:40 Open Access Endpoint
Terminal A:
```bash
kubectl -n default port-forward svc/kong-kong-nginx 8080:80
```
Terminal B:
```bash
BASE_URL=http://127.0.0.1:8080
```

## 1:40 - 2:40 Public vs Protected + JWT flow
```bash
curl -i "$BASE_URL/health"
curl -i "$BASE_URL/verify"
curl -i "$BASE_URL/users"
```
Expected:
- `/health` 200
- `/verify` 200
- `/users` 401 without token

```bash
LOGIN_RESP=$(curl -s -X POST "$BASE_URL/login" \
  -H 'Content-Type: application/json' \
  -d '{"username":"demo","password":"demo123"}')
echo "$LOGIN_RESP"
TOKEN=$(echo "$LOGIN_RESP" | sed -n 's/.*"access_token":"\([^"]*\)".*/\1/p')

curl -i "$BASE_URL/users" -H "Authorization: Bearer $TOKEN"
```
Expected: `/users` returns 200 with users list.

Say: "`/health` and `/verify` bypass auth because JWT plugin is scoped only to `/users`."

## 2:40 - 3:20 Lua + Rate limit
```bash
curl -i "$BASE_URL/health" | grep -i 'X-Platform'
```
Expected: `X-Platform: kong-secure-api`

```bash
for i in $(seq 1 12); do
  code=$(curl -s -o /dev/null -w "%{http_code}" "$BASE_URL/health")
  echo "$i -> $code"
done
```
Expected: after threshold, returns `429`.

## 3:20 - 4:00 WAF/DDoS behavior
```bash
curl -i "$BASE_URL/health?input=<script>alert(1)</script>"
curl -i "$BASE_URL/health?id=1%20UNION%20SELECT%201"
```
Expected: `403` (blocked by ModSecurity/OWASP CRS).

Say: "Chosen open-source self-managed DDoS/WAF layer is ingress-nginx with ModSecurity + OWASP CRS."

## 4:00 - 4:40 IP Allowlist behavior
```bash
helm upgrade kong ./helm/kong \
  --set upstream.host='user-service-user-service' \
  --set upstream.port=8000 \
  --set jwt.consumerUsername='user-service-client' \
  --set jwt.consumerKey='kong-user-service-client' \
  --set jwt.secret='replace-this-jwt-shared-secret' \
  --set-string allowedCIDRs\[0\]='127.0.0.1/32'

kubectl -n default rollout restart deploy/kong-kong
kubectl -n default rollout status deploy/kong-kong
curl -i "$BASE_URL/health"
```
Expected: `403` + `IP address not allowed`.

Revert:
```bash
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

## 4:40 - 5:00 Terraform IaC path proof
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
Say: "Terraform deploys namespace + both Helm releases declaratively."
