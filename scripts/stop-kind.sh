#!/usr/bin/env bash

set -e

# Stop all running containers carrying the given label.
stop_by_label() {
  local containers
  containers=$(docker ps -q --filter "label=$1")
  if [ -n "$containers" ]; then
    # Allow more than the default 10s, so that etcd and the databases can shut down cleanly.
    docker stop -t 60 $containers
  fi
}

# Stop the cloud provider first, so that it does not react to the nodes going away.
echo "Stopping cloud provider and load balancers..."
stop_by_label "com.docker.compose.project=cloud-provider"
stop_by_label "io.x-k8s.cloud-provider-kind.cluster=cfk8s"

echo "Stopping kind cluster 'cfk8s'..."
# On shutdown, kube-apiserver waits for open connections for longer than the docker stop timeout.
# It is stateless, so stop it early with a short limit. That leaves etcd time to shut down cleanly.
# The kubelet has to be stopped first, as it would restart kube-apiserver.
if [ -n "$(docker ps -q --filter 'name=^cfk8s-control-plane$')" ]; then
  docker exec cfk8s-control-plane sh -c \
    'systemctl stop kubelet; crictl ps -q --name "^kube-apiserver$" | xargs -r crictl stop --timeout 5' || true
fi
stop_by_label "io.x-k8s.kind.cluster=cfk8s"

echo "Stopping NFS server and registry caches..."
stop_by_label "com.docker.compose.project=nfs"
stop_by_label "com.docker.compose.project=cache"

echo "Stopped. Run 'make start' to resume."
