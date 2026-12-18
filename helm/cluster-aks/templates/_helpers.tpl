{{/* vim: set filetype=mustache: */}}

{{/*
Expand the name of the chart.
*/}}
{{- define "name" -}}
{{- .Chart.Name | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/*
Create chart name and version as used by the chart label.
*/}}
{{- define "chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimAll "-._" -}}
{{- end -}}

{{/*
The workload cluster name. Mirrors the helper defined by the cluster subchart
(cluster.resource.name) so that this chart's CRs end up with the exact same
name the subchart uses for the Cluster CR, satisfying CAPI's ref-by-name
contract.
*/}}
{{- define "cluster-aks.resource.name" -}}
{{- .Values.global.metadata.name | default (.Release.Name | replace "." "-" | trunc 47 | trimSuffix "-") -}}
{{- end -}}

{{/*
Name of the Azure resource group that holds the AKS cluster and its
related Azure resources. Defaults to the cluster name when
global.providerSpecific.resourceGroupName is unset.
*/}}
{{- define "cluster-aks.resourceGroup.name" -}}
{{- .Values.global.providerSpecific.resourceGroupName | default (include "cluster-aks.resource.name" .) -}}
{{- end -}}

{{/*
Name of the Kubernetes Secret that holds the Azure credentials used by the
Azure Service Operator (ASO) to reconcile the embedded Azure resources.
*/}}
{{- define "cluster-aks.aso.credentialSecretName" -}}
{{- .Values.global.providerSpecific.asoAuthenticationSecretName | default (printf "%s-aso-credentials" (include "cluster-aks.resource.name" .)) -}}
{{- end -}}

{{/*
Data for the Kubernetes Secret that holds the Azure credentials used by the
Azure Service Operator (ASO) to reconcile the embedded Azure resources. The
data is derived from the AzureClusterIdentity CR referenced by
global.providerSpecific.azureClusterIdentity.name and global.providerSpecific.azureClusterIdentity.namespace.
*/}}
{{- define "cluster-aks.aso.credentialsSecretData" -}}
{{- $auth := .Values.global.providerSpecific.azureClusterIdentity -}}
{{- if and $auth.name $auth.namespace -}}
{{- $aci := lookup "infrastructure.cluster.x-k8s.io/v1beta1" "AzureClusterIdentity" $auth.namespace $auth.name -}}
{{- if $aci -}}
AZURE_SUBSCRIPTION_ID: {{ .Values.global.providerSpecific.subscriptionId | quote }}
AZURE_TENANT_ID: {{ required "Couldn't find a valid tenantID in the provided AzureClusterIdentity" $aci.spec.tenantID | quote }}
AZURE_CLIENT_ID: {{ required "Couldn't find a valid clientID in the provided AzureClusterIdentity" $aci.spec.clientID | quote }}
AUTH_MODE: workloadidentity
{{- else -}}
{{- fail (printf "Couldn't find the provided AzureClusterIdentity %s/%s" $auth.namespace $auth.name) -}}
{{- end -}}
{{- else -}}
{{- fail "global.providerSpecific.azureClusterIdentity.name and global.providerSpecific.azureClusterIdentity.namespace must be set" -}}
{{- end -}}
{{- end -}}

{{/*
Object ID of the management cluster's CAPZ identity. Neither the
AzureClusterIdentity nor anything else on the management cluster records it,
so each management cluster carries an observe-only Crossplane
UserAssignedIdentity named `capz` that points at the identity, and its status
reports the object ID. The capz-crossplane-resources chart
(https://github.com/giantswarm/capz-crossplane-resources) creates it.
*/}}
{{- define "cluster-aks.capzIdentity.principalId" -}}
{{- $name := "capz" -}}
{{- $identity := lookup "managedidentity.azure.upbound.io/v1beta1" "UserAssignedIdentity" "" $name -}}
{{- if not $identity -}}
{{- fail (printf "Couldn't find the Crossplane UserAssignedIdentity %s; it must exist on the management cluster, observing its CAPZ identity, when global.controlPlane.aadProfile.enableAzureRBAC is true. It is created by the capz-crossplane-resources chart (https://github.com/giantswarm/capz-crossplane-resources): check its HelmRelease giantswarm/capz-crossplane-resources" $name) -}}
{{- end -}}
{{- dig "status" "atProvider" "principalId" "" $identity | required (printf "The Crossplane UserAssignedIdentity %s doesn't report a principalId yet; check its Ready and Synced conditions, set by Crossplane's Azure provider" $name) -}}
{{- end -}}

{{/*
Whether the cluster uses a bring-your-own VNet. True when
global.connectivity.network.vnet.subnetArmId is set, in which case the
chart does not create a VNet and every node pool references the given
subnet by ARM ID, unless it overrides it with its own subnetArmId.
*/}}
{{- define "cluster-aks.vnet.byo" -}}
{{- if .Values.global.connectivity.network.vnet.subnetArmId -}}true{{- end -}}
{{- end -}}

{{/*
Azure name of the chart-created VirtualNetwork. Defaults to the cluster name
when global.connectivity.network.vnet.name is unset.
*/}}
{{- define "cluster-aks.vnet.name" -}}
{{- .Values.global.connectivity.network.vnet.name | default (include "cluster-aks.resource.name" .) -}}
{{- end -}}

{{/*
Azure name of the chart-created subnet inside the VirtualNetwork. Defaults
to "nodes" when global.connectivity.network.vnet.subnet.name is unset.
*/}}
{{- define "cluster-aks.subnet.name" -}}
{{- .Values.global.connectivity.network.vnet.subnet.name | default "nodes" -}}
{{- end -}}

{{/*
Kubernetes object name of the chart-created VirtualNetworksSubnet CR. The
ASO CR name combines the VNet name and the subnet name to keep it unique
inside the namespace when multiple clusters share it.
*/}}
{{- define "cluster-aks.subnet.crName" -}}
{{- printf "%s-%s" (include "cluster-aks.vnet.name" .) (include "cluster-aks.subnet.name" .) -}}
{{- end -}}

{{/*
The chart's appVersion, sanitized so that it is a valid Kubernetes label
value: only alphanumerics, '-', '_' and '.' are allowed, the value must
start and end with an alphanumeric character, and it must not exceed 63
characters. Dev builds carry an appVersion derived from the branch name and
commit SHA, which can contain characters (e.g. '+' or '/') that Kubernetes
rejects.
*/}}
{{- define "cluster-aks.appVersion.label" -}}
{{- regexReplaceAll "[^A-Za-z0-9._-]" (.Chart.AppVersion | default "") "_" | trunc 63 | trimAll "-._" -}}
{{- end -}}

{{/*
Common labels applied to every resource rendered by this chart.
*/}}
{{- define "labels.common" -}}
app: {{ include "name" . | quote }}
{{ include "labels.selector" . }}
app.kubernetes.io/managed-by: {{ .Release.Service | quote }}
app.kubernetes.io/version: {{ include "cluster-aks.appVersion.label" . | quote }}
application.giantswarm.io/team: {{ index .Chart.Annotations "application.giantswarm.io/team" | quote }}
helm.sh/chart: {{ include "chart" . | quote }}
giantswarm.io/cluster: {{ include "cluster-aks.resource.name" . | quote }}
{{- with .Values.global.metadata.organization }}
giantswarm.io/organization: {{ . | quote }}
{{- end }}
cluster.x-k8s.io/cluster-name: {{ include "cluster-aks.resource.name" . | quote }}
cluster.x-k8s.io/watch-filter: capi
{{- end -}}

{{/*
Deletion prevention label, enforced by the
block-resource-deletion-if-has-prevent-deletion-label Kyverno policy.
*/}}
{{- define "cluster-aks.labels.preventDeletion" -}}
{{- if .Values.global.metadata.preventDeletion -}}
giantswarm.io/prevent-deletion: "true"
{{- end -}}
{{- end -}}

{{/*
Selector labels
*/}}
{{- define "labels.selector" -}}
app.kubernetes.io/name: {{ include "name" . | quote }}
app.kubernetes.io/instance: {{ .Release.Name | quote }}
{{- end -}}

{{/*
Annotations placed on the Cluster CR by the cluster subchart. The subchart
includes whichever named template is configured under
providerIntegration.clusterAnnotationsTemplateName.
*/}}
{{- define "azureClusterAnnotations" -}}
{{- with .Values.global.providerSpecific.location }}
giantswarm.io/azure-location: {{ . | quote }}
{{- end }}
{{- with .Values.global.providerSpecific.subscriptionId }}
giantswarm.io/azure-subscription-id: {{ . | quote }}
{{- end }}
{{- end -}}

{{/*
Empty named template used to satisfy the cluster subchart's schema
requirement for an infrastructureMachineTemplateSpecTemplateName when the
control plane provider is "external" (AKS-managed control plane).
*/}}
{{- define "noop" -}}
{}
{{- end -}}

{{/*
Bootstrap block embedded into the CAPI MachinePool template by the cluster
subchart. AKS pools have no bootstrap dataSecret because kubelet
provisioning is handled by AKS itself.

A leading blank line is intentional: the subchart includes this template
with `| indent 8` right after `bootstrap:`, and without it the content
would collapse onto the same line.
*/}}
{{- define "azureMachinePoolBootstrap" }}
dataSecretName: ""
{{- end }}

{{/*
Azure name of the Event Hub namespace that receives the audit log stream.
Event Hub namespace names have to be globally unique across Azure, so the
default appends a hash of the subscription and resource group to the cluster
name. Override with global.controlPlane.logging.audit.eventHub.namespaceName.
*/}}
{{- define "cluster-aks.audit.eventHubNamespace.name" -}}
{{- with .Values.global.controlPlane.logging.audit.eventHub.namespaceName -}}
{{- . -}}
{{- else -}}
{{- $scope := printf "%s/%s" .Values.global.providerSpecific.subscriptionId (include "cluster-aks.resourceGroup.name" .) -}}
{{- /* Azure caps Event Hub namespace names at 50 characters. */ -}}
{{- $prefix := include "cluster-aks.resource.name" . | trunc 35 | trimSuffix "-" -}}
{{- printf "%s-audit-%s" $prefix (sha256sum $scope | trunc 8) -}}
{{- end -}}
{{- end -}}

{{/*
Azure name of the Event Hub that the audit log stream is delivered to. Kept
independent of `global.controlPlane.logging.audit.category` so that switching
between `kube-audit-admin` and `kube-audit` does not recreate the hub.
*/}}
{{- define "cluster-aks.audit.eventHub.name" -}}
audit
{{- end -}}

{{/*
Kubernetes object name shared by the audit Event Hub CRs. Prefixed with the
cluster name so that several clusters can live in the same namespace.
*/}}
{{- define "cluster-aks.audit.crName" -}}
{{- printf "%s-audit" (include "cluster-aks.resource.name" .) -}}
{{- end -}}

{{/*
Kubernetes object name of the audit hub's Listen-only authorization rule.
*/}}
{{- define "cluster-aks.audit.listenCrName" -}}
{{- printf "%s-listen" (include "cluster-aks.audit.crName" .) -}}
{{- end -}}

{{/*
Azure name of the audit hub's Listen-only authorization rule. Scoped to the
hub, unlike the namespace-level `audit` rule the diagnostic setting writes with.
*/}}
{{- define "cluster-aks.audit.listenRule.name" -}}
listen
{{- end -}}

{{/*
Name of the Secret that ASO writes the Event Hub connection string to. The
log collector reads the stream with these credentials, so the string comes from
the Listen-only rule on the hub and not from the namespace-level rule.
*/}}
{{- define "cluster-aks.audit.connectionStringSecretName" -}}
{{- printf "%s-audit-eventhub" (include "cluster-aks.resource.name" .) -}}
{{- end -}}
