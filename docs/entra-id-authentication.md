# Entra ID authentication

New clusters authenticate every Kubernetes API request with Entra ID:

```yaml
global:
  controlPlane:
    disableLocalAccounts: true   # default
    aadProfile:
      managed: true              # default
      enableAzureRBAC: true      # default
      adminGroupObjectIDs: []    # optional, see below
```

With local accounts disabled, AKS no longer issues the static `clusterAdmin` client certificate (`listClusterAdminCredential`). That certificate can't be audited per person and can only be revoked by rotating the cluster's certificates.

## How the management cluster reaches the cluster

CAPZ authenticates with an Entra token for its own identity. Two things make this work without any manual Azure step:

- ASO writes the user kubeconfig to `<cluster>-user-kubeconfig`. CAPZ replaces its `kubelogin` exec block with an Entra token and writes the result to `<cluster>-kubeconfig`, which CAPI and Flux use.
- The chart grants the CAPZ identity the *Azure Kubernetes Service RBAC Cluster Admin* role on the cluster's resource group, with a Crossplane `RoleAssignment`. The identity's object ID is read from the observe-only Crossplane `UserAssignedIdentity` `capz`, created on each CAPZ management cluster by [capz-crossplane-resources](https://github.com/giantswarm/capz-crossplane-resources). Rendering fails with a pointer to that chart if the identity is missing.

The token lasts about an hour. CAPZ requeues the control plane for the moment it expires and writes a fresh one, so the kubeconfig Secret stays valid. A client that reads the Secret once and keeps running for longer than an hour must read it again.

## Access for people

People authenticate with Entra ID through `kubelogin`, in one of two ways, which can be combined:

- Membership of a group listed in `adminGroupObjectIDs`, which grants cluster-admin through Kubernetes RBAC.
- An Azure role assignment for one of the AKS RBAC roles (*Azure Kubernetes Service RBAC Reader*, *Writer*, *Admin* or *Cluster Admin*), at the cluster, resource group, subscription or management group scope.

Neither is set up by default. With no group and no role assignment, only the management cluster can reach the cluster.

Azure RBAC is evaluated in addition to Kubernetes RBAC. Check existing role assignments for the AKS RBAC roles in the subscription before creating a cluster: an assignment at subscription or management group scope grants access to every cluster beneath it.

### Token caching

Group membership is part of a token when it's issued. After changing a group's members, the affected principal keeps getting `Forbidden` until it gets a fresh token:

- People: `kubelogin remove-tokens`, then `az login` again.
- The CAPZ identity: wait for its token to expire, or restart the CAPZ controller.

The Entra portal doesn't list managed identities in its group member picker. Add one with `az ad group member add --group <group> --member-id <object-id>`.

## Existing clusters

The defaults changed in a release after v0.13.0. Clusters created earlier had local accounts enabled and no Entra ID integration, and the new defaults would apply to them on their next upgrade. To keep an existing cluster as it is, set all three explicitly before upgrading:

```yaml
global:
  controlPlane:
    disableLocalAccounts: false
    aadProfile:
      managed: false
      enableAzureRBAC: false
```

The chart then renders the cluster exactly as before.

To move an existing cluster to Entra ID instead:

1. Make sure the people who need access have it, through `adminGroupObjectIDs` or an AKS RBAC role assignment. Once local accounts are disabled, the admin certificate can't be fetched any more.
2. Upgrade with the new defaults. AKS-managed Entra ID integration can be turned on for a running cluster, but never turned off again.
3. [Rotate the cluster certificates](https://learn.microsoft.com/en-us/azure/aks/certificate-rotation). Disabling local accounts stops new admin certificates from being issued, but certificates handed out earlier stay valid until they are rotated. Rotation restarts the nodes and takes up to 30 minutes.

## Opting out

Setting `aadProfile.managed: false` alone fails rendering, because local accounts can only be disabled on Entra-integrated clusters. Opt out of all three settings together, as shown above.

## References

- [AKS: manage local accounts](https://learn.microsoft.com/en-us/azure/aks/manage-local-accounts-managed-azure-ad)
- [AKS: Entra ID authorization with Azure RBAC](https://learn.microsoft.com/en-us/azure/aks/manage-azure-rbac)
- [AKS: certificate rotation](https://learn.microsoft.com/en-us/azure/aks/certificate-rotation)
