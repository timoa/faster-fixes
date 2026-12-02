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
The image reference, pinned by digest rather than by tag: the image build
workflow has observed the same commit produce two different digests on
separate runs (layer timestamps), so a tag alone is not trustworthy. Refuses
to render without a well-formed "sha256:<hex>" value — an ImagePullBackOff
on a missing pin is a worse failure mode than a template error at install
time.
*/}}
{{- define "faster-fixes.image" -}}
{{- $digest := .Values.image.digest -}}
{{- if not $digest -}}
{{- fail "image.digest is required (a sha256:<hex> digest published by the image build workflow) — the chart pins by digest, not by tag" -}}
{{- end -}}
{{- if not (hasPrefix "sha256:" $digest) -}}
{{- fail (printf "image.digest %q does not look like a digest (expected \"sha256:<hex>\")" $digest) -}}
{{- end -}}
{{- printf "%s@%s" .Values.image.repository $digest -}}
{{- end }}

{{/*
An initContainer that blocks the pod until PostgreSQL accepts a TCP
connection on database.host:database.port — the honcho.waitContainers
pattern (homelab/apps/honcho/chart/templates/_helpers.tpl), for a single
dependency instead of two.

Pod Security "restricted" checks allowPrivilegeEscalation and
capabilities.drop on every container, including this initContainer.
Neither field is inherited from podSecurityContext, so wait-db has to
set the same securityContext as the app container. Without it, admission
rejects the pod in a namespace that enforces restricted.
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
    securityContext:
      {{- toYaml .Values.securityContext | nindent 6 }}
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
