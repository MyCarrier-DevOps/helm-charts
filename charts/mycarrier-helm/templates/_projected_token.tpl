{{/*
Opt-in projected service-account token (global.projectedToken), for pods whose application code exchanges the token
with an external service (labs POCs). Nothing renders while global.projectedToken.audience is empty. The volume is
named labs-projected-token, which neither the bank-vaults volumes nor the chart's own volumes use.
Usage: include "helm.projectedToken.enabled" $
*/}}
{{- define "helm.projectedToken.enabled" -}}
{{- if dig "projectedToken" "audience" "" ((.Values | default dict).global | default dict) }}true{{ end -}}
{{- end -}}

{{- define "helm.projectedToken.volume" -}}
{{- $token := dig "projectedToken" dict ((.Values | default dict).global | default dict) -}}
- name: labs-projected-token
  projected:
    sources:
      - serviceAccountToken:
          audience: {{ $token.audience | quote }}
          expirationSeconds: {{ $token.expirationSeconds | default 3600 | int }}
          path: token
{{- end -}}

{{- define "helm.projectedToken.volumeMount" -}}
{{- $token := dig "projectedToken" dict ((.Values | default dict).global | default dict) -}}
- name: labs-projected-token
  mountPath: {{ $token.mountPath | default "/var/run/secrets/labs/token" }}
  readOnly: true
{{- end -}}
