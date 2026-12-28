# Detect the host's IANA timezone (e.g. "Europe/Berlin").
# Works on macOS and Linux. Falls back to UTC if detection fails.
function detect_host_timezone() {
    local tz=""
    if [ -L /etc/localtime ]; then
        # Works on macOS and most Linux distros where /etc/localtime is a symlink
        tz=$(readlink /etc/localtime | sed 's|.*/zoneinfo/||')
    elif [ -f /etc/timezone ]; then
        # Debian/Ubuntu store the timezone name here
        tz=$(cat /etc/timezone)
    fi
    echo "${tz:-UTC}"
}

function echo_green() {
    green='\033[0;32m'
    nc='\033[0m'
    echo -e "${green}${*}${nc}"
}

function echo_yellow() {
    yellow='\033[0;33m'
    nc='\033[0m'
    echo -e "${yellow}${*}${nc}"
}

function echo_red() {
    red='\033[0;31m'
    nc='\033[0m'
    echo -e "${red}${*}${nc}"
}

# Cross-platform timeout function
# Works on Linux (timeout) and macOS (gtimeout or fallback implementation)
function run_with_timeout() {
    local timeout_duration=$1
    shift
    local cmd="$@"

    # Try to use timeout command (Linux) or gtimeout (macOS with GNU coreutils)
    if command -v timeout >/dev/null 2>&1; then
        timeout "$timeout_duration" $cmd
    elif command -v gtimeout >/dev/null 2>&1; then
        gtimeout "$timeout_duration" $cmd
    else
        # Fallback: implement timeout using background process
        # Convert timeout duration to seconds
        local timeout_seconds
        if [[ "$timeout_duration" =~ ^([0-9]+)m$ ]]; then
            timeout_seconds=$((${BASH_REMATCH[1]} * 60))
        elif [[ "$timeout_duration" =~ ^([0-9]+)s$ ]]; then
            timeout_seconds=${BASH_REMATCH[1]}
        elif [[ "$timeout_duration" =~ ^([0-9]+)$ ]]; then
            timeout_seconds=${BASH_REMATCH[1]}
        else
            echo_red "Invalid timeout format: $timeout_duration"
            return 1
        fi

        # Run command in background
        $cmd &
        local cmd_pid=$!

        # Wait for command or timeout
        local elapsed=0
        while kill -0 $cmd_pid 2>/dev/null && [ $elapsed -lt $timeout_seconds ]; do
            sleep 1
            elapsed=$((elapsed + 1))
        done

        # Check if process is still running (timed out)
        if kill -0 $cmd_pid 2>/dev/null; then
            kill $cmd_pid 2>/dev/null
            wait $cmd_pid 2>/dev/null
            return 124  # Exit code 124 indicates timeout (matches GNU timeout)
        else
            wait $cmd_pid
            return $?
        fi
    fi
}

function startup_minio() {
    echo_green "Starting up Minio"
    kubectl apply -f "$(dirname "$0")/manifests/minio-dev.yaml"
}

function show_help() {
    cat << EOF
Usage: $0 <command> [flags] [ENV_VARS]

Commands:
    setup     Create and configure a local Kubernetes cluster with Weaviate
    upgrade   Upgrade an existing Weaviate installation
    clean     Remove the local Kubernetes cluster and all resources

Flags:
    --local-images    Upload local Docker images to the cluster instead of pulling from registry

Environment Variables:
  Cluster Configuration:
    WORKERS              Number of worker nodes in the Kind cluster (default: 0)
    REPLICAS            Number of Weaviate replicas to deploy (default: 1)
    WEAVIATE_VERSION    Specific Weaviate version to deploy (required)
    WEAVIATE_IMAGE_REGISTRY  Registry and repo that has WEAVIATE_VERSION (default: found
                        from the tag: cr.weaviate.io/semitechnologies/weaviate for releases,
                        docker.io/semitechnologies/weaviate-dev for branch and PR images)
    EXPOSE_PODS         Expose the Weaviate pods on the host, for http (starts in 8081), grpc (starts in 50052), metrics (starts in 2113) and profiler (starts in 6061) ports, (default: true)
    DEBUG                Run the script in debug mode (set -x) (default: false)
    DOCKER_CONFIG       Docker configuration file for the Kind cluster. Use after 'docker login' with your config file to allow KInD to access image pull secrets and avoid dockerhub rate limits. Often, this config can be found at /home/<user>/.docker/config.json. The path must NOT include ~.

  Network Configuration:
    WEAVIATE_PORT       HTTP API port (default: 8080)
    WEAVIATE_GRPC_PORT  gRPC API port (default: 50051)
    WEAVIATE_METRICS    Metrics port (default: 2112)

  Helm Configuration:
    HELM_TIMEOUT                Timeout for Helm operations (default: 10m)
    HELM_REPO_UPDATE_TIMEOUT    Timeout for Helm repo updates (default: 5m)

  Feature Flags:
    OBSERVABILITY               Enable Prometheus and Grafana monitoring (default: true)
    DASH0                       Enable Dash0 monitoring and observability (default: false)
    RBAC                        Enable Role-Based Access Control (default: false)
    AUTH_CONFIG                 Path to custom authentication and authorization configuration file (optional)
    ENABLE_BACKUP               Enable backup functionality with MinIO (default: false)
    S3_OFFLOAD                  Enable S3 data offloading with MinIO (default: false)
    USAGE_S3                    Enable collecting usage metrics in MinIO (default: false)
    ENABLE_RUNTIME_OVERRIDES    Enable weaviate configuration via runtime overrides(default: false)
    MCP_ENABLED                 Enable MCP server (default: false)
    MCP_WRITE_ACCESS            Enable MCP write access (default: false)
    COLLECTION_EXPORT           Enable collection export to S3/MinIO (default: false)
    NAMESPACES                  Enable namespaces (virtual clusters). Disables GraphQL. Needs RBAC=true and WEAVIATE_LICENSE_KEY (default: false)
    NAMESPACES_MAX_REPLICATION_FACTOR
                                REPLICATION_MAXIMUM_FACTOR of a namespaced cluster. Weaviate v1.41.0 and older only start with 1.
                                A value above 1 needs HELM_BRANCH (default: 1)
    RUNTIME_OVERRIDES_PATH      Path to runtime overrides configuration file (default: "/config/overrides.yaml")

  Dash0 Configuration (when DASH0=true):
    CLUSTER_NAME                Cluster identifier for Dash0 (default: "weaviate-local-cluster")
    DASH0_TOKEN                 Dash0 authorization token (required when DASH0=true)
    DASH0_ENDPOINT              Dash0 export endpoint (default: "ingress.eu-west-1.aws.dash0.com:4317")
    DASH0_API_ENDPOINT          Dash0 API endpoint (default: "api.eu-west-1.aws.dash0.com")

  Deployment Options:
    MODULES            Comma-separated list of Weaviate modules to enable (default: "")
                       Available modules: https://weaviate.io/developers/weaviate/model-providers
                       Custom modules:
                         * text2vec-transformers-model2vec: Configures a transformers module which uses
                           a model2vec image to scrifice quality for speed.
    HELM_BRANCH        Specific branch of weaviate-helm to use (default: "")
    VALUES_INLINE      Additional Helm values to pass inline (default: "")
    DELETE_STS         Delete StatefulSet during upgrade (default: false)

Examples:
    # Basic setup with single node
    WEAVIATE_VERSION="1.28.0" ./local-k8s.sh setup

    # Multi-node setup with monitoring disabled
    WORKERS=1 REPLICAS=3 WEAVIATE_VERSION="1.28.0" OBSERVABILITY=false ./local-k8s.sh setup

    # Setup with Dash0 monitoring enabled
    WEAVIATE_VERSION="1.28.0" DASH0=true CLUSTER_NAME="my-cluster" DASH0_TOKEN="your-token" ./local-k8s.sh setup

    # Setup with custom Dash0 endpoints
    WEAVIATE_VERSION="1.28.0" DASH0=true DASH0_TOKEN="your-token" DASH0_ENDPOINT="custom.dash0.com:4317" DASH0_API_ENDPOINT="api.custom.dash0.com" ./local-k8s.sh setup

    # Setup with increased timeouts for slow networks
    WEAVIATE_VERSION="1.28.0" HELM_TIMEOUT="20m" HELM_REPO_UPDATE_TIMEOUT="10m" ./local-k8s.sh setup

    # Setup with RBAC enabled
    WEAVIATE_VERSION="1.28.0" RBAC=true ./local-k8s.sh setup

    # Setup with custom authentication and authorization configuration
    WEAVIATE_VERSION="1.27.0" RBAC=true AUTH_CONFIG="./auth-config.yaml" ./local-k8s.sh setup

    # Setup with modules and backup enabled
    WEAVIATE_VERSION="1.28.0" MODULES="text2vec-transformers" ENABLE_BACKUP=true ./local-k8s.sh setup

    # Clean up all resources
    ./local-k8s.sh clean

Notes:
    - When using Mac with Docker, use 'host.docker.internal' instead of 'localhost'
      for container connectivity
    - RBAC default configuration creates a single admin user with 'admin-key'
    - Monitoring (when enabled) provides Grafana (port 3000) and Prometheus (port 9091)
    - Dash0 (when enabled) provides observability and monitoring via Dash0 operator

Troubleshooting:
    - For network timeouts, increase HELM_TIMEOUT and HELM_REPO_UPDATE_TIMEOUT
    - For slow connections, try: HELM_TIMEOUT="20m" HELM_REPO_UPDATE_TIMEOUT="10m"
    - The script includes automatic retry logic for Helm repository operations
EOF
}

function wait_for_minio() {
    kubectl wait pod/minio -n weaviate --for=condition=Ready --timeout=300s
    echo_green "Minio is ready"
    if [[ $ENABLE_BACKUP == "true" || $USAGE_S3 == "true" || $COLLECTION_EXPORT == "true" ]]; then
        echo_green "Creating Minio buckets"
        # mc ships in the minio image, so the buckets are created from the minio pod itself.
        # The pod has no readiness probe, so the alias step retries until the server answers.
        kubectl exec -n weaviate minio -- /bin/sh -c '
        set -e
        for i in $(seq 1 30); do
            /usr/bin/mc alias set minio http://localhost:9000 aws_access_key aws_secret_key && break
            [ "$i" -eq 30 ] && exit 1
            sleep 1
        done
        for bucket in weaviate-backups weaviate-usage weaviate-export; do
            if ! /usr/bin/mc ls "minio/$bucket" > /dev/null 2>&1; then
                /usr/bin/mc mb "minio/$bucket"
                /usr/bin/mc anonymous set public "minio/$bucket"
            else
                echo "Bucket minio/$bucket already exists."
            fi
        done'
    fi
}

function shutdown_minio() {
    echo_green "Shutting down Minio"
    kubectl delete -f  "$(dirname "$0")/manifests/minio-dev.yaml" || true
}

function wait_for_other_services() {
    echo "Waiting for other services to be ready..."
    # Wait for minio service to be ready if S3 offload or backup is enabled
    if [[ $need_minio == "true" ]]; then
        wait_for_minio
    fi

    # Wait for keycloak to be ready if OIDC is enabled
    if [[ $OIDC == "true" ]]; then
        wait_for_keycloak
    fi

    # Wait for monitoring to be ready if observability is enabled
    if [[ $OBSERVABILITY == "true" ]]; then
        wait_for_monitoring
    fi

    # Wait for Dash0 to be ready if enabled
    if [[ $DASH0 == "true" ]]; then
        wait_for_dash0
    fi
}

function curl_with_auth() {
    local url=$1
    local extra_args=${2:-}  # Optional additional curl arguments

    auth_enabled=$(is_auth_enabled)
    curl_cmd="curl -sf ${extra_args}"

    if [[ "$auth_enabled" == "true" ]]; then
        bearer_token=$(get_bearer_token)
        curl_cmd="$curl_cmd -H 'Authorization: Bearer $bearer_token'"
    fi

    curl_cmd="$curl_cmd $url"
    eval "$curl_cmd"
}

function wait_cluster_join() {
    node=$1

    echo_green "Wait for node ${node} to join the cluster"
    for _ in {1..120}; do
        if curl_with_auth "localhost:${WEAVIATE_PORT}/v1/nodes" | jq ".nodes[] | select(.name == \"${node}\" ) | select (.status == \"HEALTHY\" )" | grep -q $node; then
            echo_green "Node ${node} has joined the cluster"
            break
        fi

        echo_yellow "Node ${node} has not joined the cluster, trying again in 1s"
        sleep 1
    done
}

function is_auth_enabled() {
    env_auth_enabled=$(kubectl get sts weaviate -n weaviate -o jsonpath='{.spec.template.spec.containers[*].env[?(@.name=="AUTHENTICATION_APIKEY_ENABLED")].value}')
    if [[ "$env_auth_enabled" == "true" ]]; then
        echo "true"
    else
        # Check configmap as fallback
        config=$(kubectl get configmap -n weaviate weaviate-config -o jsonpath='{.data.conf\.yaml}')
        if [[ -n "$config" ]] && [[ $(echo "$config" | yq -r '.authentication.apikey.enabled') == "true" ]]; then
            echo "true"
        else
            echo "false"
        fi
    fi
}

function get_bearer_token() {
    # Check if auth is enabled via env var first (simpler case)

    # if AUTHENTICATION_APIKEY_ALLOWED_KEYS is set, use the first one
    env_bearer_tokens=$(kubectl get sts weaviate -n weaviate -o jsonpath='{.spec.template.spec.containers[*].env[?(@.name=="AUTHENTICATION_APIKEY_ALLOWED_KEYS")].value}')
    IFS=',' read -r bearer_token _ <<< "$env_bearer_tokens"
    if [[ -n "$bearer_token" ]]; then
        echo "$bearer_token"
        return
    fi


    # Check configmap as fallback
    if kubectl get configmap -n weaviate weaviate-config &>/dev/null; then
        config=$(kubectl get configmap -n weaviate weaviate-config -o jsonpath='{.data.conf\.yaml}')
        if [[ -n "$config" ]]; then
            bearer_token=$(echo "$config" | yq -r '.authentication.apikey.allowed_keys[0]')
            echo "$bearer_token"
            return
        fi
    fi

}

function wait_weaviate() {
    auth_enabled=$(is_auth_enabled)

    echo_green "Wait for Weaviate to be ready"
    for _ in {1..120}; do
        if curl_with_auth "localhost:${WEAVIATE_PORT}" "-o /dev/null"; then
            echo_green "Weaviate is ready"
            return
        fi

        echo_yellow "Weaviate is not ready, trying again in 1s"
        sleep 1
    done
    echo_red "Weaviate is not ready"
    exit 1
}

function is_node_healthy() {
    node=$1
    response=$(curl_with_auth "localhost:${WEAVIATE_PORT}/v1/nodes")
    if echo "$response" | jq ".nodes[] | select(.name == \"${node}\" ) | select (.status == \"HEALTHY\" )" | grep -q "$node"; then
        echo "true"
    else
        echo "false"
    fi
}

# Returns 0 if a process is LISTENing on the exact TCP port, 1 otherwise.
# The port is matched followed by a non-digit (or end of line) so that, e.g.,
# checking 2114 does not falsely match a listener on 21146.
function is_port_in_use() {
    local port=$1
    lsof -i -n -P | grep LISTEN | grep -qE ":${port}([^0-9]|\$)"
}

function verify_ports_available() {
    replicas=$1
    echo_green "Verifying ports are available for $replicas Weaviate nodes"

    # Check if default ports are available
    if is_port_in_use "$WEAVIATE_PORT"; then
        echo_red "Port $WEAVIATE_PORT is already in use by another process."
        exit 1
    fi
    if is_port_in_use "$WEAVIATE_GRPC_PORT"; then
        echo_red "Port $WEAVIATE_GRPC_PORT is already in use by another process."
        exit 1
    fi
    if is_port_in_use "$WEAVIATE_METRICS"; then
        echo_red "Port $WEAVIATE_METRICS is already in use by another process."
        exit 1
    fi
    if is_port_in_use "$PROFILER_PORT"; then
        echo_red "Port $PROFILER_PORT is already in use by another process."
        exit 1
    fi

    if [[ "$EXPOSE_PODS" == "true" ]]; then
        # Check if ports are available for each replica
        for i in $(seq 0 $((replicas-1))); do
            # Check Weaviate exposed port
            if is_port_in_use "$((WEAVIATE_PORT+i+1))"; then
                echo_red "Port $((WEAVIATE_PORT+i+1)) is already in use"
                exit 1
            fi
            # Check Weaviate grpc port
            if is_port_in_use "$((WEAVIATE_GRPC_PORT+i+1))"; then
                echo_red "Port $((WEAVIATE_GRPC_PORT+i+1)) is already in use"
                exit 1
            fi
            # Check metrics port
            if is_port_in_use "$((WEAVIATE_METRICS+i+1))"; then
                echo_red "Port $((WEAVIATE_METRICS+i+1)) is already in use"
                exit 1
            fi

            # Check profiler port
            if is_port_in_use "$((PROFILER_PORT+i+1))"; then
                echo_red "Port $((PROFILER_PORT+i+1)) is already in use"
                exit 1
            fi
        done
    fi

    echo_green "All required ports are available"
}

function wait_for_all_healthy_nodes() {
    replicas=$1
    echo_green "Wait for all Weaviate $replicas nodes in cluster"
    for _ in {1..120}; do
        healthy_nodes=0
        for i in $(seq 0 $((replicas-1))); do
            node="weaviate-$i"
            if [ "$(is_node_healthy "$node")" == "true" ]; then
                healthy_nodes=$((healthy_nodes+1))
            else
                echo_yellow "Weaviate node $node is not healthy"
            fi
        done

        if [ "$healthy_nodes" == "$replicas" ]; then
            echo_green "All Weaviate $replicas nodes in cluster are healthy"
            return
        fi

        echo_yellow "Not all Weaviate nodes in cluster are healthy, trying again in 2s"
        sleep 2
    done
    echo_red "Weaviate $replicas nodes in cluster are not healthy"
    exit 1
}

function is_statistics_synced_for_port() {
    port=$1
    nodes_count=$2
    label=${3:-}

    if curl_with_auth "localhost:${port}/v1/cluster/statistics" "-o /dev/null -w '%{http_code}'" | grep -q "200"; then
        statistics=$(curl_with_auth "localhost:${port}/v1/cluster/statistics")
        count=$(echo "$statistics" | jq '.statistics | length')
        synchronized=$(echo "$statistics" | jq '.synchronized')
        if [ "$count" == "$nodes_count" ] && [ "$synchronized" == "true" ]; then
            return 0
        fi
        if [ -n "$label" ]; then
            echo_yellow "$label reports count=$count synchronized=$synchronized"
        else
            echo_yellow "Weaviate $count nodes out of $nodes_count are synchronized: $synchronized..."
        fi
    else
        if [ -n "$label" ]; then
            echo_yellow "$label endpoint not ready on port ${port}"
        fi
    fi
    return 1
}


function log_raft_sync_debug_info() {
    nodes_count=$1

    echo_yellow "---------- Raft sync debug dump ----------"
    echo_yellow "[Service] /v1/cluster/statistics:"
    if curl_with_auth "localhost:${WEAVIATE_PORT}/v1/cluster/statistics" "-s -o /dev/null -w '%{http_code}'" | grep -q "200"; then
        curl_with_auth "localhost:${WEAVIATE_PORT}/v1/cluster/statistics" | jq '{synchronized: .synchronized, count: (.statistics | length)}' || true
    else
        echo_yellow "Service statistics endpoint not reachable"
    fi

    echo_yellow "[Service] /v1/nodes:"
    if curl_with_auth "localhost:${WEAVIATE_PORT}/v1/nodes" "-s -o /dev/null -w '%{http_code}'" | grep -q "200"; then
        curl_with_auth "localhost:${WEAVIATE_PORT}/v1/nodes" | jq '{nodes: [.nodes[] | {name: .name, status: .status}]}' || true
    else
        echo_yellow "Service nodes endpoint not reachable"
    fi

    echo_yellow "[K8s] Pods state (namespace weaviate):"
    kubectl get pods -n weaviate -o wide || true

    if [[ "$EXPOSE_PODS" == "true" ]]; then
        for i in $(seq 0 $((nodes_count-1))); do
            port=$((WEAVIATE_PORT+i+1))
            echo_yellow "[Node weaviate-$i] /v1/cluster/statistics on port ${port}:"
            # Best-effort: may fail if the node endpoint isn't up yet
            curl_with_auth "localhost:${port}/v1/cluster/statistics" | jq '{synchronized: .synchronized, count: (.statistics | length)}' 2>/dev/null || echo_yellow "weaviate-$i statistics unavailable"
        done
    fi
    echo_yellow "-----------------------------------------"
}


function wait_for_raft_sync() {
    nodes_count=$1
    timeout=$2

    # Convert timeout (e.g., "300s") to seconds
    timeout_seconds=0
    if [[ "$timeout" =~ ^([0-9]+)s$ ]]; then
        timeout_seconds="${BASH_REMATCH[1]}"
    elif [[ "$timeout" =~ ^([0-9]+)$ ]]; then
        timeout_seconds="${BASH_REMATCH[1]}"
    else
        # fallback: default to 300s if parsing fails
        timeout_seconds=300
    fi

    # Check if /v1/cluster/statistics is supported (older versions may not)
    if ! curl_with_auth "localhost:${WEAVIATE_PORT}/v1/cluster/statistics" "-o /dev/null -w '%{http_code}'" | grep -q "200"; then
        echo_yellow "Cluster statistics endpoint not available; skipping Raft sync verification"
        return
    fi

    start_time=$(date +%s)

    if [[ "$EXPOSE_PODS" == "true" ]]; then
        echo_green "Wait for Weaviate Raft schema to be in sync across $nodes_count nodes"
        while true; do
            synced_nodes=0
            skipped_nodes=0
            for i in $(seq 0 $((nodes_count-1))); do
                port=$((WEAVIATE_PORT+i+1))
                # Skip if no kubectl-relay forward is present on this port (either port is busy or forward never started)
                if ! lsof -i -n -P | grep LISTEN | grep kubectl-r | grep -q ":${port}"; then
                    if lsof -i -n -P | grep LISTEN | grep -q ":${port}"; then
                        echo_yellow "Skipping Node weaviate-$i Raft check: port ${port} in use by another process"
                    else
                        echo_yellow "Skipping Node weaviate-$i Raft check: no local forward on port ${port}"
                    fi
                    skipped_nodes=$((skipped_nodes+1))
                    continue
                fi
                if is_statistics_synced_for_port "$port" "$nodes_count" "Node weaviate-$i"; then
                    synced_nodes=$((synced_nodes+1))
                fi
            done
            expected_nodes=$((nodes_count - skipped_nodes))
            if [ "$synced_nodes" == "$expected_nodes" ]; then
                echo_green "Weaviate $synced_nodes nodes out of $expected_nodes are synchronized."
                echo_green "Weaviate Raft cluster is in sync"
                return
            fi
            now=$(date +%s)
            elapsed=$((now - start_time))
            if [ "$elapsed" -ge "$timeout_seconds" ]; then
                echo_red "Timeout reached ($timeout) - Weaviate Raft schema is not in sync across all nodes"
                log_raft_sync_debug_info "$nodes_count"
                exit 1
            fi
            echo_yellow "Synchronized nodes: $synced_nodes/$expected_nodes; skipped: $skipped_nodes; retrying in 2s"
            sleep 2
        done
    else
        # Fallback: service port check (may be load-balanced and less strict)
        echo_green "Wait for Weaviate Raft schema to be in sync (service)"
        while true; do
            if is_statistics_synced_for_port "$WEAVIATE_PORT" "$nodes_count"; then
                echo_green "Weaviate $nodes_count nodes are synchronized (reported via service)."
                echo_green "Weaviate Raft cluster is in sync"
                return
            fi
            now=$(date +%s)
            elapsed=$((now - start_time))
            if [ "$elapsed" -ge "$timeout_seconds" ]; then
                echo_red "Timeout reached ($timeout) - Weaviate Raft schema is not in sync"
                log_raft_sync_debug_info "$nodes_count"
                exit 1
            fi
            echo_yellow "Raft schema is out of sync, trying again to query Weaviate $nodes_count nodes cluster in 2s"
            sleep 2
        done
    fi
}

function port_forward_to_weaviate() {
    replicas=$1
    echo_green "Port-forwarding to Weaviate cluster"
    # Install kube-relay tool to perform port-forwarding
    # Check if kubectl-relay binary is available
    if ! command -v kubectl-relay &> /dev/null; then
        # Retrieve the operating system
        OS=$(uname -s)

        # Retrieve the processor architecture
        ARCH=$(uname -m)

        VERSION="v0.0.10"

        # Determine the download URL based on the OS and ARCH
        if [[ $OS == "Darwin" && $ARCH == "x86_64" ]]; then
            OS_ID="darwin"
            ARCH_ID="amd64"
        elif [[ $OS == "Darwin" && $ARCH == "arm64" ]]; then
            OS_ID="darwin"
            ARCH_ID="arm64"
        elif [[ $OS == "Linux" && $ARCH == "x86_64" ]]; then
            OS_ID="linux"
            ARCH_ID="amd64"
        elif [[ $OS == "Linux" && $ARCH == "aarch64" ]]; then
            OS_ID="linux"
            ARCH_ID="arm64"
        else
            echo_red "Unsupported operating system or architecture"
            exit 1
        fi

        KUBE_RELAY_FILENAME="kubectl-relay_${VERSION}_${OS_ID}-${ARCH_ID}.tar.gz"
        # Download the appropriate version
        curl -L "https://github.com/knight42/krelay/releases/download/${VERSION}/${KUBE_RELAY_FILENAME}" -o /tmp/${KUBE_RELAY_FILENAME}

        # Extract the downloaded file
        tar -xzf "/tmp/${KUBE_RELAY_FILENAME}" -C /tmp
    fi

    /tmp/kubectl-relay svc/weaviate -n weaviate ${WEAVIATE_PORT}:80  &> /tmp/weaviate_frwd.log &

    /tmp/kubectl-relay svc/weaviate-grpc -n weaviate ${WEAVIATE_GRPC_PORT}:50051  &> /tmp/weaviate_grpc_frwd.log &

    /tmp/kubectl-relay sts/weaviate -n weaviate ${WEAVIATE_METRICS}:2112 &> /tmp/weaviate_metrics_frwd.log &


    # Port-forward to keycloak if OIDC is enabled
    if [[ $OIDC == "true" ]]; then
        /tmp/kubectl-relay svc/keycloak -n oidc ${KEYCLOAK_PORT}:9090 &> /tmp/keycloak_frwd.log &
    fi

    # Port-forward to prometheus and grafana if observability is enabled
    if [[ $OBSERVABILITY == "true" ]]; then
        /tmp/kubectl-relay svc/prometheus-grafana -n monitoring ${GRAFANA_PORT}:80 &> /tmp/grafana_frwd.log &

        /tmp/kubectl-relay svc/prometheus-kube-prometheus-prometheus -n monitoring ${PROMETHEUS_PORT}:9090 &> /tmp/prometheus_frwd.log &
    fi
    if [[ $USAGE_S3 == "true" ]]; then
       /tmp/kubectl-relay svc/minio -n weaviate ${MINIO_PORT}:9000 &> /tmp/minio_frwd.log &
    fi
}

function port_forward_weaviate_pods() {

    if ! command -v /tmp/kubectl-relay &> /dev/null; then
        echo_red "kubectl-relay is not installed"
        exit 1
    fi

    # Reset skipped endpoints tracker for this invocation
    FORWARD_SKIPPED_ENDPOINTS=""

    # Helper: ensure kubectl-relay is listening on a local port for a given resource
    function ensure_krelay_forward() {
        local resource_type=$1     # svc|sts
        local resource_name=$2     # resource name
        local namespace=$3         # k8s namespace
        local local_port=$4        # local listen port
        local target_port=$5       # target port in cluster
        local log_file=$6          # log file

        # Already listening via kubectl-relay?
        if lsof -i -n -P | grep LISTEN | grep kubectl-r | grep -qE ":${local_port}([^0-9]|$)"; then
            return 0
        fi

        # If the port is used by something else, skip
        if is_port_in_use "$local_port"; then
            echo_yellow "Port ${local_port} is in use by a non-relay process; skipping"
            FORWARD_SKIPPED_ENDPOINTS="${FORWARD_SKIPPED_ENDPOINTS} ${resource_name}:${target_port}->${local_port}"
            return 1
        fi

        /tmp/kubectl-relay ${resource_type}/${resource_name} -n ${namespace} ${local_port}:${target_port} &> ${log_file} &

        # Wait briefly until port is listening, retrying a few times
        for _ in {1..10}; do
            if lsof -i -n -P | grep LISTEN | grep kubectl-r | grep -qE ":${local_port}([^0-9]|$)"; then
                return 0
            fi
            sleep 0.5
        done

        echo_yellow "kubectl-relay failed to listen on ${local_port} for ${resource_type}/${resource_name}. Log (tail):"
        tail -n 5 "${log_file}" 2>/dev/null || true
        return 1
    }

    # Create individual services for each pod
    for i in $(seq 0 $((REPLICAS-1))); do
        if ! kubectl get svc weaviate-$i -n weaviate &> /dev/null; then
            kubectl apply -n weaviate -f - <<EOF
apiVersion: v1
kind: Service
metadata:
  name: weaviate-$i
spec:
  selector:
    statefulset.kubernetes.io/pod-name: weaviate-$i
  ports:
  - name: http
    port: 8080
    targetPort: 8080
  - name: grpc
    port: 50051
    targetPort: 50051
  - name: metrics
    port: 2112
    targetPort: 2112
  - name: profiler
    port: 6060
    targetPort: 6060
EOF
        fi
    done

    # Forward through services instead of direct pod references
    for i in $(seq 0 $((REPLICAS-1))); do
        ensure_krelay_forward svc weaviate-$i weaviate $((WEAVIATE_PORT+i+1)) 8080 /tmp/weaviate_frwd_$i.log || true
        ensure_krelay_forward svc weaviate-$i weaviate $((WEAVIATE_GRPC_PORT+i+1)) 50051 /tmp/weaviate_grpc_frwd_$i.log || true
        ensure_krelay_forward svc weaviate-$i weaviate $((WEAVIATE_METRICS+i+1)) 2112 /tmp/weaviate_metrics_frwd_$i.log || true
        ensure_krelay_forward svc weaviate-$i weaviate $((PROFILER_PORT+i+1)) 6060 /tmp/weaviate_profiler_frwd_$i.log || true
    done
}

function validate_namespaces_config() {
    if [[ $NAMESPACES != "true" ]]; then
        if [[ $NAMESPACES_MAX_REPLICATION_FACTOR != "1" ]]; then
            echo_red "NAMESPACES_MAX_REPLICATION_FACTOR needs NAMESPACES=true"
            exit 1
        fi
        return 0
    fi
    if [[ $RBAC != "true" ]]; then
        echo_red "NAMESPACES=true needs RBAC=true: Weaviate refuses to start a namespaced cluster without RBAC"
        exit 1
    fi
    if [[ -z $WEAVIATE_LICENSE_KEY ]]; then
        echo_red "NAMESPACES=true needs WEAVIATE_LICENSE_KEY: Weaviate v1.40.0 and newer answer 403 on the namespace endpoints without a license key"
        exit 1
    fi
    if [[ ! $NAMESPACES_MAX_REPLICATION_FACTOR =~ ^[1-9][0-9]*$ ]]; then
        echo_red "NAMESPACES_MAX_REPLICATION_FACTOR must be an integer of 1 or more, got '$NAMESPACES_MAX_REPLICATION_FACTOR'"
        exit 1
    fi
    # TODO: drop this check once a released weaviate-helm chart has
    # namespaces.replicationMaximumFactor. Older charts ignore the value and render 1.
    if [[ $NAMESPACES_MAX_REPLICATION_FACTOR != "1" && -z $HELM_BRANCH ]]; then
        echo_red "NAMESPACES_MAX_REPLICATION_FACTOR above 1 needs HELM_BRANCH set to a weaviate-helm branch that has namespaces.replicationMaximumFactor"
        exit 1
    fi
}

# Fails when the deployed chart did not render the requested maximum factor.
# Charts without namespaces.replicationMaximumFactor ignore the value and render 1.
function verify_namespaces_replication_factor() {
    if [[ $NAMESPACES != "true" ]]; then
        return 0
    fi
    local rendered
    rendered=$(kubectl get sts weaviate -n weaviate -o jsonpath='{.spec.template.spec.containers[0].env[?(@.name=="REPLICATION_MAXIMUM_FACTOR")].value}')
    if [[ $rendered != "$NAMESPACES_MAX_REPLICATION_FACTOR" ]]; then
        echo_red "REPLICATION_MAXIMUM_FACTOR on the Weaviate StatefulSet is '$rendered', expected '$NAMESPACES_MAX_REPLICATION_FACTOR'. Set HELM_BRANCH to a weaviate-helm branch that has namespaces.replicationMaximumFactor"
        exit 1
    fi
}

function generate_helm_values() {
    local helm_values="--set image.tag=$WEAVIATE_VERSION \
                        --set replicas=$REPLICAS \
                        --set grpcService.enabled=true \
                        --set env.RAFT_BOOTSTRAP_TIMEOUT=3600 \
                        --set env.DISABLE_RECOVERY_ON_PANIC=true \
                        --set env.PROMETHEUS_MONITORING_ENABLED=true \
                        --set env.DISABLE_TELEMETRY=true"

    # Sync pod timezone with the host so time-sensitive operations (e.g. TTL) behave consistently.
    # The Weaviate image (Alpine) has no tzdata, so we mount zoneinfo from the Kind node via hostPath
    # and set TZ so the Go runtime picks up the correct timezone.
    local host_tz
    host_tz=$(detect_host_timezone)
    cat <<TZEOF > /tmp/weaviate-tz-values.yaml
env:
  TZ: "${host_tz}"
extraVolumes:
  - name: zoneinfo
    hostPath:
      path: /usr/share/zoneinfo
extraVolumeMounts:
  - name: zoneinfo
    mountPath: /usr/share/zoneinfo
    readOnly: true
TZEOF
    helm_values="${helm_values} -f /tmp/weaviate-tz-values.yaml"

    # Enterprise license: WEAVIATE_LICENSE_KEY holds the key itself or a path to a
    # license file on the runner. Injected through a temp values file rather than
    # --set so the key never appears in the echoed helm values.
    if [[ -n "${WEAVIATE_LICENSE_KEY:-}" ]]; then
        local license_key="$WEAVIATE_LICENSE_KEY"
        if [[ -f "$license_key" ]]; then
            license_key=$(cat "$license_key")
        fi
        cat <<LICEOF > /tmp/weaviate-license-values.yaml
env:
  LICENSE_KEY: "${license_key}"
LICEOF
        helm_values="${helm_values} -f /tmp/weaviate-license-values.yaml"
    fi

    # Declare MODULES_ARRAY variable
    declare -a MODULES_ARRAY

    # Check if MODULES variable is not empty
    if [[ -n "$MODULES" ]]; then
        # Splitting $MODULES by comma and iterating over each module
        IFS=',' read -ra MODULES_ARRAY <<< "$MODULES"
        for MODULE in "${MODULES_ARRAY[@]}"; do
            if [[ $MODULE == "text2vec-transformers-model2vec" ]]; then
                helm_values="${helm_values} --set modules.text2vec-transformers.enabled=\"true\""
                helm_values="${helm_values} --set modules.text2vec-transformers.repo=semitechnologies/model2vec-inference"
                helm_values="${helm_values} --set modules.text2vec-transformers.tag=minishlab-potion-multilingual-128M"
                continue
            fi
            # Add module string to helm_values
            helm_values="${helm_values} --set modules.${MODULE}.enabled=\"true\""
            if [[ $MODULE == "text2vec-transformers" ]]; then
                helm_values="${helm_values} --set modules.${MODULE}.tag=baai-bge-small-en-v1.5-onnx"
            fi
        done
    fi

    if [[ $ENABLE_BACKUP == "true" ]]; then
        helm_values="${helm_values} --set backups.s3.enabled=true --set backups.s3.envconfig.BACKUP_S3_ENDPOINT=minio:9000 --set backups.s3.envconfig.BACKUP_S3_USE_SSL=false --set backups.s3.secrets.AWS_ACCESS_KEY_ID=aws_access_key --set backups.s3.secrets.AWS_SECRET_ACCESS_KEY=aws_secret_key"
    fi

    if [[ $USAGE_S3 == "true" ]]; then
        # prefix only set with overrides to ensure the override is appropriately read by weaviate
        # Note: USAGE_S3_BUCKET must be set via usage.s3.envconfig (not env.*) to avoid a duplicate
        # env var: when usage.s3.enabled=true the chart already renders usage.s3.envconfig entries
        # as container env vars, and Kubernetes 1.35+ rejects duplicate env var names.
        helm_values="${helm_values} --set env.AWS_REGION=us-east-1 --set env.AWS_ENDPOINT=minio.weaviate.svc.cluster.local:9000 --set usage.s3.envconfig.USAGE_S3_BUCKET=weaviate-usage --set env.USAGE_SCRAPE_INTERVAL=10s --set usage.s3.enabled=true"
        helm_values="${helm_values} --set runtime_overrides.values.usage_scrape_interval=10s --set runtime_overrides.values.usage_s3_bucket=weaviate-usage --set runtime_overrides.values.usage_s3_prefix=billing"
    fi

    if [[ $S3_OFFLOAD == "true" ]]; then
        secrets="--set offload.s3.secrets.AWS_ACCESS_KEY_ID=aws_access_key --set offload.s3.secrets.AWS_SECRET_ACCESS_KEY=aws_secret_key"
        if [[ $ENABLE_BACKUP == "true" ]]; then
            # When backup is also enabled, backups.s3.secrets already causes the chart to mount
            # AWS_ACCESS_KEY_ID and AWS_SECRET_ACCESS_KEY from the backup-s3 Secret into the
            # container. Setting offload.s3.envSecrets for the same keys would produce a second
            # entry for each name, which Kubernetes 1.35+ rejects. The offload module reuses the
            # credentials already present in the container environment via the backup secret.
            secrets=""
        fi
        helm_values="${helm_values} --set offload.s3.enabled=true --set offload.s3.envconfig.OFFLOAD_S3_BUCKET_AUTO_CREATE=true --set offload.s3.envconfig.OFFLOAD_S3_ENDPOINT=http://minio:9000 ${secrets}"
    fi

    if [[ $COLLECTION_EXPORT == "true" ]]; then
        helm_values="${helm_values} --set collectionExport.enabled=true --set collectionExport.envconfig.EXPORT_DEFAULT_BUCKET=weaviate-export"
        if [[ $ENABLE_BACKUP != "true" ]]; then
            # Collection export uses the backup-s3 module as its S3 storage backend. When backup
            # is not already enabled, configure the backup-s3 module to point to MinIO so that
            # collection export can write to it.
            # Avoid setting backups.s3.secrets when offload is also active: the weaviate-helm
            # awsSecret.yaml guard fails if more than one feature provides AWS credential secrets.
            # When offload is active, its credentials are already in the container and the
            # backup-s3 module will pick them up without needing its own secret.
            backup_s3_secrets=""
            if [[ $S3_OFFLOAD != "true" ]]; then
                backup_s3_secrets="--set backups.s3.secrets.AWS_ACCESS_KEY_ID=aws_access_key --set backups.s3.secrets.AWS_SECRET_ACCESS_KEY=aws_secret_key"
            fi
            helm_values="${helm_values} --set backups.s3.enabled=true --set backups.s3.envconfig.BACKUP_S3_ENDPOINT=minio:9000 --set backups.s3.envconfig.BACKUP_S3_USE_SSL=false ${backup_s3_secrets}"
        fi
    fi

    if [[ $ENABLE_RUNTIME_OVERRIDES == "true" ]]; then
       helm_values="${helm_values} --set runtime_overrides.enabled=true --set runtime_overrides.load_interval=30s --set runtime_overrides.path=${RUNTIME_OVERRIDES_PATH}"
    fi

    if [[ $OBSERVABILITY == "true" ]]; then
        # Add extra metrics monitoring options
        helm_values="${helm_values} --set serviceMonitor.enabled=true \
                            --set env.PROMETHEUS_MONITORING_GROUP=true \
                            --set env.PROMETHEUS_MONITOR_CRITICAL_BUCKETS_ONLY=true"
    fi

    if [[ $EXPOSE_PODS == "true" ]]; then
        # Weaviate serves the pprof/debug endpoints with 404 unless
        # DEBUG_ENDPOINTS_ENABLED is set (disabled by default for security),
        # so enable them whenever the profiler ports are exposed.
        helm_values="${helm_values} --set env.DEBUG_ENDPOINTS_ENABLED=true"
    fi

    if [[ $DYNAMIC_USERS == "true" ]]; then
        helm_values="${helm_values} --set authentication.db_users.enabled=true"
    fi

    # RBAC configuration.
    # If RBAC is enabled, always enable RBAC in environment
    # also an AUTH_CONFIG can be provided to override the default authentication and authorization configuration.
    if [[ $RBAC == "true" ]]; then
        # Always enable RBAC in environment
        helm_values="${helm_values} --set authorization.rbac.enabled=true"


        if [[ $AUTH_CONFIG == "" ]]; then
            # Use default RBAC configuration
            helm_values="${helm_values} \
                --set authentication.anonymous_access.enabled=false \
                --set authentication.apikey.enabled=true \
                --set authentication.apikey.allowed_keys={admin-key} \
                --set authentication.apikey.users={admin-user} \
                --set authorization.rbac.root_users={admin-user} \
                --set authorization.admin_list.enabled=false"
        fi
    fi

    # OIDC configuration
    # If OIDC is enabled, enable OIDC in environment
    # also an AUTH_CONFIG can be provided to override the default authentication and authorization configuration.
    if [[ $OIDC == "true" ]]; then
        # Enable OIDC in environment
        helm_values="${helm_values} --set authentication.oidc.enabled=true"

        if [[ $AUTH_CONFIG == "" ]]; then
            # Use default OIDC configuration
            helm_values="${helm_values} \
                --set authentication.oidc.issuer=http://${KEYCLOAK_HOST}:9090/realms/weaviate \
                --set authentication.oidc.username_claim=email \
                --set authentication.oidc.groups_claim=groups \
                --set authentication.oidc.client_id=demo \
                --set authentication.oidc.skip_client_id_check=false"

            if [[ $NAMESPACES == "true" ]]; then
                local oidc_root_groups="${OIDC_ROOT_GROUPS:-}"

                helm_values="${helm_values} --set authentication.oidc.namespace_claim=weaviate_namespace \
                    --set authentication.oidc.global_principal_claim=weaviate_global_principal"

                if [[ -n "${OIDC_ROOT_USERS:-}" ]]; then
                    # admin-user stays a root user: the setup and upgrade health checks authenticate with admin-key.
                    local oidc_root_users="admin-user" extra_root_users root_user
                    IFS=',' read -ra extra_root_users <<< "$OIDC_ROOT_USERS"
                    for root_user in "${extra_root_users[@]}"; do
                        if [[ -n "$root_user" && "$root_user" != "admin-user" ]]; then
                            oidc_root_users="${oidc_root_users},${root_user}"
                        fi
                    done
                    helm_values="${helm_values} --set authorization.rbac.root_users={$oidc_root_users}"
                fi

                if [[ -n "$oidc_root_groups" ]]; then
                    helm_values="${helm_values} --set authorization.rbac.root_groups={$oidc_root_groups}"
                fi
            fi
        fi
    fi

    # Check if AUTH_CONFIG is provided
    if [[ $AUTH_CONFIG != "" ]]; then
        if [[ ! -f "$AUTH_CONFIG" ]]; then
            echo_red "Auth config file not found at $AUTH_CONFIG"
            exit 1
        fi

        # Pass the RBAC config file directly to helm
        helm_values="${helm_values} -f $AUTH_CONFIG"
    fi

    # Check if VALUES_INLINE variable is not empty
    if [ "$VALUES_INLINE" != "" ]; then
        helm_values="$helm_values $VALUES_INLINE"
    fi

    if [[ $MCP == "true" ]]; then
        helm_values="${helm_values} --set mcp.enabled=true"
        if [[ $MCP_WRITE_ACCESS == "true" ]]; then
            helm_values="${helm_values} --set mcp.writeAccessEnabled=true"
        fi
    fi

    if [[ $NAMESPACES == "true" ]]; then
        # Namespaced users are DB users, so DB user management is always on.
        helm_values="${helm_values} --set namespaces.enabled=true \
            --set namespaces.replicationMaximumFactor=${NAMESPACES_MAX_REPLICATION_FACTOR} \
            --set authentication.db_users.enabled=true"
    fi

    echo "$helm_values"
}

function setup_helm () {
    if [ $# -eq 0 ]; then
        HELM_BRANCH=""
    else
        HELM_BRANCH=$1
    fi

    echo_green "Adding Helm repositories with timeout settings"

    # Add prometheus-community repo with retry logic
    for i in {1..3}; do
        if helm repo add prometheus-community https://prometheus-community.github.io/helm-charts; then
            break
        else
            echo_yellow "Failed to add prometheus-community repo (attempt $i/3), retrying in 5s..."
            sleep 5
        fi
    done

    if [ -n "${HELM_BRANCH:-}" ]; then
        WEAVIATE_HELM_DIR="/tmp/weaviate-helm"
        # Delete $WEAVIATE_HELM_DIR if it already exists
        if [ -d "$WEAVIATE_HELM_DIR" ]; then
            rm -rf "$WEAVIATE_HELM_DIR"
        fi
        # Download weaviate-helm repository with branch
        git clone -b $HELM_BRANCH https://github.com/weaviate/weaviate-helm.git $WEAVIATE_HELM_DIR
        # Package Weaviate Helm chart
        helm package -d ${WEAVIATE_HELM_DIR} ${WEAVIATE_HELM_DIR}/weaviate
        TARGET=${WEAVIATE_HELM_DIR}/weaviate-*.tgz
    else
        # Add weaviate repo with retry logic
        for i in {1..3}; do
            if helm repo add weaviate https://weaviate.github.io/weaviate-helm; then
                break
            else
                echo_yellow "Failed to add weaviate repo (attempt $i/3), retrying in 5s..."
                sleep 5
            fi
        done

        # Update repos with retry logic and timeout
        echo_green "Updating Helm repositories (timeout: $HELM_REPO_UPDATE_TIMEOUT)"
        for i in {1..3}; do
            if run_with_timeout $HELM_REPO_UPDATE_TIMEOUT helm repo update; then
                break
            else
                echo_yellow "Failed to update repos (attempt $i/3), retrying in 10s..."
                sleep 10
            fi
        done
        TARGET="weaviate/weaviate"
    fi

}

function setup_monitoring () {

    echo_green "Setting up monitoring"

    echo_green "*** Metrics API ***"
    # Start up metrics api
    kubectl apply -f "$(dirname "$0")/manifests/metrics-server.yaml"

    # Create monitoring namespace
    kubectl create namespace monitoring

    echo_green "*** Prometheus Stack ***"
    # Install kube-prometheus-stack with timeout
    helm install prometheus prometheus-community/kube-prometheus-stack --namespace monitoring \
      --timeout $HELM_TIMEOUT \
      -f "$(dirname "$0")/helm/kube-prometheus-stack.yaml"

    echo_green "*** Grafana Renderer ***"
    # Deploy grafana-renderer
    #https://grafana.com/grafana/plugins/grafana-image-renderer/
    kubectl apply -f "$(dirname "$0")/manifests/grafana-renderer.yaml"

    echo_green "*** Load Grafana Dashboards ***"
    for file in $(dirname "$0")/manifests/grafana-dashboards/*.yaml
    do
        kubectl apply -f $file
    done
}

function wait_for_monitoring () {

    # Wait for prometheus-grafana deploymnet to be ready
    kubectl wait --for=condition=available deployment/prometheus-grafana -n monitoring --timeout=120s
    echo_green "Prometheus Grafana is ready"

    kubectl wait pod -n monitoring -l app=grafana-renderer --for=condition=Ready --timeout=240s
    echo_green "Grafana Renderer is ready"
}

function setup_dash0 () {

    echo_green "Setting up Dash0 monitoring"

    # Validate required DASH0_TOKEN
    if [[ -z "$DASH0_TOKEN" ]]; then
        echo_red "DASH0_TOKEN environment variable is required when DASH0=true"
        echo_red "Please set DASH0_TOKEN with your Dash0 authorization token"
        exit 1
    fi

    kubectl create namespace dash0-system

    echo_green "*** Dash0 Authorization Secret ***"
    # Create Dash0 authorization secret
    kubectl create secret generic \
      dash0-authorization-secret \
        --namespace dash0-system \
          --from-literal=token="$DASH0_TOKEN"


    echo_green "*** Dash0 Operator ***"
    # Add Dash0 operator helm repo with retry logic
    for i in {1..3}; do
        if helm repo add dash0-operator https://dash0hq.github.io/dash0-operator; then
            break
        else
            echo_yellow "Failed to add dash0-operator repo (attempt $i/3), retrying in 5s..."
            sleep 5
        fi
    done

    # Update dash0-operator repo with timeout
    for i in {1..3}; do
        if run_with_timeout $HELM_REPO_UPDATE_TIMEOUT helm repo update dash0-operator; then
            break
        else
            echo_yellow "Failed to update dash0-operator repo (attempt $i/3), retrying in 10s..."
            sleep 10
        fi
    done

    # Install Dash0 operator with timeout
    helm install \
      --wait \
      --timeout $HELM_TIMEOUT \
      --namespace dash0-system \
      --version 0.92.1 \
      --create-namespace \
      --set operator.dash0Export.enabled=true \
      --set operator.dash0Export.endpoint="$DASH0_ENDPOINT" \
      --set operator.dash0Export.apiEndpoint="$DASH0_API_ENDPOINT" \
      --set operator.dash0Export.secretRef.name=dash0-authorization-secret \
      --set operator.dash0Export.secretRef.key=token \
      --set operator.clusterName="$CLUSTER_NAME" \
      dash0-operator \
      dash0-operator/dash0-operator

    echo_green "*** Dash0 Monitoring Configuration ***"
    # Create temporary file with substituted cluster name
    temp_dash0_config="/tmp/dash0-monitoring-${CLUSTER_NAME}.yaml"
    sed "s/ar-performance-001/${CLUSTER_NAME}/g" "$(dirname "$0")/dash0/dash0-monitoring.yaml" > "$temp_dash0_config"

    # Apply Dash0 monitoring configuration
    kubectl apply -f "$temp_dash0_config"

    # Clean up temporary file
    rm -f "$temp_dash0_config"
}

function wait_for_dash0 () {

    # Wait for dash0-operator deployment to be ready
    kubectl wait --for=condition=available deployment/dash0-operator-controller -n dash0-system --timeout=120s
    echo_green "Dash0 operator is ready"

    # Wait for Dash0Monitoring resource to be applied
    kubectl wait --for=condition=Available dash0monitoring/weaviate-dash0-monitoring -n weaviate --timeout=120s
    echo_green "Dash0 monitoring is ready"
}

function startup_keycloak() {
    echo_green "Starting up Keycloak"

    # Create oidc namespace
    kubectl create namespace oidc

    # Create keycloak realm configmap
    kubectl create configmap keycloak-realm -n oidc --from-file=weaviate-realm.json="$(dirname "$0")/manifests/keycloak-weaviate-realm.json"

    # Deploy keycloak
    kubectl apply -f "$(dirname "$0")/manifests/keycloak.yaml"

    # Check if the keycloak host is already in /etc/hosts
    if ! grep -q "${KEYCLOAK_HOST}" /etc/hosts; then
        # Add keycloak host to /etc/hosts if the current user has sudo privileges
        if sudo -n true 2>/dev/null; then
            echo_green "Adding keycloak host to /etc/hosts [Requires sudo]"
            sudo sh -c "echo '127.0.0.1 ${KEYCLOAK_HOST}' >> /etc/hosts"
        else
            echo_red "Current user does not have sudo privileges. Please add the keycloak host to /etc/hosts manually."
            echo_red "You can add the following line to /etc/hosts:"
            echo_red "127.0.0.1 ${KEYCLOAK_HOST}"
        fi
    fi
}

function wait_for_keycloak() {
    kubectl wait --for=condition=available deployment/keycloak -n oidc --timeout=120s
    echo_green "Keycloak is ready"
}

# Prints the default for WEAVIATE_IMAGE_REGISTRY: the registry and repo that has the
# WEAVIATE_VERSION tag.
#
#   1.41.0               cr.weaviate.io/semitechnologies/weaviate (the chart default)
#   1.42.0-dev-61bce21   docker.io/semitechnologies/weaviate-dev
#
# Releases are in semitechnologies/weaviate, branch and PR images in weaviate-dev, which
# cr.weaviate.io does not serve. Branch and PR images from before weaviate-dev existed are
# only in the release repo, so a tag that weaviate-dev does not have falls back to it.
function default_weaviate_image_registry() {
    local release_repo="cr.weaviate.io/semitechnologies/weaviate"
    local tag="${WEAVIATE_VERSION:-}"
    local release_tag='^(latest|[0-9]+\.[0-9]+\.[0-9]+(-(alpha|beta|rc)\.?[0-9]+)?)$'
    if [[ -z "$tag" || "$tag" =~ $release_tag ]]; then
        echo "$release_repo"
        return 0
    fi
    local url="https://hub.docker.com/v2/repositories/semitechnologies/weaviate-dev/tags/${tag}"
    local status
    status=$(curl -s -o /dev/null -w '%{http_code}' --retry 5 --retry-delay 2 --retry-all-errors --max-time 20 "$url") || true
    case "$status" in
        200) echo "docker.io/semitechnologies/weaviate-dev" ;;
        404) echo "$release_repo" ;;
        *)
            # A guess could deploy the wrong image, or fail later with an unrelated pull error.
            echo "Cannot tell which repo has Weaviate ${tag}: HTTP ${status} from ${url}. Set WEAVIATE_IMAGE_REGISTRY to skip the lookup." >&2
            return 1
            ;;
    esac
}

# Splits WEAVIATE_IMAGE_REGISTRY into the chart's image.registry and image.repo, printed
# as "<registry> <repo>".
function weaviate_image_registry_and_repo() {
    local registry="${WEAVIATE_IMAGE_REGISTRY%%/*}"
    local repo="${WEAVIATE_IMAGE_REGISTRY#*/}"
    # A dotted host, host:port, or localhost denotes an explicit registry.
    if [[ "$WEAVIATE_IMAGE_REGISTRY" != */* || ( "$registry" != *.* && "$registry" != *:* && "$registry" != "localhost" ) ]]; then
        registry="docker.io"
        repo="$WEAVIATE_IMAGE_REGISTRY"
    fi
    echo "$registry $repo"
}

# Prints the Helm flags that make the chart pull the image from WEAVIATE_IMAGE_REGISTRY.
# For a WEAVIATE_IMAGE_REGISTRY the caller set: --set wins over values-override.yaml.
function weaviate_image_helm_values() {
    local registry repo
    read -r registry repo <<< "$(weaviate_image_registry_and_repo)"
    echo "--set image.registry=${registry} --set image.repo=${repo}"
}

# Writes WEAVIATE_IMAGE_REGISTRY to a Helm values file and prints the -f flag for it.
# For a WEAVIATE_IMAGE_REGISTRY found from the tag: passed before values-override.yaml,
# it is only a default, so an image.registry or image.repo in values-override.yaml or
# VALUES_INLINE (a private mirror, for example) still wins. A --set would override both.
function weaviate_image_helm_defaults_file() {
    local file="/tmp/weaviate-image-defaults.yaml"
    local registry repo
    read -r registry repo <<< "$(weaviate_image_registry_and_repo)"
    printf 'image:\n  registry: "%s"\n  repo: "%s"\n' "$registry" "$repo" > "$file"
    echo "-f $file"
}

# Function to check if an image exists locally, and if not, pull it
function check_and_pull_image() {
    local image=$1
    if ! docker image inspect "$image" > /dev/null 2>&1; then
        echo "Image $image not found locally. Pulling..."
        docker pull "$image"
    else
        echo "Image $image is already present locally."
    fi
}

# Function to upload local images to the local k8s cluster
function use_local_images() {

    WEAVIATE_IMAGES=(
                "${WEAVIATE_IMAGE_PREFIX}/weaviate:${WEAVIATE_VERSION}"
                "alpine:3.20"
    )
    if [[ $MODULES != "" ]]; then
        # Splitting $MODULES by comma and iterating over each module
        IFS=',' read -ra MODULES_ARRAY <<< "$MODULES"
        for MODULE in "${MODULES_ARRAY[@]}"; do
            # Add module images to WEAVIATE_IMAGES array
            case "$MODULE" in
                "text2vec-transformers")
                    WEAVIATE_IMAGES+=(
                        "semitechnologies/transformers-inference:baai-bge-small-en-v1.5-onnx"
                    )
                    ;;
                "text2vec-contextionary")
                    WEAVIATE_IMAGES+=(
                        "semitechnologies/contextionary:en0.16.0-v1.2.1"
                    )
                    ;;
                "text2vec-model2vec")
                    WEAVIATE_IMAGES+=(
                        "semitechnologies/model2vec-inference:minishlab-potion-retrieval-32M"
                    )
                    ;;
                "text2vec-transformers-model2vec")
                    WEAVIATE_IMAGES+=(
                        "semitechnologies/model2vec-inference:minishlab-potion-multilingual-128M"
                    )
                    ;;
                # Add more cases as needed for other modules
                *)
                    echo "Unknown module: $MODULE. No additional images will be used."
                    ;;
            esac
        done
    fi
    if [[ $need_minio == "true" ]]; then
       WEAVIATE_IMAGES+=(
            "cgr.dev/chainguard/minio:latest"
       )
    fi
    if [ "$OBSERVABILITY" == "true" ]; then
        WEAVIATE_IMAGES+=(
            "grafana/grafana-image-renderer:latest"
        )
    fi
    echo_green "Uploading local images to the cluster"
    for image in "${WEAVIATE_IMAGES[@]}"; do
        check_and_pull_image $image
        kind load docker-image $image --name weaviate-k8s
    done
}

# Stream Weaviate pod state transitions into /tmp/weaviate_pod_states.log
function start_weaviate_pod_state_logger() {
    # Ensure only one logger is running
    if pgrep -f "kubectl get pods -n weaviate -w" >/dev/null 2>&1; then
        echo_yellow "Pod state logger already running; skipping"
        return
    fi

    echo_green "Starting Weaviate pod state logger -> /tmp/weaviate_pod_states.log"
    {
        echo "# $(date) - Starting Weaviate pod state logger";
        kubectl get pods -n weaviate -w --no-headers=true 2>/dev/null | while read -r name ready phase rest; do
            printf "%-44s %-16s %s\n" "$name" "$phase" "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
        done
    } >> /tmp/weaviate_pod_states.log 2>&1 &
}

# Stop the Weaviate pod state logger if running
function stop_weaviate_pod_state_logger() {
    # kill the kubectl watcher and the surrounding while if present
    pkill -f "kubectl get pods -n weaviate -w" >/dev/null 2>&1 || true
}
