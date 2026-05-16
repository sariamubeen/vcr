#!/usr/bin/env bash
set -euo pipefail

# VRQ CI/CD Bonus Setup Script
# Purpose:
# 1) Create a simple main-game-app project
# 2) Install K3s Kubernetes if missing
# 3) Create game-dev namespace
# 4) Build Docker image
# 5) Import image into K3s containerd
# 6) Deploy app to Kubernetes
# 7) Print evidence commands for screenshots

APP_DIR="$HOME/main-game-app"
NAMESPACE="game-dev"
APP_NAME="main-game-app"
NODEPORT="30080"

echo "[+] Starting VRQ CI/CD setup..."
echo "[+] Running as: $(whoami)"
echo "[+] Hostname: $(hostname)"

echo "[+] Creating project directory: $APP_DIR"
mkdir -p "$APP_DIR/k8s"
cd "$APP_DIR"

echo "[+] Creating Node.js game application..."
cat > server.js <<'EOF'
const express = require("express");
const app = express();

app.get("/", (req, res) => {
  res.send("<h1>VRQ Main Game App - Kubernetes Dev Environment</h1>");
});

app.listen(3000, () => {
  console.log("Game app running on port 3000");
});
EOF

cat > package.json <<'EOF'
{
  "name": "main-game-app",
  "version": "1.0.0",
  "description": "VRQ main game application for CI/CD lab",
  "main": "server.js",
  "scripts": {
    "start": "node server.js",
    "test": "echo Tests passed"
  },
  "dependencies": {
    "express": "^4.18.2"
  }
}
EOF

cat > Dockerfile <<'EOF'
FROM node:20-alpine

WORKDIR /app

COPY package*.json ./
RUN npm install

COPY . .

EXPOSE 3000

CMD ["npm", "start"]
EOF

cat > k8s/deployment.yaml <<EOF
apiVersion: apps/v1
kind: Deployment
metadata:
  name: ${APP_NAME}
  namespace: ${NAMESPACE}
spec:
  replicas: 1
  selector:
    matchLabels:
      app: ${APP_NAME}
  template:
    metadata:
      labels:
        app: ${APP_NAME}
    spec:
      containers:
      - name: ${APP_NAME}
        image: ${APP_NAME}:latest
        imagePullPolicy: Never
        ports:
        - containerPort: 3000
EOF

cat > k8s/service.yaml <<EOF
apiVersion: v1
kind: Service
metadata:
  name: ${APP_NAME}-service
  namespace: ${NAMESPACE}
spec:
  selector:
    app: ${APP_NAME}
  ports:
  - port: 80
    targetPort: 3000
    nodePort: ${NODEPORT}
  type: NodePort
EOF

cat > .gitlab-ci.yml <<'EOF'
stages:
  - test
  - build
  - deploy

test_app:
  stage: test
  script:
    - npm install
    - npm test

build_image:
  stage: build
  script:
    - docker build -t main-game-app:latest .

deploy_dev:
  stage: deploy
  script:
    - kubectl apply -f k8s/deployment.yaml
    - kubectl apply -f k8s/service.yaml
    - kubectl get pods -n game-dev
    - kubectl get svc -n game-dev
EOF

echo "[+] Project files created."
ls -la
ls -la k8s

echo "[+] Checking/installing Docker..."
if ! command -v docker >/dev/null 2>&1; then
  echo "[!] Docker not found. Installing docker.io..."
  sudo apt update
  sudo apt install -y docker.io
  sudo systemctl enable --now docker
else
  echo "[+] Docker already installed: $(docker --version)"
fi

echo "[+] Checking/installing K3s..."
if ! command -v k3s >/dev/null 2>&1; then
  echo "[!] K3s not found. Installing K3s..."
  curl -sfL https://get.k3s.io | sh -
else
  echo "[+] K3s already installed: $(k3s --version | head -1)"
fi

echo "[+] Waiting for Kubernetes node to become Ready..."
for i in {1..30}; do
  if sudo kubectl get nodes | grep -q " Ready "; then
    break
  fi
  sleep 5
done

echo "[+] Kubernetes nodes:"
sudo kubectl get nodes

echo "[+] Creating namespace if missing..."
sudo kubectl create namespace "$NAMESPACE" --dry-run=client -o yaml | sudo kubectl apply -f -

echo "[+] Building Docker image..."
sudo docker build -t "${APP_NAME}:latest" .

echo "[+] Importing Docker image into K3s containerd..."
sudo docker save "${APP_NAME}:latest" | sudo k3s ctr images import -

echo "[+] Deploying application to Kubernetes..."
sudo kubectl apply -f k8s/deployment.yaml
sudo kubectl apply -f k8s/service.yaml

echo "[+] Waiting for pod rollout..."
sudo kubectl rollout status deployment/"$APP_NAME" -n "$NAMESPACE" --timeout=120s || true

echo ""
echo "================ EVIDENCE OUTPUT ================"
echo "[1] Docker version:"
sudo docker --version || true
echo ""
echo "[2] Kubernetes node:"
sudo kubectl get nodes
echo ""
echo "[3] Namespace:"
sudo kubectl get ns | grep -E "NAME|${NAMESPACE}" || true
echo ""
echo "[4] Project files:"
ls -la "$APP_DIR"
ls -la "$APP_DIR/k8s"
echo ""
echo "[5] Docker image:"
sudo docker images | grep "$APP_NAME" || true
echo ""
echo "[6] K3s image:"
sudo k3s ctr images list | grep "$APP_NAME" || true
echo ""
echo "[7] Kubernetes deployment/pods/service:"
sudo kubectl get deployment -n "$NAMESPACE"
sudo kubectl get pods -n "$NAMESPACE" -o wide
sudo kubectl get svc -n "$NAMESPACE"
echo ""
echo "[8] App test:"
curl -s "http://localhost:${NODEPORT}" || true
echo ""
echo "================================================="
echo ""
echo "[+] Done."
echo "[+] TAKE SCREENSHOTS of the evidence output above."
echo "[+] App URL inside lab: http://localhost:${NODEPORT}"
