#!/usr/bin/env bash

set -e

# Start all containers carrying the given labels. Does nothing if there are none,
# as the registry caches and the NFS server are optional.
start_by_label() {
  local filters=() label containers
  for label in "$@"; do
    filters+=(--filter "label=$label")
  done
  containers=$(docker ps -aq "${filters[@]}")
  if [ -n "$containers" ]; then
    docker start $containers
  fi
}

nodes=$(docker ps -a --filter "label=io.x-k8s.kind.cluster=cfk8s" --format '{{.Names}}')
if [ -z "$nodes" ]; then
  echo "Kind cluster 'cfk8s' does not exist. Run 'make up' to create it." >&2
  exit 1
fi

# Start the nodes before the other containers, so that those do not take over the nodes' IPs.
echo "Starting kind cluster 'cfk8s'..."
start_by_label "io.x-k8s.kind.cluster=cfk8s" "io.x-k8s.kind.role=control-plane"
start_by_label "io.x-k8s.kind.cluster=cfk8s" "io.x-k8s.kind.role=worker"

# The mount done by create-kind.sh does not survive a container restart.
echo "Mounting /unmasked-sys on all nodes..."
for node in $nodes; do
  docker exec "$node" sh -c \
    'mkdir -p /unmasked-sys && { mountpoint -q /unmasked-sys || mount -t sysfs -o ro sysfs /unmasked-sys; }'
done

echo "Starting registry caches and NFS server..."
start_by_label "com.docker.compose.project=cache"
start_by_label "com.docker.compose.project=nfs"

echo "Starting load balancers and cloud provider..."
start_by_label "io.x-k8s.cloud-provider-kind.cluster=cfk8s"
start_by_label "com.docker.compose.project=cloud-provider"

echo "Waiting for the Kubernetes API..."
for _ in $(seq 60); do
  if docker exec cfk8s-control-plane kubectl --kubeconfig /etc/kubernetes/admin.conf get --raw /readyz >/dev/null 2>&1; then
    echo "Kubernetes API is ready. Cloud Foundry usually needs another 5-10 minutes to recover."
    exit 0
  fi
  sleep 2
done

echo "Kubernetes API did not become ready in time." >&2
exit 1
