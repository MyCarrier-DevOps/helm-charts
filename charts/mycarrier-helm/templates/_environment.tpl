{{- define "helm.envType" -}}
{{- $envName := "" }}
{{- if .Values }}
  {{- if .Values.environment }}
    {{- if .Values.environment.name }}
      {{- $envName = .Values.environment.name }}
    {{- else }}
      {{- $envName = "dev" }}
    {{- end }}
  {{- else }}
    {{- $envName = "dev" }}
  {{- end }}
{{- else }}
  {{- $envName = "dev" }}
{{- end }}

{{- if has $envName (list "dev" "preprod" "prod") }}
{{- printf "standard" }}
{{- else }}
{{- printf "standard" }}
{{- /* printf "ephemeral" */}}
{{- end }}
{{- end -}}

{{- define "helm.envDependency" -}}
{{- $envType := (include "helm.envType" . ) }}
{{- if eq $envType "ephemeral" }}
{{- if and .Values.globalEnv .Values.globalEnv.dependencyenv }}
{{- .Values.globalEnv.dependencyenv }}
{{- else }}
{{- printf "dev" }}
{{- end }}
{{- else }}
{{- $envName := "" }}
{{- if .Values }}
  {{- if .Values.environment }}
    {{- if .Values.environment.name }}
      {{- $envName = .Values.environment.name }}
    {{- else }}
      {{- $envName = "dev" }}
    {{- end }}
  {{- else }}
    {{- $envName = "dev" }}
  {{- end }}
{{- else }}
  {{- $envName = "dev" }}
{{- end }}
{{- $envName }}
{{- end }}
{{- end -}}

{{- define "helm.metaEnvironment" -}}
{{- $envName := "" }}
{{- if .Values }}
  {{- if .Values.environment }}
    {{- if .Values.environment.name }}
      {{- $envName = .Values.environment.name }}
    {{- else }}
      {{- $envName = "dev" }}
    {{- end }}
  {{- else }}
    {{- $envName = "dev" }}
  {{- end }}
{{- else }}
  {{- $envName = "dev" }}
{{- end }}

{{- if hasPrefix "feature" $envName }}
{{- printf "dev" -}}
{{- else }}
{{- $envName }}
{{- end }}
{{- end -}}

{{/*
Helper to get the environment header value for routing.
- For preprod environment, returns a regex pattern matching "preprod", "uat", or "qa"
- For feature environments, the actual environment name is used (e.g., "feature20")
- For other environments, the meta environment is used (prod, dev)
*/}}
{{- define "helm.environmentHeaderValue" -}}
{{- $envName := .Values.environment.name -}}
{{- $metaenv := include "helm.metaEnvironment" . -}}
{{- if eq $metaenv "preprod" -}}
{{- printf "^(preprod|uat|qa)$" -}}
{{- else if hasPrefix "feature" $envName -}}
{{- $envName -}}
{{- else -}}
{{- $metaenv -}}
{{- end -}}
{{- end -}}

{{/*
Helper to determine if the environment header should use regex matching.
Returns "true" for preprod (which accepts preprod/uat/qa), "false" otherwise.
*/}}
{{- define "helm.environmentHeaderIsRegex" -}}
{{- $metaenv := include "helm.metaEnvironment" . -}}
{{- if eq $metaenv "preprod" -}}
{{- printf "true" -}}
{{- else -}}
{{- printf "false" -}}
{{- end -}}
{{- end -}}

{{/*
Helper to determine if the environment is a "simple" environment (prod or preprod).
Simple environments don't require complex header-based routing with withoutHeaders fallbacks.
They use a straightforward default route without header matching requirements.
*/}}
{{- define "helm.isSimpleEnvironment" -}}
{{- $metaenv := include "helm.metaEnvironment" . -}}
{{- if or (eq $metaenv "prod") (eq $metaenv "preprod") -}}
{{- printf "true" -}}
{{- else -}}
{{- printf "false" -}}
{{- end -}}
{{- end -}}

{{/*
Renders the merged env block for an application container.
Combines .Values.global.env and .application.env into a single, deduplicated set,
where keys defined on the application override matching keys from global.
Keys managed by other helpers (otel/computed) are stripped from both sources so
they cannot be redefined here.
The KeyVault_* keys are ONLY stripped for csharp apps, because the
`helm.lang.vars.csharp` helper re-injects them and only emits when
`.Values.global.language == "csharp"` and `.Values.global.disableLanguageSecrets` is
not set. For non-csharp apps (e.g. nodejs), or with language secrets disabled, nothing
re-injects them, so they must pass through from global.env / application.env.

KeyVault_IsActive, KeyVault_SplitIoProxyApiKey and KeyVault_SplitIoProxyUrl are
injected unconditionally inside the csharp lang.vars block, so they are always
stripped for csharp. The redis keys (KeyVault_RedisConnection /
Auth_KeyVault_RedisConnection / Redis_Encryption_SharedKeys / Redis_Encryption_ServiceKeys) are ONLY re-injected by lang.vars when
`.Values.global.dependencies.redis` is true, so it is only stripped in that case.
Stripping it when redis is off would silently delete a user-supplied value with
nothing to re-inject it.

Usage: {{ include "helm.application.env" . | indent <N> | trim }}
where the call-site dot exposes both `.Values.global.env` and `.application.env`.
*/}}
{{- define "helm.application.env" -}}
{{- $omitKeys := list "ComputedEnvironmentName" "ActiveOffloads" -}}
{{- if and (eq (lower (toString $.Values.global.language)) "csharp") (not $.Values.global.disableLanguageSecrets) -}}
{{- $omitKeys = concat $omitKeys (list "KeyVault_IsActive" "KeyVault_SplitIoProxyApiKey" "KeyVault_SplitIoProxyUrl") -}}
{{- if dig "dependencies" "redis" false $.Values.global -}}
{{- $omitKeys = concat $omitKeys (list "KeyVault_RedisConnection" "Auth_KeyVault_RedisConnection" "Redis_Encryption_SharedKeys" "Redis_Encryption_ServiceKeys") -}}
{{- end -}}
{{- end -}}
{{- $merged := dict -}}
{{- with $.Values.global.env -}}
{{- range $k, $v := . -}}
{{- if not (has $k $omitKeys) -}}
{{- $_ := set $merged $k $v -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- if and .application.env (not (kindIs "invalid" .application.env)) -}}
{{- range $k, $v := .application.env -}}
{{- if not (has $k $omitKeys) -}}
{{- $_ := set $merged $k $v -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- range $key, $value := $merged }}
{{ include "helm.env.entry" (dict "name" $key "value" $value "root" $) }}
{{- end -}}
{{- end -}}

{{/*
One env list entry from a user-set value: a string (rendered through tpl against .root), or a map that holds a
value, a valueFrom, or the body of a valueFrom.
*/}}
{{- define "helm.env.entry" -}}
- name: "{{ .name }}"
  {{- if kindIs "map" .value }}
  {{- if or (hasKey .value "valueFrom") (hasKey .value "value") }}
  {{ toYaml .value | indent 2 | trim }}
  {{- else }}
  valueFrom:
    {{ toYaml .value | indent 4 | trim }}
  {{- end }}
  {{- else }}
  value: "{{ tpl (toString .value) .root }}"
  {{- end }}
{{- end -}}

{{/*
Redis_Encryption_Enabled, the consumer's on/off switch: a Vault default under the conditions helm.lang.vars.csharp
uses for the Redis_Encryption_* keys. Unlike those keys, the chart does not own this name. A value the user sets
wins, so no omit list drops it and the default renders only when nothing else sets the name.

Call it next to helm.lang.vars with (dict "root" $), and add "initEnv" <the init container's env> for an init
container. global.env and application.env do not reach an init container, so for this one name it renders their
value in place of the default: a value set once covers the whole pod. A main container already gets that value
from helm.application.env, and every container gets a secrets.individual entry from helm.vault.
*/}}
{{- define "helm.redis.encryptionEnabled.env" -}}
{{- $name := "Redis_Encryption_Enabled" -}}
{{- $root := .root -}}
{{- $global := $root.Values.global -}}
{{- if and (eq $global.language "csharp") (not $global.disableLanguageSecrets) $global.dependencies.redis -}}
{{- $ownEnv := .initEnv | default dict -}}
{{- $fromVault := false -}}
{{- range (dig "individual" list ($root.Values.secrets | default dict)) -}}
{{- if eq (toString .envVarName) $name -}}
{{- $fromVault = true -}}
{{- end -}}
{{- end -}}
{{- if not (or $fromVault (hasKey $ownEnv $name)) -}}
{{- /* application.env wins over global.env, as in helm.application.env */ -}}
{{- $appEnv := $root.application.env | default dict -}}
{{- $userEnv := ternary $appEnv ($global.env | default dict) (hasKey $appEnv $name) -}}
{{- if not (hasKey $userEnv $name) -}}
- name: {{ $name }}
  value: "vault:secrets/data/{{ include "helm.metaEnvironment" $root }}/shared/redisencryptionenabled#value"
{{- else if hasKey . "initEnv" -}}
{{ include "helm.env.entry" (dict "name" $name "value" (get $userEnv $name) "root" $root) }}
{{- end -}}
{{- end -}}
{{- end -}}
{{- end -}}
