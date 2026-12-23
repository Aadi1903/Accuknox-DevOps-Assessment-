# Wisecow DevOps — Accuknox Practical Assessment (Problem Statement 1)

Containerization, Kubernetes deployment manifests, TLS Ingress configuration, and a GitHub Actions CI/CD pipeline for the [Wisecow](https://github.com/nyrahul/wisecow) application.

---

## 1. Project Overview

**Wisecow** (`wisecow.sh`) is a lightweight Bash HTTP server that combines `fortune` and `cowsay` to return a random quote inside an ASCII cow over port `4499`.

From inspecting `wisecow.sh`:
- **Runtime:** Bash (`#!/usr/bin/env bash`)
- **Entry point:** `./wisecow.sh`
- **Port:** `4499` (`SRVPORT=4499`)
- **Dependencies:** `fortune-mod`, `cowsay`, `netcat-openbsd` (provides `nc` with `-lN` support)
- **Runtime behavior:** Creates a FIFO named pipe (`response`) in the working directory and serves requests in a `while [ 1 ]` loop using `nc -lN 4499`.

---

## 2. Architecture and Workflow

```text
Developer Push (main)
        │
        ▼
GitHub Actions (.github/workflows/ci-cd.yml)
  ├─ 1. Build Docker image from Dockerfile
  ├─ 2. Push image to GitHub Container Registry (ghcr.io)
  └─ 3. [Optional] Deploy manifests to Kubernetes (when enabled)
        │
        ▼
Kubernetes Cluster
  Ingress (HTTPS / TLS via wisecow-tls-secret, host: wisecow.example.com)
        │
        ▼
  Service (wisecow-service, ClusterIP, port 80 → targetPort 4499)
        │
        ▼
  Deployment (wisecow-deployment, 2 replicas, non-root container on port 4499)
```

---

## 3. Technology Stack

| Layer | Technology |
| --- | --- |
| Application | Bash, `fortune-mod`, `cowsay`, `netcat-openbsd` |
| Containerization | Docker (`debian:bookworm-slim` base image) |
| Orchestration | Kubernetes (`Deployment`, `Service`, `Ingress`) |
| Ingress / TLS | NGINX Ingress Controller + Kubernetes TLS Secret |
| CI/CD | GitHub Actions |
| Container Registry | GitHub Container Registry (`ghcr.io`) |

---

## 4. Repository Structure

```text
wisecow-devops/
├── wisecow.sh                  # Original Wisecow application (unmodified)
├── LICENSE                     # Original Apache 2.0 license
├── Dockerfile                  # Non-root production Dockerfile
├── .dockerignore               # Excludes non-runtime files from image context
├── README.md                   # Project documentation
├── k8s/
│   ├── deployment.yaml         # Kubernetes Deployment (2 replicas, probes, limits)
│   ├── service.yaml            # Internal ClusterIP Service (80 -> 4499)
│   └── ingress.yaml            # NGINX Ingress with TLS configuration
└── .github/
    └── workflows/
        └── ci-cd.yml           # CI build/push + optional CD deployment workflow
```

---

## 5. Docker Build and Run Instructions *(Requires Docker)*

```bash
# Build the image
docker build -t wisecow:latest .

# Run the container
docker run -d --name wisecow -p 4499:4499 wisecow:latest

# Test the application
curl http://localhost:4499
```

**Dockerfile highlights:**
- Uses `debian:bookworm-slim` so `netcat-openbsd` supports `nc -lN`.
- Adds `/usr/games` to `PATH` because Debian installs `fortune` and `cowsay` there.
- Runs as a dedicated non-root user (`wisecow`) with ownership of `/app` (required for the `response` FIFO file).

---

## 6. Kubernetes Deployment Instructions *(Requires a Kubernetes Cluster)*

1. Update the image in `k8s/deployment.yaml`:
   ```yaml
   image: ghcr.io/aadi1903/wisecow-app:latest
   ```
2. Ensure an NGINX Ingress Controller is installed in the cluster.
3. Create the TLS Secret (see Section 9).
4. Apply the manifests:
   ```bash
   kubectl apply -f k8s/deployment.yaml
   kubectl apply -f k8s/service.yaml
   kubectl apply -f k8s/ingress.yaml
   ```
5. Verify the rollout:
   ```bash
   kubectl rollout status deployment/wisecow-deployment
   kubectl get pods,svc,ingress
   ```

---

## 7. CI/CD Pipeline Explanation

The workflow in `.github/workflows/ci-cd.yml` runs automatically on pushes to `main` (and can also be triggered manually via `workflow_dispatch`):

1. **Build & Push (`build-and-push` job):**
   - Checks out the repository.
   - Sets up Docker Buildx.
   - Authenticates to `ghcr.io`.
   - Tags the image with both `latest` (on `main`) and `sha-<commit>`.
   - Builds and pushes the Docker image using GitHub Actions layer caching.
2. **Continuous Deployment (`deploy` job — optional):**
   - Disabled by default (`if: github.event_name == 'push' && vars.ENABLE_K8S_DEPLOY == 'true'`).
   - When enabled with valid cluster credentials, applies `k8s/*.yaml`, updates the Deployment image to the new commit SHA tag, and waits for rollout completion.

---

## 8. Required GitHub Secrets and Variables

| Name | Type | Purpose |
| --- | --- | --- |
| `GITHUB_TOKEN` | Built-in Secret | Default token used to push to `ghcr.io` (requires `packages: write`) |
| `GHCR_TOKEN` | Secret *(optional)* | Custom PAT if you prefer not to use `GITHUB_TOKEN` |
| `KUBE_CONFIG_DATA` | Secret *(for CD)* | Base64/raw kubeconfig for the target Kubernetes cluster |
| `ENABLE_K8S_DEPLOY` | Variable *(for CD)* | Set to `true` to enable the optional `deploy` job |

No secrets, tokens, passwords, or private keys are hardcoded in this repository.

---

## 9. TLS Configuration

`k8s/ingress.yaml` configures HTTPS routing for the placeholder hostname `wisecow.example.com` and references a Kubernetes TLS Secret named `wisecow-tls-secret`.

- **Implemented in this repo:** Ingress TLS block, `ssl-redirect: "true"` annotation, and secret reference.
- **Requires actual infrastructure:** Creating the certificate and Secret.

To supply certificates in a real cluster:

- **Option A — Existing certificate / key:**
  ```bash
  kubectl create secret tls wisecow-tls-secret \
    --cert=path/to/tls.crt \
    --key=path/to/tls.key
  ```
- **Option B — Automated TLS with cert-manager:**
  Install `cert-manager`, create a `ClusterIssuer`, and uncomment `cert-manager.io/cluster-issuer` in `k8s/ingress.yaml`.

---

## 10. Running the Application Locally *(Without Docker)*

On Debian/Ubuntu:

```bash
sudo apt update && sudo apt install -y fortune-mod cowsay netcat-openbsd
chmod +x wisecow.sh
./wisecow.sh
```

Then open `http://localhost:4499` in a browser or run `curl http://localhost:4499`.

---

## Problem Statement 2 – Bash Automation Scripts

Two standalone Bash scripts are provided in `scripts/` for system monitoring and application availability checks.

### 1. `scripts/system_monitor.sh`

- **Purpose:** Monitors CPU usage, memory usage, root disk (`/`) utilization, and the top running processes by CPU usage.
- **Features & Thresholds:**
  - Configurable via environment variables (all default to `80%`): `CPU_THRESHOLD`, `MEM_THRESHOLD`, `DISK_THRESHOLD`.
  - Configurable top process count via `TOP_PROCS` (default: `5`).
  - Emits `[ALERT]` whenever a metric meets or exceeds its threshold and `[OK]` otherwise.
  - Handles missing utilities gracefully (`top` falls back to `/proc/stat`, `free` falls back to `/proc/meminfo`, and missing `df`/`ps` emit warnings instead of crashing).
- **Log file:** `./system_monitor.log` (override with `LOG_FILE`).
- **How to run:**
  ```bash
  chmod +x scripts/system_monitor.sh
  ./scripts/system_monitor.sh

  # Example with custom thresholds and log file
  CPU_THRESHOLD=75 MEM_THRESHOLD=85 DISK_THRESHOLD=90 LOG_FILE=/tmp/sysmon.log ./scripts/system_monitor.sh
  ```
- **Sample output:**
  ```text
  [2026-12-23 11:15:00] [INFO] ========== Starting System Health Check ==========
  [2026-12-23 11:15:00] [OK] CPU usage is 12% (threshold: 80%)
  [2026-12-23 11:15:00] [OK] Memory usage is 44% (threshold: 80%)
  [2026-12-23 11:15:00] [ALERT] Disk (/) usage is 83% (threshold: 80%) - EXCEEDED!
  [2026-12-23 11:15:00] [INFO] Top 5 running processes by CPU usage:
    PID COMMAND         %CPU %MEM
   1234 node             4.5  3.2
    567 bash             1.2  0.4
  [2026-12-23 11:15:00] [INFO] Summary: 1 alert(s) triggered.
  [2026-12-23 11:15:00] [INFO] ========== System Health Check Complete ==========
  ```

### 2. `scripts/health_checker.sh`

- **Purpose:** Checks whether an HTTP/HTTPS application URL is reachable and responding successfully using `curl`.
- **Features:**
  - Accepts the target URL as a command-line argument (never hardcoded).
  - Validates argument count and URL scheme (`http://` or `https://`).
  - Handles missing `curl`, connection failures, and timeouts (`TIMEOUT_SECONDS`, default: `10`).
  - Treats HTTP `2xx` and `3xx` as `UP`, and `4xx`, `5xx`, or failed connections as `DOWN`.
- **Log file:** `./health_checker.log` (override with `LOG_FILE`).
- **How to run:**
  ```bash
  chmod +x scripts/health_checker.sh
  ./scripts/health_checker.sh http://localhost:4499
  echo "Exit code: $?"
  ```
- **Sample output:**
  ```text
  [2026-12-23 11:16:00] [UP] URL=http://localhost:4499 | HTTP Status: 200
  ```
  Or when unreachable / failing:
  ```text
  [2026-12-23 11:16:05] [DOWN] URL=http://localhost:4499 | Failed to connect or timed out (curl exit code: 7, HTTP code: 000)
  ```
- **Exit codes:**
  | Code | Meaning |
  | --- | --- |
  | `0` | Application is `UP` (HTTP `2xx` or `3xx`) |
  | `1` | Application is `DOWN` (HTTP `4xx`/`5xx`, unexpected status, timeout, or connection failure) |
  | `2` | Invalid or missing command-line arguments |
  | `3` | Required utility `curl` is missing |
