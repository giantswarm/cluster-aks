# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [1.1.0] - 2026-12-28

### Changed

- Allow Kyverno to resolve names through LocalDNS on the node.
- Audit logging: Export the connection string for the audit log collector from a new `NamespacesEventhubsAuthorizationRule` scoped to the `audit` Event Hub with Listen only, into the same `<cluster>-audit-eventhub` Secret as before. The namespace-level `audit` rule the diagnostic setting writes with no longer exports a connection string, so the collector's credentials can't delete the hub or forge audit records. It still has Manage, Send and Listen, as Azure requires them together there. Needs cluster-api-provider-azure-app with the `eventhub.azure.com/NamespacesEventhubsAuthorizationRule` CRD (the release after 5.0.0) on the management cluster before this chart is upgraded, otherwise the cluster can't reconcile. On a cluster that already has audit logging enabled, ASO won't overwrite the existing Secret, which the namespace rule owns: delete the Secret `<cluster>-audit-eventhub` once after the upgrade and ASO recreates it from the new rule. Then rotate the keys of the `audit` namespace rule, as the old string may already sit in the workload cluster.
- Chart: Update `cluster` to v9.7.0.

## [1.0.0] - 2026-12-03

### Added

- Add `global.controlPlane.aadProfile.enableAzureRBAC`. When `true`, the chart grants the management cluster's CAPZ identity the Azure Kubernetes Service RBAC Cluster Admin role on the cluster's resource group with a Crossplane `RoleAssignment`, reading the identity's object ID from the Crossplane `UserAssignedIdentity` `capz` on the management cluster.

### Changed

- **Breaking:** New clusters run with AKS local accounts disabled and Entra ID with Azure RBAC: `global.controlPlane.disableLocalAccounts`, `global.controlPlane.aadProfile.managed` and `global.controlPlane.aadProfile.enableAzureRBAC` now default to `true`. The chart grants the management cluster's CAPZ identity access, so no manual Azure step is needed. Existing clusters would be moved to Entra ID on upgrade, which can't be undone. To keep an existing cluster as it is, set all three to `false` before upgrading; it then renders exactly as before. No group or role assignment for people is created by default: set `aadProfile.adminGroupObjectIDs` or assign an AKS RBAC role. See [docs/entra-id-authentication.md](https://github.com/giantswarm/cluster-aks/blob/main/docs/entra-id-authentication.md).
- Chart: Pull the `cluster` dependency from `oci://gsoci.azurecr.io/charts/giantswarm` instead of the HTTP `cluster-catalog`.
- Render `aadProfile` only when `aadProfile.managed` is `true`. A cluster that explicitly set `managed: false` no longer gets an `aadProfile` block, as AKS can't turn off Entra ID integration anyway.
- Cilium: Turn off API server URL discovery on BYO CNI clusters, as it only finds the `kubernetes` Service ClusterIP without kube-proxy replacement.

### Fixed

- Network policies: allow DNS to AKS LocalDNS on the node, which Kubernetes 1.37 clusters resolve through. Needs network-policies 0.6.1.

## [0.13.0] - 2026-11-12

### Changed

- Set the network-policies `standardAllows.webhookIngress.fromEntities` to `[cluster]`, so the API server's webhook calls reach namespaces labelled `policy.giantswarm.io/allow-webhook-ingress: "true"` on AKS. This admits every in-cluster source on the webhook ports of those namespaces. Only set when the deployed network-policies is v0.6.0 or newer.
- Make the security-bundle apps depend on the `cilium` HelmRelease only on BYO CNI clusters (`global.connectivity.cni.managed`), using the map format of `apps.<appName>.dependsOn` that a newer version of security-bundle requires, instead of overriding the bundle's own dependency lists.
- Chart: Update `cluster` to v9.6.0.

## [0.12.0] - 2026-11-04

### Changed

- Chart: Update `cluster` to v9.5.0.

## [0.11.1] - 2026-11-03

### Fixed

- Make `azure-aks-extras` honour the app dependencies from the Release, so on BYO CNI clusters it waits for Cilium.

## [0.11.0] - 2026-10-29

### Added

- Enable `prometheus-blackbox-exporter` app.

## [0.10.0] - 2026-10-27

### Changed

- Make the observability-bundle apps depend on the `cilium` HelmRelease only on BYO CNI clusters (`global.connectivity.cni.managed`), using the map format of `apps.<appName>.dependsOn` that a newer version of observability-bundle requires.
- Chart: Update `cluster` to v9.4.0.
- Make the security-bundle apps depend on Cilium on BYO CNI clusters, as the bundle does by default.

### Added

- Add render-time validation that `outboundType: userDefinedRouting` requires a BYO subnet, and document its route table prerequisite.
- Add Azure CNI Overlay (`global.controlPlane.networking.networkPluginMode`) and Advanced Container Networking Services observability and security (`global.controlPlane.networking.advancedNetworking`), with render-time validation of unsupported combinations.
- Add the BYO CNI opt-in `global.connectivity.cni.managed` (default `false`). When `true`, AKS installs no CNI and the cluster runs Giant Swarm's Cilium with AKS BYO CNI values. Not supported yet.

### Fixed

- Allow the ACNS `hubble-relay` through the network-policies default deny when ACNS observability is on.
- Fix the security-bundle values key `apps.cloudNativePG` to `apps.cloudnativePG`, so that the cloudnative-pg HelmRelease no longer depends on the `cilium` HelmRelease, which AKS doesn't have.

## [0.9.0] - 2026-10-19


### Changed

- Always render `autoUpgradeProfile.upgradeChannel: none` on the ManagedCluster, so AKS never upgrades the Kubernetes version on its own; it is controlled only by the Giant Swarm `Release`.
- Disallow additional properties in `global.controlPlane`, `global.providerSpecific` and their nested objects, so mistyped or removed values fail schema validation instead of being silently ignored.
- Bump `OCIRepository` resources from the `source.toolkit.fluxcd.io/v1beta2` API to `source.toolkit.fluxcd.io/v1`.
- Bump ASO `containerservice.azure.com` resources to `v1api20250801` and `network.azure.com` resources to `v20250301`.

### Added

- Allow the AKS workload identity webhook and pods using Azure DNS in `kube-system` through the network-policies default deny.
- Add `global.providerSpecific.nodeOSUpgrade.channel` to choose the AKS node OS auto-upgrade channel (`NodeImage`, `SecurityPatch`, `Unmanaged` or `None`) independently of the Kubernetes version. It defaults to `NodeImage`, which is what AKS already applies to clusters that don't set it, so existing clusters keep their weekly node image upgrades.
- Add `global.providerSpecific.nodeOSUpgrade.maintenanceWindow` to restrict when node OS upgrades may start. When set, the chart adds an `aksManagedNodeOSUpgradeSchedule` `MaintenanceConfiguration` to the `AzureASOManagedControlPlane` resources. Exactly one of the `daily`, `weekly`, `absoluteMonthly` or `relativeMonthly` schedules must be set, which the values schema validates.
- Add the `giantswarm.io/machine-pool` label to the nodes of each node pool.
- Add an optional per-node-pool `subnetArmId` override for bring-your-own VNet clusters, so node pools can use different subnets in the same VNet.

### Fixed

- Scrape AKS-managed CoreDNS by selecting `k8s-app: kube-dns` in the kube-prometheus-stack CoreDNS Service.

## [0.8.1] - 2026-10-13

### Fixed

- Configure k8s-dns-node-cache for AKS so it redirects DNS traffic to the node-local cache.
- Increase default value of node pool setting `maxPods` to 110 regardless of network mode.

## [0.8.0] - 2026-10-05

### Changed

- Publish the chart to `cluster-catalog` / `cluster-test-catalog` instead of `giantswarm-catalog` / `giantswarm-test-catalog`.

### Added

- Add a pull request template and a release PR body that trigger the `cluster-test-suites` E2E tests.
- Add the `giantswarm.io/prevent-deletion` label to `AzureASOManagedCluster` and `AzureASOManagedControlPlane` when `global.metadata.preventDeletion` is enabled.
- Enable Workload Identity.
- Project `{{$clusterName}}-cluster-aso-exports` ConfigMap with OIDC issuer profile and principal ID.
- Add `global.controlPlane.logging.audit` to ship API server audit logs from the AKS control plane to an Event Hub via an Azure diagnostic setting. Disabled by default.

### Fixed

- Add `helm.sh/resource-policy: keep` to `AzureASOManagedMachinePool` resources so they are deleted by CAPI with the cluster rather than by Helm.

## [0.7.0] - 2026-09-23

### Added

- Add `global.controlPlane.disableLocalAccounts` to turn off AKS local accounts, so the static cluster-admin credential can no longer be issued and all API server authentication goes through Entra ID. When set, the chart also points the ManagedCluster at `<cluster>-user-kubeconfig` via `operatorSpec.secrets.userCredentials`, because ASO cannot list admin credentials on such a cluster and CAPZ needs to own `<cluster>-kubeconfig` itself. Requires `global.controlPlane.aadProfile.managed: true`, which is validated at render time.

### Fixed

- Turn the node-exporter systemd collector off on AKS. The collector opens a D-Bus connection to the host, which is refused on AKS Ubuntu nodes because the container runs under the default containerd AppArmor profile. It failed on every scrape, logging an error per node per minute and exporting no `node_systemd_*` metrics. Needs node-exporter-app with `disableSystemdCollector`.

## [0.6.0] - 2026-09-10

### Changed

- Chart: Update `cluster` to v8.2.0.

### Fixed

- Sanitize the `app.kubernetes.io/version` label value so it is always a valid Kubernetes label. New dev builds are longer and might trigger a validation failure in some cases.
- Configure `observability-bundle` and `security-bundle` HelmReleases dependencies to not include `cilium`, since it's not installed on AKS.

## [0.5.0] - 2026-08-04

### Added

- Validate `global.connectivity.network.vnet.subnetArmId` against an Azure subnet ARM ID pattern, so a malformed BYO VNet reference fails at `helm template`/schema-validation time instead of at ASO reconcile time.
- Fail rendering if `global.connectivity.network.vnet.subnetArmId` (BYO VNet) is set together with `global.connectivity.network.vnet.name`, since the latter is silently ignored in that case.

### Changed

- Raise the fallback default for `osDiskSizeGB` from 30 to 50 GB when overriding node pools via `global.nodePools`, matching the `cluster-azure` provider's default OS disk size and giving more headroom before image-pull-driven disk pressure on system node pools.
- Raise the default node pool's `maxSize` from 2 to 3, matching other providers, since 2 nodes cannot fit all pods
- Document the `Network Contributor` role prerequisite for the ASO identity when bringing your own VNet via `subnetArmId`.
- Add `cert-manager` configuration to enable Workload Identity, and default to `dns01` solver.

### Fixed

- Point the cert-exporter daemonset at `/etc/kubernetes/certs`, where AKS nodes keep their certificates, so certificate expiry metrics (`cert_exporter_not_after`) are emitted and the `ClusterCertificateExpirationMetricsMissing` alert no longer fires permanently on AKS clusters.

## [0.4.0] - 2026-07-23

### Changed

- Update node pool defaults to only include the system pool and use `Standard_D2as_v5` VM family.
- Fix node pool validation to take into account the defaults.
- Update HelmRelease `apiVersion` from `helm.toolkit.fluxcd.io/v2beta1` to `helm.toolkit.fluxcd.io/v2`.

## [0.3.0] - 2026-07-15

### Changed

- Configure external-dns to use workload identity for Azure authentication.

## [0.2.0] - 2026-07-10

### Changed

- Do not create ASO credentials Secret from the chart. Must already exist in the namespace.

## [0.1.0] - 2026-06-19

- added: Initial implementation of the AKS cluster chart.
- added: Post-install/post-upgrade/post-rollback hook that sets an ownerReference on the ASO credentials Secret and on the `AzureClusterIdentity` CR pointing at the `AzureASOManagedCluster`, so they are garbage-collected when the cluster is deleted.
- changed: `app.giantswarm.io` label group was changed to `application.giantswarm.io`

[Unreleased]: https://github.com/giantswarm/cluster-aks/compare/v1.1.0...HEAD
[1.1.0]: https://github.com/giantswarm/cluster-aks/compare/v1.0.0...v1.1.0
[1.0.0]: https://github.com/giantswarm/cluster-aks/compare/v0.13.0...v1.0.0
[0.13.0]: https://github.com/giantswarm/cluster-aks/compare/v0.12.0...v0.13.0
[0.12.0]: https://github.com/giantswarm/cluster-aks/compare/v0.11.1...v0.12.0
[0.11.1]: https://github.com/giantswarm/cluster-aks/compare/v0.11.0...v0.11.1
[0.11.0]: https://github.com/giantswarm/cluster-aks/compare/v0.10.0...v0.11.0
[0.10.0]: https://github.com/giantswarm/cluster-aks/compare/v0.9.0...v0.10.0
[0.9.0]: https://github.com/giantswarm/cluster-aks/compare/v0.8.1...v0.9.0
[0.8.1]: https://github.com/giantswarm/cluster-aks/compare/v0.8.0...v0.8.1
[0.8.0]: https://github.com/giantswarm/cluster-aks/compare/v0.7.0...v0.8.0
[0.7.0]: https://github.com/giantswarm/cluster-aks/compare/v0.6.0...v0.7.0
[0.6.0]: https://github.com/giantswarm/cluster-aks/compare/v0.5.0...v0.6.0
[0.5.0]: https://github.com/giantswarm/cluster-aks/compare/v0.4.0...v0.5.0
[0.4.0]: https://github.com/giantswarm/cluster-aks/compare/v0.3.0...v0.4.0
[0.3.0]: https://github.com/giantswarm/cluster-aks/compare/v0.2.0...v0.3.0
[0.2.0]: https://github.com/giantswarm/cluster-aks/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/giantswarm/cluster-aks/releases/tag/v0.1.0
