## Weaviate Local K8s Action

### Description
This GitHub composite action allows you to deploy Weaviate to a local Kubernetes cluster.

### Inputs
- **operation**: The operation to perform. Possible values: setup | upgrade | clean. (Optional, default: 'setup')
- **weaviate-port**: The port number for Weaviate API. Weaviate's load balancer will be exposed on it. (Optional, default: '8080')
- **weaviate-grpc-port**: The gRPC port number for Weaviate. (Optional, default: '50051')
- **workers**: The number of workers in the Kind Kubernetes cluster. (Optional, default: '3')
- **replicas**: The number of replicas for Weaviate. (Optional, default: '3')
- **weaviate-version**: The version of Weaviate to deploy. (Optional, default: 'latest')
- **helm-branch**: The branch of the Helm chart repository to use. If not specified, then the latest published Helm chart for weaviate/weaviate will used. (Optional, default: '')
- **modules**: Comma-separated list of Weaviate modules to enable. See the [official modules documentation](https://weaviate.io/developers/weaviate/modules) for available options.

  **Custom modules supported:**
  - `text2vec-transformers-model2vec`: Uses a static model2vec image to deploy a transformers model. This option provides faster performance but lower embedding quality compared to standard transformers modules.
- **delete-sts**: Allows deleting the Weaviate statefulset before perfoming an upgrade operation. Required for the upgrade from non-RAFT (pre-1.25) to RAFT (1.25)
- **enable-backup**: When set to true it configures Weaviate to support S3 backups using MinIO. Refer to the [backup and restore](https://weaviate.io/developers/weaviate/configuration/backups#) documentation for more information.
- **weaviate-license-key**: Enterprise license key, or a path to a license file on the runner; injected into the Weaviate pods as the `LICENSE_KEY` environment variable. Empty (the default) disables it.
- **s3-offload**: When set to true it configures Weaviate to support S3 tenant offloading using MinIO. This functionality is only supported in Weaviate 1.26
- **usage-s3**: When set to true it configures Weaviate to support S3 collecting usage metrics in s3 with minio. Only supported in version 1.32 and greater. `enable-runtime-overrides` must also be enabled for this setting to work.
- **enable-runtime-overrides**: Enables runtime configuration for Weaviate.
- **dash0**: When set to true it enables Dash0 monitoring and observability. Requires `dash0-token` to be provided.
- **cluster-name**: Cluster identifier for Dash0 monitoring (optional, defaults to 'weaviate-local-cluster')
- **dash0-token**: Dash0 authorization token (required when dash0=true)
- **dash0-endpoint**: Dash0 export endpoint (optional, defaults to '')
- **dash0-api-endpoint**: Dash0 API endpoint (optional, defaults to '')
- **helm-timeout**: Timeout for Helm operations (optional, defaults to '10m')
- **helm-repo-update-timeout**: Timeout for Helm repository updates (optional, defaults to '5m')
- **expose-pods**: Allows accessing each of the weaviate pods port numbers: http, grpc, metrics and profiler (default: true). The port number will start on weaviate-port (default: 8080) +1. This way, weaviate-0 is exposed on 8081, weaviate-1 in 8082, weaviate-2 in 8083, etc... The same applies for the gRPC port, so weaviate-0 is exposed on 50052, weaviate-1 in 50053, weaviate-2 in 50054, etc... Similar for metrics, so weaviate-0 is exposed on 2113, weaviate-1 in 2114, weaviate-2 in 2115, etc... and for profiler, so weaviate-0 is exposed on 6061, weaviate-1 in 6062, weaviate-2 in 6063, etc... When enabled, `DEBUG_ENDPOINTS_ENABLED=true` is passed to Weaviate so the pprof/debug endpoints (disabled by default for security) actually respond on the profiler ports.
- **values-override**: Override values for the Helm chart in YAML string. (Optional, default: '')
- **rbac**: When set to true it will create an admin user with admin role and the API key be `admin-key`. (Optional, default: 'false')
- **oidc**: When set to true it will enable OIDC authentication. This will start a keycloak instance and configure it to authenticate with Weaviate. (Optional, default: 'false')
- **dynamic-users**: When set to true it will enable dynamic user management. Allowing the creation, deletion, activation, deactivation and key rotation of users. (Optional, default: 'false')
- **auth-config**: File location containing the RBAC configuration in YAML format. (Optional, default: '')
- **namespaces**: When set to true it enables Weaviate namespaces (virtual clusters). GraphQL is disabled. Requires `rbac` set to true and `weaviate-license-key`. (Optional, default: 'false')
- **namespaces-max-replication-factor**: Maximum replication factor of a collection in a namespaced cluster. Rendered as `REPLICATION_MAXIMUM_FACTOR`. Weaviate v1.41.0 and older only start with 1. A value above 1 requires `helm-branch` pointing at a weaviate-helm branch that has `namespaces.replicationMaximumFactor`. (Optional, default: '1')
- **debug**: When set to true it will run the script in debug mode (set -x). (Optional, default: 'false')

### Usage
To use this action in your GitHub Actions workflow, you can add the following step:

```yaml
- name: Deploy Weaviate to local Kubernetes
  uses: weaviate/weaviate-local-k8s@v2
  with:
    weaviate-port: '8080'
    weaviate-grpc-port: '50051'
    workers: '3'
    replicas: '3'
    weaviate-version: 'latest'
    modules: 'text2vec-contextionary'
    values-override: |
      resources:
        requests:
          cpu: '100m'
          memory: '100Mi'
        limits:
          cpu: '100m'
          memory: '100Mi'
      storage:
        size: 50Gi
      env:
        ASYNC_INDEXING: true
        PERSISTENCE_LSM_ACCESS_STRATEGY: 'mmap'
        DISABLE_TELEMETRY: 'true'
      backups:
        s3:
          enabled: true
          envconfig:
            BACKUP_S3_ENDPOINT: 'backup-s3:9000'
            BACKUP_S3_BUCKET: 'weaviate-backups'
            BACKUP_S3_USE_SSL: 'false'

# Example with Dash0 monitoring enabled
- name: Deploy Weaviate with Dash0 monitoring
  uses: weaviate/weaviate-local-k8s@v2
  with:
    weaviate-version: '1.28.0'
    replicas: '3'
    dash0: 'true'
    cluster-name: 'ci-cluster'
    dash0-token: ${{ secrets.DASH0_TOKEN }}
    observability: 'true'  # Can combine with traditional monitoring

# Example with custom Dash0 endpoints and increased timeouts
- name: Deploy Weaviate with custom Dash0 configuration
  uses: weaviate/weaviate-local-k8s@v2
  with:
    weaviate-version: '1.28.0'
    dash0: 'true'
    cluster-name: 'production-cluster'
    dash0-token: ${{ secrets.DASH0_TOKEN }}
    dash0-endpoint: 'custom.dash0.com:4317'
    dash0-api-endpoint: 'api.custom.dash0.com'
    helm-timeout: '20m'
    helm-repo-update-timeout: '10m'
```

### Local Execution

You can also execute the local-k8s.sh script locally. Ensure you have the required dependencies installed:

    kind
    helm
    kubectl
    curl
    nohup

Then, you can execute the script with the desired option:

```bash
#Setup Weaviate instance with RBAC enabled (default admin user only)
WEAVIATE_VERSION="1.28.0" RBAC=true REPLICAS=3 ./local-k8s.sh setup

# Setup Weaviate on local Kubernetes
WEAVIATE_VERSION="1.24.4" REPLICAS=3 ./local-k8s.sh setup

# Setup using Docker images locally from your laptop
WORKERS=2 WEAVIATE_VERSION="1.24.8" REPLICAS=3 ./local-k8s.sh setup --local-images

# Upgrade Weaviate to RAFT configuration
WEAVIATE_VERSION="1.25.0" HELM_BRANCH="raft-configuration" EXPOSE_PODS=false REPLICAS=3 ./local-k8s.sh upgrade

# Use custome image prefix. e.g: kavirajk/weaviate:1.30.0-dev-a443b9c3af.
WEAVIATE_IMAGE_PREFIX=kavirajk WEAVIATE_VERSION="1.30.0-dev-a443b9c3af" REPLICAS=3 ./local-k8s.sh setup

# Setup with Dash0 monitoring enabled
WEAVIATE_VERSION="1.28.0" DASH0=true CLUSTER_NAME="my-cluster" DASH0_TOKEN="your-dash0-token" REPLICAS=3 ./local-k8s.sh setup

# Setup with increased timeouts for slow networks
WEAVIATE_VERSION="1.28.0" HELM_TIMEOUT="20m" HELM_REPO_UPDATE_TIMEOUT="10m" REPLICAS=3 ./local-k8s.sh setup

# Clean up the local Kubernetes cluster
./local-k8s.sh clean

```

The environment variables that can be passed are:
- **WEAVIATE_PORT**
- **WEAVIATE_GRPC_PORT**
- **WEAVIATE_VERSION**
- **WEAVIATE_IMAGE_REGISTRY**: the registry and repo that has `WEAVIATE_VERSION`. Default: found from the tag, `cr.weaviate.io/semitechnologies/weaviate` for a release and `docker.io/semitechnologies/weaviate-dev` for a branch or PR image (one from before `weaviate-dev` existed falls back to the release repo). Not used with `--local-images`. The image found from the tag is only a default: an `image.registry` or `image.repo` in `values-override.yaml` (the action's `values-override` input) or `VALUES_INLINE` wins. A `WEAVIATE_IMAGE_REGISTRY` you set wins over `values-override.yaml`.
- **WORKERS**
- **REPLICAS**
- **HELM_BRANCH**
- **MODULES**
- **RBAC**
- **OIDC**
- **DYNAMIC_USERS**
- **AUTH_CONFIG**
- **NAMESPACES**
- **NAMESPACES_MAX_REPLICATION_FACTOR**
- **EXPOSE_PODS**
- **DASH0** (Enable Dash0 monitoring)
- **CLUSTER_NAME** (Cluster identifier for Dash0)
- **DASH0_TOKEN** (Dash0 authorization token)
- **DASH0_ENDPOINT** (Dash0 export endpoint)
- **DASH0_API_ENDPOINT** (Dash0 API endpoint)
- **HELM_TIMEOUT** (Timeout for Helm operations)
- **HELM_REPO_UPDATE_TIMEOUT** (Timeout for Helm repo updates)
Example, running preview version of Weaviate, using the `raft-configuration` weaviate-helm branch:
```bash
WEAVIATE_VERSION="preview--d58d616" REPLICAS=5 WORKERS=3 HELM_BRANCH="raft-configuration" WEAVIATE_PORT="8081" ./local-k8s.sh setup
```

If you want to override the weaviate-helm values you can create a `values-override.yaml` file in the same directory where the script is located. The values specified in that file will be passed when invoking helm. A `values-override.yaml.example`file is provided for reference, remove the `example` extension and adapt accordingly if you want to override any weaviate-helm values:

```bash
cp values-override.yaml.example values-override.yaml
```

If you need any specific vectorizer, you can set it via the `MODULES` environment variable, for example:

```bash
MODULES="text2vec-contextionary" WEAVIATE_VERSION="1.24.6" REPLICAS=1 WORKERS=1 ./local-k8s.sh setup
```

This will enable the `text2vec-contextionary`in weaviate-helm and deploy the vectorizer under the weaviate namespace. If you want to enable a vectorizer that requires some extra parameters, you can
do it in combination of the `values-override.yaml`file:

```bash
cat <<EOF > values-override.yaml
text2vec-openai:
  apiKey: ${OPENAI_APIKEY}
EOF

MODULES="text2vec-openai" WEAVIATE_VERSION="1.24.6" REPLICAS=1 WORKERS=1 ./local-k8s.sh setup
```

#### Local Images

One of the problems with Kind, compared to Minikube for example, is that every time you create a new cluster it is downloading the images for the services you deploy, even if the image exists locally on your laptop. To solve this problem you have to options, either to build a [local registry](https://kind.sigs.k8s.io/docs/user/local-registry) or upload the images in advance to your cluster nodes via `kind load docker-image $image --name weaviate-k8s`.

The script has an optional flag that can be passed so that weaviate and contextionary images are taken from your list of local Docker images `--local-images`. To make use of it, simply pass that flag when invoking `setup` or `upgrade`:

```bash
WORKERS=2 WEAVIATE_VERSION="1.24.8" REPLICAS=3 ./local-k8s.sh setup --local-images

WORKERS=2 WEAVIATE_VERSION="1.25" REPLICAS=3 ./local-k8s.sh upgrade --local-images
```

Make sure your images are present in your environment, as otherwise the script will fail saying it can't locate those images locally. Simply run `docker pull semitechnologies/weaviate:${WEAVIATE_VERSION}`.

### Invocation

This action is invoked from a GitHub Actions workflow using the uses keyword followed by the action's repository and version. Input values can be provided using the with keyword within the workflow YAML file.

For local execution of the local-k8s.sh script, ensure you have the necessary dependencies installed and then execute the script with one of the supported options: setup, upgrade, or clean.

## Authentication and Authorization

The repository supports configuring authentication and authorization through a YAML configuration file. This file can be passed using the `AUTH_CONFIG` environment variable when running the script locally, or via the `auth-config` input parameter when using the GitHub Action.

The configuration file supports the following authentication methods:

1. **Anonymous Access**: Enable/disable unauthenticated access to Weaviate
   ```yaml
   authentication:
     anonymous_access:
       enabled: true
   ```

2. **API Key Authentication**: Configure API key-based authentication with associated users
   ```yaml
   authentication:
     apikey:
       enabled: true
       allowed_keys:
         - readOnly-plainText-API-Key
         - admin-plainText-API-Key
       users:
         - api-key-user-readOnly
         - api-key-user-admin
   ```

3. **OIDC Authentication**: Enable OpenID Connect authentication
   ```yaml
   authentication:
     oidc:
       enabled: true
       issuer: http://keycloak.oidc.svc.cluster.local:9090/realms/weaviate
       username_claim: email
       groups_claim: groups
       client_id: demo
       skip_client_id_check: false
   ```

For authorization, two methods are supported:

1. **RBAC**: Role-Based Access Control with admin and viewer roles
   ```yaml
   authorization:
     rbac:
       enabled: true
       admins:
         - admin_user1
         - admin_user2
       viewers:
         - viewer_user1
         - readonly_user1
   ```

2. **Admin List**: Simple admin/readonly user list
   ```yaml
   authorization:
     admin_list:
       enabled: true
       users:
         - admin_user1
         - admin_user2
       read_only_users:
         - readonly_user1
         - readonly_user2
   ```

Example usage:

```bash
AUTH_CONFIG="./auth-config.yaml" WEAVIATE_VERSION="1.27.6" REPLICAS=1 WORKERS=1 ./local-k8s.sh setup
```

### RBAC

Role-Based Access Control (RBAC) is integrated into this repository to manage and secure access to Weaviate. To facilitate configuration, a test example is provided in the `rbac.yaml.example` file.

You have two options to configure RBAC:

1. **Enable RBAC with Default Settings:**

   Simply set the `RBAC` environment variable to `true` when running the setup script. This enables RBAC using the default configuration, which creates an admin user with admin role and the API key be `admin-key`.

   ```bash
   RBAC=true WEAVIATE_VERSION="1.28.6" REPLICAS=1 WORKERS=1 ./local-k8s.sh setup
   ```

2. **Use a Custom RBAC Configuration:**

   For a customized RBAC setup, specify the path to your YAML configuration file using the `AUTH_CONFIG` environment variable. This allows you to define specific roles, users, and permissions as needed.

   ```bash
   RBAC=true AUTH_CONFIG="./custom-rbac.yaml" WEAVIATE_VERSION="1.28.2" REPLICAS=4 WORKERS=3 ./local-k8s.sh setup
   ```

   Make sure to create and configure your `custom-rbac.yaml` based on the structure provided in `rbac.yaml.example`.

By leveraging RBAC, you can ensure that access to Weaviate is managed securely and tailored to your specific requirements.

### OIDC

OIDC authentication is enabled by setting the `OIDC` environment variable to `true` when running the setup script. This will start a keycloak instance and configure it to authenticate with Weaviate.

```bash
OIDC=true WEAVIATE_VERSION="1.28.2" REPLICAS=4 WORKERS=3 ./local-k8s.sh setup
```

It is also to pass the `auth-config` parameter with the OIDC configuration, for example if you want to configure speicific users for RBAC and OIDC at the same time:

```bash
OIDC=true RBAC=true AUTH_CONFIG="./auth-rbac-oidc-config.yaml" WEAVIATE_VERSION="1.28.2" REPLICAS=3 WORKERS=3 ./local-k8s.sh setup
```

### Keycloak

When OIDC is enabled, a Keycloak server is deployed to handle authentication. The server is pre-configured with a realm called "weaviate" and a client called "demo". You can access the Keycloak admin console at http://keycloak.oidc.svc.cluster.local:9090 using:

- Username: admin
- Password: admin

To help manage users and groups in Keycloak for testing purposes, the following helper scripts are provided:

- `scripts/create_oidc_user.sh`: Creates a new user in Keycloak
  ```bash
  ./create_oidc_user.sh -u testuser [-g testgroup]
  ```

- `scripts/create_oidc_group.sh`: Creates a new group in Keycloak
  ```bash
  ./create_oidc_group.sh -g testgroup
  ```

- `scripts/get_user_token.sh`: Gets an OIDC token for a user
  ```bash
  ./get_user_token.sh -u testuser
  ```

The scripts interact with the Keycloak API to manage users and groups, making it easier to test OIDC authentication with Weaviate.

### Namespaces

Namespaces (virtual clusters) are enabled by setting the `NAMESPACES` environment variable to `true`. The chart renders `NAMESPACES_ENABLED=true`, `DISABLE_GRAPHQL=true` and `REPLICATION_MAXIMUM_FACTOR` on the Weaviate container. DB users are enabled as well, because namespaced users are DB users.

```bash
RBAC=true NAMESPACES=true WEAVIATE_LICENSE_KEY=<key or path to a license file> WEAVIATE_VERSION="1.41.0" REPLICAS=1 WORKERS=1 ./local-k8s.sh setup
```

Requirements:

- `RBAC=true`.
- `WEAVIATE_LICENSE_KEY`. Weaviate v1.40.0 and newer answer 403 on the namespace endpoints without a license.
- Static API-key user names without `:`. Weaviate builds after v1.40.8 and after v1.41.0 refuse to start a namespaced cluster otherwise. Check this in custom `AUTH_CONFIG` files.

`NAMESPACES_MAX_REPLICATION_FACTOR` (default `1`) becomes `REPLICATION_MAXIMUM_FACTOR`. It caps the replication factor of a collection. It is also the number of home nodes of a namespace created without `home_nodes`, limited to the number of storage nodes.

A value above 1 has two requirements:

- A Weaviate build that contains [weaviate/weaviate#13957](https://github.com/weaviate/weaviate/pull/13957). Weaviate v1.41.0 and older refuse to start a namespaced cluster unless the factor is 1. On 2026-12-03 no release has the change. Only `stable/v1.41` preview images and `main` have it.
- `HELM_BRANCH` pointing at a weaviate-helm branch that has `namespaces.replicationMaximumFactor`. Today that is `main`. Released charts (17.9.1 and older) ignore the value and render 1.

```bash
WORKERS=1 REPLICAS=3 WEAVIATE_VERSION="<stable/v1.41 preview tag>" RBAC=true NAMESPACES=true NAMESPACES_MAX_REPLICATION_FACTOR=3 WEAVIATE_LICENSE_KEY=<key or path to a license file> HELM_BRANCH=main ./local-k8s.sh setup
```

Setup and upgrade fail before touching the cluster in these cases:

- `NAMESPACES=true` without `RBAC=true`.
- `NAMESPACES=true` without `WEAVIATE_LICENSE_KEY`.
- `NAMESPACES_MAX_REPLICATION_FACTOR` is not an integer of 1 or more.
- `NAMESPACES_MAX_REPLICATION_FACTOR` is above 1 and `HELM_BRANCH` is empty.
- `NAMESPACES_MAX_REPLICATION_FACTOR` is not 1 and `NAMESPACES` is not `true`.

After deploying, the script reads `REPLICATION_MAXIMUM_FACTOR` from the StatefulSet. It fails if the value differs from the requested one.

Global principals (static API keys such as `admin-key`) cannot create collections on a namespaced cluster. A namespaced user creates them by short name. The operator addresses them as `<namespace>:<Collection>`. The built-in `admin` role can be assigned to a namespaced user (qualified id `<namespace>:<user>`). The role is then confined to that namespace.

### Dash0 Monitoring

Dash0 monitoring can be enabled by setting the `DASH0` environment variable to `true`. This will deploy the Dash0 operator and configure it to monitor your Weaviate cluster.

**Required Environment Variables:**
- `DASH0=true`: Enable Dash0 monitoring
- `DASH0_TOKEN`: Your Dash0 authorization token (required)

**Optional Environment Variables:**
- `CLUSTER_NAME`: Cluster identifier for Dash0 (defaults to "weaviate-local-cluster")
- `DASH0_ENDPOINT`: Dash0 export endpoint (defaults to "")
- `DASH0_API_ENDPOINT`: Dash0 API endpoint (defaults to "")

**Example Usage:**

```bash
# Basic Dash0 setup
WEAVIATE_VERSION="1.28.0" DASH0=true DASH0_TOKEN="your-dash0-token" ./local-k8s.sh setup

# Dash0 with custom cluster name
WEAVIATE_VERSION="1.28.0" DASH0=true CLUSTER_NAME="production-cluster" DASH0_TOKEN="your-dash0-token" ./local-k8s.sh setup

# Combine with other monitoring (Prometheus/Grafana)
WEAVIATE_VERSION="1.28.0" OBSERVABILITY=true DASH0=true DASH0_TOKEN="your-dash0-token" ./local-k8s.sh setup

# Custom Dash0 endpoints (for different regions or self-hosted)
WEAVIATE_VERSION="1.28.0" DASH0=true DASH0_TOKEN="your-token" DASH0_ENDPOINT="custom.dash0.com:4317" DASH0_API_ENDPOINT="api.custom.dash0.com" ./local-k8s.sh setup
```

**What gets deployed:**
- Dash0 operator in the `dash0-system` namespace
- Dash0 monitoring configuration for the Weaviate cluster
- Automatic instrumentation and observability for your Weaviate deployment

The Dash0 integration provides comprehensive observability, including metrics, traces, and logs for your Weaviate cluster, accessible through the Dash0 platform.
