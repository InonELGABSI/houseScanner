{{/*
=============================================================================
HouseScanner Helm Template Helpers
=============================================================================
This file contains reusable template functions that can be used across all
Helm templates. These helpers ensure consistency and reduce code duplication.
*/}}

{{/*
Expand the name of the chart.
*/}}
{{- define "housescanner.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}
a{{/*
Create a default fully qualified app name.
We truncate at 63 chars because some Kubernetes name fields are limited to this (by the DNS naming spec).
If release name contains chart name it will be used as a full name.
*/}}
{{- define "housescanner.fullname" -}}
{{- if .Values.fullnameOverride }}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- $name := default .Chart.Name .Values.nameOverride }}
{{- if contains $name .Release.Name }}
{{- .Release.Name | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" }}
{{- end }}
{{- end }}
{{- end }}

{{/*
Create chart name and version as used by the chart label.
*/}}
{{- define "housescanner.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
=============================================================================
Common Labels
=============================================================================
These labels are applied to all Kubernetes resources for consistency.
*/}}

{{/*
Common labels applied to all resources
*/}}
{{- define "housescanner.labels" -}}
helm.sh/chart: {{ include "housescanner.chart" . }}
{{ include "housescanner.selectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
app.kubernetes.io/part-of: housescanner
{{- with .Values.global.labels }}
{{ toYaml . }}
{{- end }}
{{- end }}

{{/*
Selector labels - used in matchLabels sections
*/}}
{{- define "housescanner.selectorLabels" -}}
app.kubernetes.io/name: {{ include "housescanner.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/*
Component-specific labels (e.g., for backend, frontend, etc.)
Usage: {{ include "housescanner.componentLabels" (dict "component" "backend" "context" .) }}
*/}}
{{- define "housescanner.componentLabels" -}}
{{ include "housescanner.labels" .context }}
app.kubernetes.io/component: {{ .component }}
{{- end }}

{{/*
=============================================================================
Environment-Aware Helpers
=============================================================================
These helpers help templates adapt based on the environment (dev vs prod).
*/}}

{{/*
Get the infrastructure mode (local or managed)
*/}}
{{- define "housescanner.infraMode" -}}
{{- .Values.infrastructure.mode | default "local" -}}
{{- end }}

{{/*
Check if we're running in local infrastructure mode
Returns empty string if false, "true" if true (for use in if statements)
*/}}
{{- define "housescanner.isLocal" -}}
{{- if eq (include "housescanner.infraMode" .) "local" -}}
true
{{- end -}}
{{- end }}

{{/*
Check if we're running in managed infrastructure mode
Returns empty string if false, "true" if true (for use in if statements)
*/}}
{{- define "housescanner.isManaged" -}}
{{- if eq (include "housescanner.infraMode" .) "managed" -}}
true
{{- end -}}
{{- end }}

{{/*
Get the environment name (dev, prod, etc.)
*/}}
{{- define "housescanner.environment" -}}
{{- .Values.environment | default "dev" -}}
{{- end }}

{{/*
Check if we're in development environment
*/}}
{{- define "housescanner.isDev" -}}
{{- eq (include "housescanner.environment" .) "dev" -}}
{{- end }}

{{/*
Check if we're in production environment
*/}}
{{- define "housescanner.isProd" -}}
{{- eq (include "housescanner.environment" .) "prod" -}}
{{- end }}

{{/*
=============================================================================
Image Helpers
=============================================================================
These helpers construct full image names with registry, repository, and tag.
*/}}

{{/*
Get the full image name for a service
Usage: {{ include "housescanner.image" (dict "service" "backend" "context" .) }}
*/}}
{{- define "housescanner.image" -}}
{{- $service := .service -}}
{{- $context := .context -}}
{{- $imageConfig := index $context.Values.images $service -}}
{{- $registry := $context.Values.images.registry | default "" -}}
{{- $repository := $imageConfig.repository -}}
{{- $tag := $imageConfig.tag | default $context.Values.images.tag | default $context.Chart.AppVersion -}}
{{- if $registry -}}
{{- printf "%s/%s:%s" $registry $repository $tag -}}
{{- else -}}
{{- printf "%s:%s" $repository $tag -}}
{{- end -}}
{{- end }}

{{/*
Get the image pull policy for a service
Usage: {{ include "housescanner.imagePullPolicy" (dict "service" "backend" "context" .) }}
*/}}
{{- define "housescanner.imagePullPolicy" -}}
{{- $service := .service -}}
{{- $context := .context -}}
{{- $imageConfig := index $context.Values.images $service -}}
{{- $imageConfig.pullPolicy | default $context.Values.images.pullPolicy | default "IfNotPresent" -}}
{{- end }}

{{/*
=============================================================================
Service Helpers
=============================================================================
These helpers create consistent service names and endpoints.
*/}}

{{/*
Get the service name for a component
Usage: {{ include "housescanner.serviceName" (dict "component" "backend" "context" .) }}
*/}}
{{- define "housescanner.serviceName" -}}
{{- $component := .component -}}
{{- $context := .context -}}
{{- printf "%s-%s-service" (include "housescanner.fullname" $context) $component -}}
{{- end }}

{{/*
Get the database host (service name or external endpoint)
*/}}
{{- define "housescanner.databaseHost" -}}
{{- if eq (.Values.infrastructure.mode | default "local") "managed" -}}
{{- .Values.external.postgres.host | default "localhost" -}}
{{- else -}}
{{- include "housescanner.serviceName" (dict "component" "postgres" "context" .) -}}
{{- end -}}
{{- end }}

{{/*
Get the Redis host (service name or external endpoint)
*/}}
{{- define "housescanner.redisHost" -}}
{{- if eq (.Values.infrastructure.mode | default "local") "managed" -}}
{{- .Values.external.redis.host | default "localhost" -}}
{{- else -}}
{{- include "housescanner.serviceName" (dict "component" "redis" "context" .) -}}
{{- end -}}
{{- end }}

{{/*
Get the MinIO host (service name or external S3 endpoint)
*/}}
{{- define "housescanner.minioHost" -}}
{{- if eq (.Values.infrastructure.mode | default "local") "managed" -}}
{{- if .Values.external.s3 -}}
{{- .Values.external.s3.endpoint | default "s3.amazonaws.com" -}}
{{- else -}}
{{- .Values.s3.endpoint | default "s3.amazonaws.com" -}}
{{- end -}}
{{- else -}}
{{- include "housescanner.serviceName" (dict "component" "minio" "context" .) -}}
{{- end -}}
{{- end }}

{{/*
=============================================================================
Resource Helpers
=============================================================================
These helpers handle resource requests and limits.
*/}}

{{/*
Get resource configuration for a service
Usage: {{ include "housescanner.resources" (dict "service" "backend" "context" .) }}
*/}}
{{- define "housescanner.resources" -}}
{{- $service := .service -}}
{{- $context := .context -}}
{{- $serviceResources := index $context.Values.resources $service -}}
{{- $defaultResources := $context.Values.resources.default -}}
{{- if $serviceResources -}}
{{- toYaml $serviceResources -}}
{{- else if $defaultResources -}}
{{- toYaml $defaultResources -}}
{{- end -}}
{{- end }}

{{/*
=============================================================================
Health Check Helpers
=============================================================================
These helpers generate health check probe configurations.
*/}}

{{/*
HTTP health check probe
Usage: {{ include "housescanner.httpProbe" (dict "type" "liveness" "port" 3000 "path" "/health" "context" .) }}
*/}}
{{- define "housescanner.httpProbe" -}}
{{- $type := .type -}}
{{- $context := .context -}}
{{- $probeConfig := index $context.Values.healthChecks $type -}}
{{- if $probeConfig.enabled }}
httpGet:
  path: {{ .path | default "/health" }}
  port: {{ .port | default 3000 }}
  scheme: HTTP
initialDelaySeconds: {{ $probeConfig.initialDelaySeconds }}
periodSeconds: {{ $probeConfig.periodSeconds }}
timeoutSeconds: {{ $probeConfig.timeoutSeconds }}
failureThreshold: {{ $probeConfig.failureThreshold }}
successThreshold: {{ $probeConfig.successThreshold | default 1 }}
{{- end -}}
{{- end }}

{{/*
TCP health check probe
Usage: {{ include "housescanner.tcpProbe" (dict "type" "liveness" "port" 5432 "context" .) }}
*/}}
{{- define "housescanner.tcpProbe" -}}
{{- $type := .type -}}
{{- $context := .context -}}
{{- $probeConfig := index $context.Values.healthChecks $type -}}
{{- if $probeConfig.enabled }}
tcpSocket:
  port: {{ .port }}
initialDelaySeconds: {{ $probeConfig.initialDelaySeconds }}
periodSeconds: {{ $probeConfig.periodSeconds }}
timeoutSeconds: {{ $probeConfig.timeoutSeconds }}
failureThreshold: {{ $probeConfig.failureThreshold }}
successThreshold: {{ $probeConfig.successThreshold | default 1 }}
{{- end -}}
{{- end }}

{{/*
=============================================================================
Security Helpers
=============================================================================
These helpers apply security contexts and policies.
*/}}

{{/*
Pod security context
*/}}
{{- define "housescanner.podSecurityContext" -}}
{{- if .Values.security.podSecurityContext }}
{{- toYaml .Values.security.podSecurityContext }}
{{- end }}
{{- end }}
    
{{/*
Container security context
*/}}
{{- define "housescanner.containerSecurityContext" -}}
{{- if .Values.security.containerSecurityContext }}
{{- toYaml .Values.security.containerSecurityContext }}
{{- end }}
{{- end }}

{{/*
=============================================================================
Ingress Helpers
=============================================================================
These helpers construct ingress rules and TLS configuration.
*/}}

{{/*
Get the ingress host for a service
Usage: {{ include "housescanner.ingressHost" (dict "service" "app" "context" .) }}
*/}}
{{- define "housescanner.ingressHost" -}}
{{- $service := .service -}}
{{- $context := .context -}}
{{- if and $context.Values.domain (hasKey $context.Values.domain $service) -}}
{{- index $context.Values.domain $service -}}
{{- else -}}
{{- printf "%s.%s.local" $service (include "housescanner.environment" $context) -}}
{{- end -}}
{{- end }}

{{/*
=============================================================================
Secret Helpers
=============================================================================
These helpers manage secret names and references.
*/}}

{{/*
Get the name of the main application secret
*/}}
{{- define "housescanner.secretName" -}}
{{- printf "%s-secret" (include "housescanner.fullname" .) -}}
{{- end }}

{{/*
=============================================================================
Job Helpers
=============================================================================
These helpers create job names and configurations.
*/}}

{{/*
Get job name for a specific job type
Usage: {{ include "housescanner.jobName" (dict "job" "prisma-migrate" "context" .) }}
*/}}
{{- define "housescanner.jobName" -}}
{{- $job := .job -}}
{{- $context := .context -}}
{{- printf "%s-%s" (include "housescanner.fullname" $context) $job -}}
{{- end }}