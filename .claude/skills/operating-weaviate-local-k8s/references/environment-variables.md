# Environment Variables Reference

Complete reference for all environment variables supported by weaviate-local-k8s.

## Required

| Variable | Description |
|----------|-------------|
| `WEAVIATE_VERSION` | Weaviate version to deploy (e.g., `"1.28.0"`, `"latest"`) |

## Cluster Topology

| Variable | Default | Description |
|----------|---------|-------------|
| `WORKERS` | `""` (empty) | Kind worker nodes. Empty/0 = control-plane only |
| `REPLICAS` | `1` | Weaviate pod replicas. Must be <= total nodes |
| `CLUSTER_NAME` | `"weaviate-local-cluster"` | Kind cluster name, used for Dash0 identification |

Rule: `WORKERS >= REPLICAS - 1` (control-plane counts as a node).

## Network Ports

### Configurable

| Variable | Default | Description |
|----------|---------|-------------|
| `WEAVIATE_PORT` | `8080` | HTTP REST API |
| `WEAVIATE_GRPC_PORT` | `50051` | gRPC API |
| `WEAVIATE_METRICS` | `2112` | Prometheus metrics endpoint |
| `PROFILER_PORT` | `6060` | Go pprof profiler |
| `MINIO_PORT` | `9000` | MinIO S3 API (when backup/offload enabled) |

### Fixed (not configurable)

| Port | Service |
|------|---------|
| `9091` | Prometheus |
| `3000` | Grafana |
| `9090` | Keycloak (OIDC) |

### Per-Pod Ports (when EXPOSE_PODS=true)

Pod N gets: HTTP=`WEAVIATE_PORT+(N+1)`, gRPC=`WEAVIATE_GRPC_PORT+(N+1)`, Metrics=`WEAVIATE_METRICS+(N+1)`, Profiler=`PROFILER_PORT+(N+1)`.

`EXPOSE_PODS=true` also sets `DEBUG_ENDPOINTS_ENABLED=true` on the Weaviate pods automatically — Weaviate gates the pprof/debug endpoints behind that env var (404 otherwise), so no manual override is needed to profile.

## Helm Configuration

| Variable | Default | Description |
|----------|---------|-------------|
| `HELM_TIMEOUT` | `"10m"` | Timeout for helm install/upgrade |
| `HELM_REPO_UPDATE_TIMEOUT` | `"5m"` | Timeout for helm repo update |
| `HELM_BRANCH` | `""` | Specific weaviate-helm branch. Empty = released chart |
| `VALUES_INLINE` | `""` | Additional `--set` flags appended last |

## Feature Flags

All are string `"true"` / `"false"`.

| Variable | Default | Description | Dependencies |
|----------|---------|-------------|--------------|
| `OBSERVABILITY` | `"true"` | Prometheus + Grafana stack | |
| `EXPOSE_PODS` | `"true"` | Per-pod port forwarding | |
| `ENABLE_BACKUP` | `"false"` | S3 backup via MinIO | Deploys MinIO |
| `COLLECTION_EXPORT` | `"false"` | Collection export to S3/MinIO (`collectionExport` Helm feature) | Deploys MinIO; auto-configures backup-s3 module if `ENABLE_BACKUP=false` |
| `S3_OFFLOAD` | `"false"` | Tenant offloading to S3 | Deploys MinIO |
| `USAGE_S3` | `"false"` | Usage metrics in S3 | Requires `ENABLE_RUNTIME_OVERRIDES=true` |
| `ENABLE_RUNTIME_OVERRIDES` | `"false"` | Dynamic config reloading (30s interval) | |
| `RBAC` | `"false"` | Role-Based Access Control | Default: admin-user/admin-key |
| `OIDC` | `"false"` | OpenID Connect via Keycloak | Deploys Keycloak |
| `DYNAMIC_USERS` | `"false"` | Runtime user management | |
| `DASH0` | `"false"` | Dash0 observability platform | Requires `DASH0_TOKEN` |
| `DEBUG` | `"false"` | Enables `set -x` in scripts | |
| `MCP_ENABLED` | `"false"` | Enable MCP server (accessible via `/v1/mcp`) | |
| `MCP_WRITE_ACCESS_ENABLED` | `"false"` | Enable MCP write access (object upsert) | Requires `MCP_ENABLED=true` |
| `NAMESPACES` | `"false"` | Enable namespaces (virtual clusters). Sets `NAMESPACES_ENABLED=true` and `DISABLE_GRAPHQL=true` on the Weaviate container. Combined with `OIDC=true`, also wires `authentication.oidc.namespace_claim=weaviate_namespace` and `authentication.oidc.global_principal_claim=weaviate_global_principal` (required by Weaviate when both features are on). Also enables DB users (`authentication.db_users.enabled=true`), because namespaced users are DB users | Requires `RBAC=true` and `WEAVIATE_LICENSE_KEY`. GraphQL is incompatible with namespaces |
| `NAMESPACES_MAX_REPLICATION_FACTOR` | `1` | Passed to the chart as `namespaces.replicationMaximumFactor` and rendered as `REPLICATION_MAXIMUM_FACTOR`. Caps the replication factor of a collection. Also the number of home nodes of a namespace created without `home_nodes` (at most the number of storage nodes). Weaviate v1.41.0 and older refuse to start a namespaced cluster unless it is 1 | Requires `NAMESPACES=true`. Above 1 requires `HELM_BRANCH` and a Weaviate build that contains weaviate/weaviate#13957 |
| `DELETE_STS` | `"false"` | Delete StatefulSet on upgrade (destructive) | |

## Images and Modules

| Variable | Default | Description |
|----------|---------|-------------|
| `WEAVIATE_IMAGE_PREFIX` | `"semitechnologies"` | Docker registry prefix |
| `WEAVIATE_IMAGE_REGISTRY` | found from the tag | Registry and repo that has `WEAVIATE_VERSION`: `cr.weaviate.io/semitechnologies/weaviate` for a release, `docker.io/semitechnologies/weaviate-dev` for a branch or PR image. The image found from the tag is only a default: an `image.registry` or `image.repo` in `values-override.yaml` (the action's `values-override` input) or `VALUES_INLINE` wins. A `WEAVIATE_IMAGE_REGISTRY` you set wins over `values-override.yaml`. |
| `MODULES` | `""` | Comma-separated module list |
| `DOCKER_CONFIG` | `""` | Docker config file for pull secrets (absolute path, no `~`) |

## Authentication

| Variable | Default | Description |
|----------|---------|-------------|
| `AUTH_CONFIG` | `""` | Path to YAML auth config file. Overrides default RBAC/OIDC settings |

## Dash0

| Variable | Default | Description |
|----------|---------|-------------|
| `DASH0_TOKEN` | `""` | Authorization token (required when `DASH0=true`) |
| `DASH0_ENDPOINT` | `"ingress.eu-west-1.aws.dash0.com:4317"` | Export endpoint |
| `DASH0_API_ENDPOINT` | `"api.eu-west-1.aws.dash0.com"` | API endpoint |

## Runtime Overrides

| Variable | Default | Description |
|----------|---------|-------------|
| `RUNTIME_OVERRIDES_PATH` | `"/config/overrides.yaml"` | Container-internal path for overrides ConfigMap |

## Dependency Rules

1. `USAGE_S3=true` requires `ENABLE_RUNTIME_OVERRIDES=true`
2. `DASH0=true` requires `DASH0_TOKEN`
3. `AUTH_CONFIG` file must exist at path
4. `DOCKER_CONFIG` must be absolute path (no `~` expansion)
5. Any of `ENABLE_BACKUP`, `S3_OFFLOAD`, `USAGE_S3` being `true` triggers MinIO deployment
6. `rbac` and `admin_list` are mutually exclusive in Helm auth config
7. `MCP_WRITE_ACCESS_ENABLED=true` requires `MCP_ENABLED=true`
8. `NAMESPACES=true` automatically disables GraphQL (`DISABLE_GRAPHQL=true`) — this is enforced by Weaviate at startup
9. `NAMESPACES=true` + `OIDC=true` requires both `namespace_claim` and `global_principal_claim` to be set (mandatory per Weaviate startup invariant). helpers.sh sets them automatically only when `AUTH_CONFIG` is not provided; with custom `AUTH_CONFIG`, you must set `authentication.oidc.namespace_claim` and `authentication.oidc.global_principal_claim` yourself (or adjust helpers.sh accordingly)
10. `NAMESPACES=true` requires `RBAC=true`. Setup and upgrade fail before touching the cluster otherwise
11. `NAMESPACES=true` requires `WEAVIATE_LICENSE_KEY`. Weaviate v1.40.0 and newer answer 403 on the namespace endpoints without a license. Setup and upgrade fail before touching the cluster otherwise
12. `NAMESPACES_MAX_REPLICATION_FACTOR` must be an integer of 1 or more. A value other than 1 requires `NAMESPACES=true`
13. `NAMESPACES_MAX_REPLICATION_FACTOR` above 1 requires `HELM_BRANCH` pointing at a weaviate-helm branch that has `namespaces.replicationMaximumFactor` (today `main`). Released charts (17.9.1 and older) ignore the value and render 1. After deploying, local-k8s reads `REPLICATION_MAXIMUM_FACTOR` from the StatefulSet and fails if it differs from the requested value
14. `NAMESPACES_MAX_REPLICATION_FACTOR` above 1 requires a Weaviate build that contains weaviate/weaviate#13957. On 2026-12-03 no release has it. Only `stable/v1.41` preview images and `main` do
15. `NAMESPACES=true` requires static API-key user names without `:`. Weaviate builds after v1.40.8 and after v1.41.0 refuse to start otherwise
