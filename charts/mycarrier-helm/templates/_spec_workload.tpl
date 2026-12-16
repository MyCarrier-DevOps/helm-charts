{{- /* Shared by the Deployment and the Rollout so the two workloads never drift: the Deployment-to-Rollout switch
       moves running pods from one to the other, so their replica count and pod template must match. */ -}}

{{- /* The replica count when no HPA/KEDA autoscaler manages the workload. */ -}}
{{- define "helm.specs.replicas" -}}
{{- $envScaling := include "helm.envScaling" . }}
{{- if eq "0" $envScaling }}
{{- if hasPrefix "feature" $.Values.environment.name }}
{{- if not (kindIs "invalid" .application.replicas) }}
replicas: {{ .application.replicas }}
{{- else }}
replicas: 1
{{- end }}
{{- else if eq "dev" $.Values.environment.name }}
{{- if not (kindIs "invalid" .application.replicas) }}
replicas: {{ .application.replicas }}
{{- else }}
replicas: 1
{{- end }}
{{- else }}
{{- if not (kindIs "invalid" .application.replicas) }}
replicas: {{ .application.replicas }}
{{- else }}
replicas: 2
{{- end }}
{{- end }}
{{- else }}
{{- if hasPrefix "feature" $.Values.environment.name }}
replicas: {{ .application.replicas | default 1 }}
{{- else if eq "dev" $.Values.environment.name }}
replicas: {{ .application.replicas | default 1 }}
{{- else if not (kindIs "invalid" .application.replicas) }}
replicas: {{ .application.replicas }}
{{- else }}
replicas: 2
{{- end }}
{{- end }}
{{- end -}}

{{- /* The pod template (spec.template) of the Deployment and of a Rollout that has its own template. */ -}}
{{- define "helm.specs.podTemplate" -}}
{{- $fullName := include "helm.fullname" . }}
{{- $ctx := .ctx -}}
{{- if not $ctx -}}
  {{- $ctx = include "helm.context" . | fromJson -}}
{{- end -}}
{{- $imagePullSecret := $ctx.chartDefaults.imagePullSecret -}}
{{- $rawEnvironmentName := $.Values.environment.name | default "dev" -}}
{{- $computedEnvironmentName := ternary "uat" $rawEnvironmentName (eq $rawEnvironmentName "preprod") -}}
template:
  metadata:
    labels:
      {{ include "helm.labels.dependencies" . | indent 6 | trim }}
      {{ include "helm.labels.standard" . | indent 6 | trim }}
      {{ include "helm.labels.version" . | indent 6 | trim }}
      {{ include "helm.otel.labels" $ | indent 6 | trim }}
      {{ include "helm.labels.custom" . | indent 6 | trim }}
    annotations:
      {{ include "helm.annotations.vault" $ | indent 6 | trim }}
      {{ include "helm.annotations.istio" . | indent 6 | trim }}
      {{ include "helm.annotations.gateway" . | indent 6 | trim }}
      {{ include "helm.otel.annotations" $ | indent 6 | trim }}
      {{/* Istio/gateway annotations are reserved: application.istioDisabled, networking.istio.enabled,
           and service.istioDisabled are the supported per-workload knobs for opting out of Istio sidecar
           injection / the gateway annotation (see helm.annotations.istio / helm.annotations.gateway).
           Allowing application.annotations to override sidecar.istio.io/inject, proxy.istio.io/config,
           or mycarrier.io/gateway is therefore redundant and was closing over a duplicate-key defect
           (last-key-wins on the rendered YAML, silently skipped by scanners). */}}
      {{- $reserved := merge (dict) (include "helm.annotations.vault" $ | fromYaml) (include "helm.annotations.istio" . | fromYaml) (include "helm.annotations.gateway" . | fromYaml) (include "helm.otel.annotations" $ | fromYaml) }}
      {{- $extra := include "helm.annotations.userExtra" (dict "reserved" $reserved "user" .application.annotations) }}
      {{- if $extra }}
      {{ $extra | indent 6 | trim }}
      {{- end }}
  spec:
    {{ include "helm.podDefaultAffinity" . | indent 4 | trim }}
    {{ include "helm.podSecurityContext" $ | indent 4 | trim }}
    {{ include "helm.podDefaultToleration" $ | indent 4 | trim }}
    {{ include "helm.podDefaultNodeSelector" . | indent 4 | trim }}
    {{ include "helm.podDefaultPriorityClassName" . | indent 4 | trim }}
    {{- with .application.serviceAccount }}
    serviceAccountName: {{ .name | default $fullName }}
    {{- end }}
    terminationGracePeriodSeconds: {{ .application.terminationGracePeriodSeconds | default "10" }}
    {{- with .application.initContainers }}
    initContainers:
    {{- range . }}
      - name: {{ .name }}
        image: "{{ .image }}:{{ .tag | default $.Chart.AppVersion }}"
        command: {{ .command }}
        args:
          {{- toYaml .args | nindent 10 }}
        env:
          {{ include "helm.lang.vars" $ | indent 10 | trim }}
          {{- with include "helm.redis.encryptionEnabled.env" (dict "root" $ "initEnv" .env) }}
          {{ . | indent 10 | trim }}
          {{- end }}
          {{- with include "helm.mongodb.env" (dict "root" $ "env" .env) }}
          {{ . | indent 10 | trim }}
          {{- end }}
          {{ include "helm.otel.env" (merge (dict "otelUserEnv" .env) $) | indent 10 | trim }}
          {{ include "helm.vault" $ | indent 10 | trim }}
        {{- /* helm.lang.vars re-injects the KeyVault_* keys, so they are stripped unless language secrets are off */}}
        {{- $initOmit := list "ComputedEnvironmentName" "ActiveOffloads" }}
        {{- if not $.Values.global.disableLanguageSecrets }}
        {{- $initOmit = concat $initOmit (list "KeyVault_RedisConnection" "Auth_KeyVault_RedisConnection" "KeyVault_IsActive" "KeyVault_SplitIoProxyApiKey" "KeyVault_SplitIoProxyUrl") }}
        {{- if and (eq (lower (toString $.Values.global.language)) "csharp") (dig "dependencies" "redis" false $.Values.global) }}
        {{- $initOmit = concat $initOmit (list "Redis_Encryption_SharedKeys" "Redis_Encryption_ServiceKeys") }}
        {{- end }}
        {{- end }}
        {{- range $key, $value := (.env | default dict) }}
        {{- if not (has $key $initOmit) }}
          - name: "{{ $key }}"
            value: "{{ $value }}"
        {{- end }}
        {{- end }}
        {{ include "helm.containerSecurityContext" $ | indent 8 | trim }}
        volumeMounts:
          - name: tmp-dir
            mountPath: /tmp
    {{- end }}
    {{- end }}
    containers:
      - name: {{ .appName | default $fullName | lower | trunc 63 }}
        image: "{{ .application.image.registry }}/{{ .application.image.repository }}:{{ .application.image.tag }}"
        {{ if .application.command }}command: {{ .application.command }}{{- end }}
        {{ if .application.args }}args: {{ .application.args | default "" }}{{- end }}
        imagePullPolicy: {{ .application.pullPolicy | default "IfNotPresent" }}
        {{- $preStopSleep := dig "lifecycle" "preStopSleepSeconds" 5 .application }}
        {{- if $preStopSleep }}
        lifecycle:
          preStop:
            exec:
              command: ["sh", "-c", "sleep {{ $preStopSleep }}"]
        {{- end }}
        {{- if .application.ports }}
        ports:
          {{- range $key, $value := .application.ports }}
          - name: {{ $key | lower }}
            containerPort: {{ $value }}
            protocol: TCP
          {{- end }}
        {{- end }}
        {{- if dig "probes" "enableLiveness" true .application }}
        {{- if and (dig "probes" false .application) (dig "livenessProbe" false .application.probes) }}
        livenessProbe:
          {{ toYaml .application.probes.livenessProbe | indent 10 | trim }}
        {{- else }}
        {{ include "helm.defaultLivenessProbe" . | indent 8 | trim }}
        {{- end }}
        {{- end }}
        {{- if dig "probes" "enableReadiness" true .application }}
        {{- if and (dig "probes" false .application) (dig "readinessProbe" false .application.probes) }}
        readinessProbe:
          {{ toYaml .application.probes.readinessProbe | indent 10 | trim }}
        {{- else }}
        {{ include "helm.defaultReadinessProbe" . | indent 8 | trim }}
        {{- end }}
        {{- end }}
        {{- if dig "probes" "enableStartup" true .application }}
        {{- if and (dig "probes" false .application) (dig "startupProbe" false .application.probes) }}
        startupProbe:
          {{ toYaml .application.probes.startupProbe | indent 10 | trim }}
        {{- else }}
        {{ include "helm.defaultStartupProbe" . | indent 8 | trim }}
        {{- end }}
        {{- end }}
        env:
          {{ include "helm.lang.vars" $ | indent 10 | trim }}
          {{- with include "helm.redis.encryptionEnabled.env" (dict "root" $) }}
          {{ . | indent 10 | trim }}
          {{- end }}
          {{- with include "helm.mongodb.env" (dict "root" $ "env" (merge (dict) (.application.env | default dict) ($.Values.global.env | default dict))) }}
          {{ . | indent 10 | trim }}
          {{- end }}
          {{ include "helm.otel.env" $ | indent 10 | trim }}
          {{ include "helm.vault" $ | indent 10 | trim }}
          - name: "ComputedEnvironmentName"
            value: "{{ $computedEnvironmentName }}"
          {{ include "helm.application.env" . | indent 10 | trim }}
        {{- if or $.Values.configmap $.Values.useSecret }}
        envFrom:
          {{- if $.Values.configmap }}
          - configMapRef:
              name: "{{ $fullName }}"
          {{- end }}
          {{- if $.Values.useSecret }}
          - secretRef:
              name: "{{ $fullName }}-secret"
          {{- end }}
        {{- end }}
        {{ include "helm.resources" . | indent 8 | trim }}
        {{ include "helm.containerSecurityContext" $ | indent 8 | trim }}
        volumeMounts:
          - name: tmp-dir
            mountPath: /tmp
          {{ if .application.enableDebugMode }}{{ include "helm.podDebugVolumeMount" . | indent 10 | trim }}{{ end }}
          {{ include "helm.otel.volumeMounts" $ | indent 10 | trim }}
          {{- if include "helm.projectedToken.enabled" $ }}
          {{ include "helm.projectedToken.volumeMount" $ | indent 10 | trim }}
          {{- end }}
          {{- if $.Values.secrets.mounted }}
          {{ include "helm.secretVolumeMounts" $ | indent 10 | trim -}}
          {{- end }}
        {{- if .application.volumes }}
          {{- range .application.volumes }}
          - name: {{ .name }}
            mountPath: {{ .mountPath }}
            {{- if .subPath }}
            subPath: {{ .subPath }}
            {{- end }}
          {{- end }}
        {{- end }}
      {{ if .application.enableDebugMode }}{{ include "helm.podDebugSidecar" . | indent 6 | trim }} {{ end }}
    volumes:
      - name: tmp-dir
        emptyDir: {}
      {{ include "helm.otel.volumes" $ | indent 6 | trim }}
      {{- if include "helm.projectedToken.enabled" $ }}
      {{ include "helm.projectedToken.volume" $ | indent 6 | trim }}
      {{- end }}
      {{- if $.Values.secrets.mounted }}
      {{ include "helm.secretVolumes" $ | indent 6 | trim -}}
      {{- end }}
    {{- /* The debug volume is not tied to application.volumes: both containers mount it whenever debug mode is on. */}}
    {{- if .application.enableDebugMode }}
      {{ include "helm.podDebugVolume" . | indent 6 | trim }}
    {{- end }}
    {{- if .application.volumes }}
      {{- range .application.volumes }}
      - name: {{ .name }}
        {{ if ( or (and ( .kind ) (eq (.kind | lower) "emptydir")) (not .kind)) }}emptyDir: {}{{- end }}
      {{- end }}
    {{- end }}
    imagePullSecrets:
      - name: {{ .application.pullSecret | default $imagePullSecret }}
{{- end -}}
