{{- define "helm.podDebugSidecar" -}}
- name: dotnet-debug-tools
  image: mycarrieracr.azurecr.io/dotnet/tools:24.31.2dfb480
  stdin: true
  tty: true
  imagePullPolicy: IfNotPresent
  securityContext:
    runAsUser: 1001
    runAsGroup: 1001
    privileged: true
    allowPrivilegeEscalation: true
    capabilities:
      add:
      - SYS_PTRACE
  volumeMounts:
  - name: tmp-dir
    mountPath: /tmp
  - name: debug
    mountPath: /debug
{{- end }}

{{- define "helm.podDebugVolumeMount" -}}
- name: debug
  mountPath: /debug
{{- end }}

{{- define "helm.podDebugVolume" -}}
{{- $fullName := include "helm.fullname" . }}
- name: debug
  persistentVolumeClaim:
    claimName: pvc-{{ $fullName }}
{{- end }}

{{/*
helm.debugModeGuard: fails the render when applications.<name>.enableDebugMode is on in prod, data or preprod
(DEVOPS-446). The dotnet-debug-tools sidecar runs privileged with SYS_PTRACE, so it can read the application's memory,
and Kyverno does not stop it: production clusters run its policies in Audit, and require-run-as-non-root passes the
sidecar anyway (runAsUser 1001). preprod runs in the dev cluster, but it is the last stop before prod and runs prod's
configuration, so it is refused too. Both the environment name and the namespace are checked, so neither a
namespaceOverride nor an environment such as prodactive or preprod-saia gets around it. Dev, qa, uat and feature
environments stay allowed. Takes the application context (appName, ctx, and the root).
*/}}
{{- define "helm.debugModeGuard" -}}
{{- $envName := .ctx.defaults.environmentName -}}
{{- $namespace := include "helm.namespace" . -}}
{{- range $name := list $envName $namespace -}}
{{- if or (has (include "helm.testtrigger.clusterClass" $name) (list "prod" "data")) (hasPrefix "preprod" (lower (toString $name))) -}}
{{- fail (printf "application '%s': enableDebugMode is not allowed in environment '%s' (namespace '%s'). Its dotnet-debug-tools sidecar runs privileged with SYS_PTRACE, so the chart refuses it in prod, data and preprod: an environment or namespace whose name starts with prod, data or preprod. Remove applications.%s.enableDebugMode from these values; it stays allowed in dev, qa, uat and feature environments." $.appName $envName $namespace $.appName) -}}
{{- end -}}
{{- end -}}
{{- end -}}
