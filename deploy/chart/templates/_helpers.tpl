{{- define "faster-fixes.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{- define "faster-fixes.fullname" -}}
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

{{- define "faster-fixes.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{- define "faster-fixes.labels" -}}
helm.sh/chart: {{ include "faster-fixes.chart" . }}
{{ include "faster-fixes.selectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
app.kubernetes.io/part-of: faster-fixes
{{- end }}

{{- define "faster-fixes.selectorLabels" -}}
app.kubernetes.io/name: {{ include "faster-fixes.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{- define "faster-fixes.serviceAccountName" -}}
{{- if .Values.serviceAccount.create }}
{{- default (include "faster-fixes.fullname" .) .Values.serviceAccount.name }}
{{- else }}
{{- default "default" .Values.serviceAccount.name }}
{{- end }}
{{- end }}

{{- define "faster-fixes.runtimeSecretName" -}}
{{- required "runtimeSecret.name is required when runtimeSecret.enabled=true" .Values.runtimeSecret.name }}
{{- end }}

{{/*
The image tag. Refuses to render with an empty tag or "latest": the cluster
convention is a pinned, immutable tag (a commit SHA for this app), and an
ImagePullBackOff on an unpinned tag is a worse failure mode than a template
error at install time.
*/}}
{{- define "faster-fixes.imageTag" -}}
{{- $tag := .Values.image.tag -}}
{{- if or (not $tag) (eq $tag "latest") -}}
{{- fail "image.tag must be set to a pinned, non-\"latest\" value (the fork-sha published by the image build workflow)" -}}
{{- end -}}
{{- $tag -}}
{{- end }}

{{/*
An initContainer that blocks the pod until PostgreSQL accepts a TCP
connection on database.host:database.port — the honcho.waitContainers
pattern (homelab/apps/honcho/chart/templates/_helpers.tpl), for a single
dependency instead of two.
*/}}
{{- define "faster-fixes.waitContainers" -}}
{{- if .Values.waitForDependencies.enabled }}
{{- if not .Values.database.host }}
{{- fail "database.host is required when waitForDependencies.enabled=true" }}
{{- end }}
initContainers:
  - name: wait-db
    image: {{ .Values.waitForDependencies.image | quote }}
    imagePullPolicy: IfNotPresent
    command:
      - sh
      - -ec
      - |
        until nc -z {{ .Values.database.host }} {{ .Values.database.port }}; do
          echo "waiting for postgres"
          sleep 5
        done
{{- end }}
{{- end }}

{{/*
envFrom: the whole runtime Secret (OpenTofu-owned), plus any extra sources
the caller adds. No ConfigMap: the chart templates no individual variable.
*/}}
{{- define "faster-fixes.envFrom" -}}
{{- if or .Values.runtimeSecret.enabled .Values.extraEnvFrom }}
envFrom:
  {{- if .Values.runtimeSecret.enabled }}
  - secretRef:
      name: {{ include "faster-fixes.runtimeSecretName" . }}
  {{- end }}
  {{- range .Values.extraEnvFrom }}
  - {{ toYaml . | nindent 4 | trim }}
  {{- end }}
{{- end }}
{{- end }}
