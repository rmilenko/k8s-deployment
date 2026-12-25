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
stop_by_label "io.x-k8s.kind.cluster=cfk8s"

echo "Stopping NFS server and registry caches..."
stop_by_label "com.docker.compose.project=nfs"
stop_by_label "com.docker.compose.project=cache"

echo "Stopped. Run 'make start' to resume."
