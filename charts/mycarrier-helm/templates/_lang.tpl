{{- define "helm.lang.vars.csharp" -}}
{{- $metaenv := (include "helm.metaEnvironment" . ) }}
{{- if eq $metaenv "dev" }}
- name: Auth_CustomerService_BaseUrl
  value: "vault:secrets/data/dev/shared/auth_customerservice_baseurl#value"
- name: Auth_IdentityApiKey_BaseUrl
  value: "vault:secrets/data/dev/shared/auth_identityapikey_baseurl#value"
- name: Auth_MyCarrierCustomer_BaseUrl
  value: "vault:secrets/data/dev/shared/auth_mycarriercustomer_baseurl#value"
- name: Auth_MyCarrierApi_BaseUrl
  value: "vault:secrets/data/dev/shared/auth_mycarrierapi_baseurl#value"
- name: Auth_UserService_BaseUrl
  value: "vault:secrets/data/dev/shared/auth_userservice_baseurl#value"
- name: MyCarrierSqlConnections
  value: "vault:secrets/data/dev/shared/MyCarrierSqlConnections#value"
- name: AuthEnvironment
  value: "Development"
- name: Auth_Environment
  value: "Development"
- name: Auth_StrivacityIdentityStore_EnvironmentMapping
  value: "vault:secrets/data/dev/shared/Auth_StrivacityIdentityStore_EnvironmentMapping#value"
{{- end }}
{{- if eq $metaenv "preprod" }}
- name: Auth_CustomerService_BaseUrl
  value: "vault:secrets/data/preprod/shared/auth_customerservice_baseurl#value"
- name: Auth_IdentityApiKey_BaseUrl
  value: "vault:secrets/data/preprod/shared/auth_identityapikey_baseurl#value"
- name: Auth_MyCarrierCustomer_BaseUrl
  value: "vault:secrets/data/preprod/shared/auth_mycarriercustomer_baseurl#value"
- name: Auth_MyCarrierApi_BaseUrl
  value: "vault:secrets/data/preprod/shared/auth_mycarrierapi_baseurl#value"
- name: Auth_UserService_BaseUrl
  value: "vault:secrets/data/preprod/shared/auth_userservice_baseurl#value"
- name: MyCarrierSqlConnections
  value: "vault:secrets/data/preprod/shared/MyCarrierSqlConnections#value"
- name: AuthEnvironment
  value: "PreProd"
- name: Auth_Environment
  value: "PreProd"
- name: production_tenants
  value: "vault:secrets/data/preprod/shared/production_tenants#value"
- name: Auth_StrivacityIdentityStore_EnvironmentMapping
  value: "vault:secrets/data/preprod/shared/Auth_StrivacityIdentityStore_EnvironmentMapping#value"
{{- end }}
{{- if eq $metaenv "prod" }}
- name: Auth_CustomerService_BaseUrl
  value: "vault:secrets/data/prod/shared/auth_customerservice_baseurl#value"
- name: Auth_IdentityApiKey_BaseUrl
  value: "vault:secrets/data/prod/shared/auth_identityapikey_baseurl#value"
- name: Auth_MyCarrierCustomer_BaseUrl
  value: "vault:secrets/data/prod/shared/auth_mycarriercustomer_baseurl#value"
- name: Auth_MyCarrierApi_BaseUrl
  value: "vault:secrets/data/prod/shared/auth_mycarrierapi_baseurl#value"
- name: Auth_UserService_BaseUrl
  value: "vault:secrets/data/prod/shared/auth_userservice_baseurl#value"
- name: MyCarrierSqlConnections
  value: "vault:secrets/data/prod/shared/MyCarrierSqlConnections#value"
- name: AuthEnvironment
  value: "Production"
- name: Auth_Environment
  value: "Production"
- name: production_tenants
  value: "vault:secrets/data/prod/shared/production_tenants#value"
- name: Auth_StrivacityIdentityStore_EnvironmentMapping
  value: "vault:secrets/data/prod/shared/Auth_StrivacityIdentityStore_EnvironmentMapping#value"
{{- end }}
{{- if .Values.global.dependencies.mongodb }}
- name: KeyVault_MongoConnection
  value: "MongoConnection_{{ $metaenv }}"
- name: KeyVaultMongoConnection
  value: "MongoConnection_{{ $metaenv }}"
- name: MongoConnection_{{ $metaenv }}
{{- if include "helm.mongodb.enabled" . }}
  valueFrom:
    secretKeyRef:
      name: {{ include "helm.mongodb.name" . }}-connection
      key: connectionString
{{- else }}
  value: "vault:secrets/data/{{ $metaenv }}/{{ .Values.global.appStack | lower }}/shared/mongodb-{{ .Values.global.appStack | lower }}-{{ $metaenv }}#value"
{{- end }}
{{- end }}
{{- if .Values.global.dependencies.redpanda }}
- name: redpanda_bootstrapservers
  value: "vault:secrets/data/{{ $metaenv }}/shared/redpanda_bootstrapservers#value"
- name: redpanda_saslusername
  value: "vault:secrets/data/{{ $metaenv }}/shared/redpanda_saslusername#value"
- name: redpanda_saslpassword
  value: "vault:secrets/data/{{ $metaenv }}/shared/redpanda_saslpassword#value"
{{- end }}
{{- if .Values.global.dependencies.elasticsearch }}
- name: KeyVault_ElasticSearch
  value: "ElasticSearchApiKey_{{ .Values.global.appStack | title }}_{{ $metaenv | title }}"
- name: ElasticSearchApiKey_{{ .Values.global.appStack | title }}_{{ $metaenv | title }}
  value: "vault:secrets/data/{{ $metaenv }}/{{ .Values.global.appStack | lower }}/shared/elasticsearchapikey-{{ .Values.global.appStack | lower }}-{{ $metaenv }}#value"
{{- if eq $metaenv "prod" }}
- name: ElasticSearch_Url
  value: "https://c64e43ba7ea74be2b5d36dd233d427f5.eastus.azure.elastic-cloud.com:443"
{{- else }}
- name: ElasticSearch_Url
  value: "https://c073a0b068f34d408d23c5ab2a28f852.eastus2.azure.elastic-cloud.com:443"
{{- end }}
{{- end }}
{{- if .Values.global.dependencies.redis }}
- name: Auth_KeyVault_RedisConnection
  value: "RedisConnection{{ $metaenv | title }}"
- name: KeyVault_RedisConnection
  value: "RedisConnection{{ $metaenv | title }}"
- name: RedisConnection{{ $metaenv | title }}
  value: "vault:secrets/data/{{ $metaenv }}/shared/redisconnection{{ $metaenv }}#value"
- name: Redis_Encryption_SharedKeys
  value: "vault:secrets/data/{{ $metaenv }}/shared/redisencryptionkeys#value"
- name: Redis_Encryption_ServiceKeys
  value: "vault:secrets/data/{{ $metaenv }}/{{ .Values.global.appStack | lower }}/shared/redisencryptionkeys#value"
{{- end }}
{{- if .Values.global.dependencies.azureservicebus }}
- name: ServiceBusNamespace
  value: "inf-{{ $metaenv }}-servicebus.servicebus.windows.net"
- name: ServiceBusFullyQualifiedNamespace
  value: "inf-{{ $metaenv }}-servicebus.servicebus.windows.net"
- name: ServiceBusConnectionNamespace
  value: "inf-{{ $metaenv }}-servicebus.servicebus.windows.net"
{{- end }}
{{- if .Values.global.dependencies.loadsure }}
- name: KeyVault_LoadsureClaimsToken
  value: "LoadsureClaimsToken_{{ $metaenv }}"
- name: KeyVault_LoadsureToken
  value: "LoadsureToken_{{ $metaenv }}"
- name: LoadsureClaimsToken_{{ $metaenv }}
  value: "vault:secrets/data/{{ $metaenv }}/{{ .Values.global.appStack | lower }}/shared/loadsureclaimstoken-{{ $metaenv }}#value"
- name: LoadsureToken_{{ $metaenv }}
  value: "vault:secrets/data/{{ $metaenv }}/{{ .Values.global.appStack | lower }}/shared/loadsuretoken-{{ $metaenv }}#value"
{{- end }}
{{- if .Values.global.dependencies.chargify }}
- name: KeyVault_MaxioApiKey
  value: "ChargifyApiKey_{{ $metaenv }}"
- name: Maxio_BaseAddress
  value: "ChargifyBaseUrl_{{ $metaenv }}"
- name: ChargifyApiKey_{{ $metaenv }}
  value: "vault:secrets/data/{{ $metaenv }}/{{ .Values.global.appStack | lower }}/shared/chargifyapikey-{{ $metaenv }}#value"
- name: ChargifyBaseUrl_{{ $metaenv }}
  value: "vault:secrets/data/{{ $metaenv }}/{{ .Values.global.appStack | lower }}/shared/chargifybaseurl-{{ $metaenv }}#value"
{{- end }}
- name: Analytics_Broker_Topic_Name
  value: "mc-{{ .Values.global.appStack | lower }}-analytics-{{ $metaenv }}"
- name: Auth_BasicCredentialUrl
  value: "https://app-common-basiccredential-{{ $metaenv }}-api.azurewebsites.net/"
- name: CustomerCredentialUrl
  value: "https://app-common-basiccredential-{{ $metaenv }}-api.azurewebsites.net/"
- name: SplitIo_ApiKey
  value: "vault:secrets/data/{{ $metaenv }}/shared/SplitIo_ApiKey#value"
- name: mycarrier_jwt_secret
  value: "vault:secrets/data/{{ $metaenv }}/shared/mycarrier_jwt_secret#value"
- name: KeyVault_SplitIoProxyApiKey
  value: "SplitIoProxyApiKey_{{ $metaenv }}"
- name: SplitIoProxyApiKey_{{ $metaenv }}
  value: "vault:secrets/data/{{ $metaenv }}/shared/splitioproxyapikey-{{ $metaenv }}#value"
- name: splitioproxyurl_k8s_{{ $metaenv }}
  value: "vault:secrets/data/{{ $metaenv }}/shared/splitioproxyurl-k8s-{{ $metaenv }}#value"
- name: Auth_KeyVault_SplitIoProxyApiKey
  value: "SplitIoProxyApiKey-{{ $metaenv }}"
- name: Auth_KeyVault_SplitIoProxyUrl
  value: "SplitIoProxyUrl-{{ $metaenv }}"
- name: KeyVault_SplitIoProxyUrl
  value: "SplitIoProxyUrl_{{ $metaenv }}"
- name: SplitIoProxyUrl_{{ $metaenv }}
  value: "vault:secrets/data/{{ $metaenv }}/shared/splitioproxyurl-{{ $metaenv }}#value"
- name: Auth_KeyVault_StrivacityBaseUrl
  value: "StrivacityBaseUrl_{{ $metaenv }}"
- name: KeyVault_StrivacityBaseUrl
  value: "StrivacityBaseUrl_{{ $metaenv }}"
- name: StrivacityBaseUrl_{{ $metaenv }}
  value: "vault:secrets/data/{{ $metaenv }}/shared/strivacitybaseurl-{{ $metaenv }}#value"
- name: Auth_KeyVault_StrivacityApiKey
  value: "StrivacityApiKey_{{ $metaenv }}"
- name: KeyVault_StrivacityApiKey
  value: "StrivacityApiKey_{{ $metaenv }}"
- name: StrivacityApiKey_{{ $metaenv }}
  value: "vault:secrets/data/{{ $metaenv }}/shared/strivacityapikey-{{ $metaenv }}#value"
- name: Auth_KeyVault_StrivacityApiSecret
  value: "StrivacityApiSecret_{{ $metaenv }}"
- name: KeyVault_StrivacityApiSecret
  value: "StrivacityApiSecret_{{ $metaenv }}"
- name: StrivacityApiSecret_{{ $metaenv }}
  value: "vault:secrets/data/{{ $metaenv }}/shared/strivacityapisecret-{{ $metaenv }}#value"
- name: Auth_KeyVault_StrivacityIdentityStore
  value: "StrivacityIdentityStore_{{ $metaenv }}"
- name: KeyVault_StrivacityIdentityStore
  value: "StrivacityIdentityStore_{{ $metaenv }}"
- name: StrivacityIdentityStore_{{ $metaenv }}
  value: "vault:secrets/data/{{ $metaenv }}/shared/strivacityidentitystore-{{ $metaenv }}#value"
- name: Auth_KeyVault_StrivacityApiAudience
  value: "StrivacityApiAudience_{{ $metaenv }}"
- name: KeyVault_StrivacityApiAudience
  value: "StrivacityApiAudience_{{ $metaenv }}"
- name: StrivacityApiAudience_{{ $metaenv }}
  value: "vault:secrets/data/{{ $metaenv }}/shared/strivacityapiaudience-{{ $metaenv }}#value"
- name: Auth_KeyVault_StrivacityInviteClientId
  value: "StrivacityInviteClientId_{{ $metaenv }}"
- name: KeyVault_StrivacityInviteClientId
  value: "StrivacityInviteClientId_{{ $metaenv }}"
- name: StrivacityInviteClientId_{{ $metaenv }}
  value: "vault:secrets/data/{{ $metaenv }}/shared/strivacityinviteclientid-{{ $metaenv }}#value"
- name: Auth_StrivacityJwtIssuer
  value: "vault:secrets/data/{{ $metaenv }}/shared/strivacityjwtissuer#value"
- name: KeyVault_AllowAnonymousKey
  value: "allowanonymouskey_{{ $metaenv }}"
- name: allowanonymouskey_{{ $metaenv }}
  value: "vault:secrets/data/{{ $metaenv }}/shared/allowanonymouskey-{{ $metaenv }}#value"
- name: SplitCommonUser
  value: "appstackuser@mycarrier.io"
- name: Auth_SplitCommonUser
  value: "appstackuser@mycarrier.io"
- name: KeyVault_IsActive
  value: "false"
{{- end -}}
{{- define "helm.lang.vars.js" -}}
{{- $metaenv := (include "helm.metaEnvironment" . ) }}
{{- if eq $metaenv "dev" }}
{{- end }}
{{- if eq $metaenv "preprod" }}
{{- end }}
{{- if eq $metaenv "prod" }}
{{- end }}
{{- end -}}

{{- define "helm.lang.vars" -}}
{{- $csharp := (include "helm.lang.vars.csharp" . ) }}
{{- if and (eq .Values.global.language "csharp") (not .Values.global.disableLanguageSecrets) }}
{{ include "helm.lang.vars.csharp" . }}
{{- end }}
{{- end -}}

{{/* Language-specific endpoint definitions
Returns YAML array that can be converted to Go data structures with fromYamlArray
Expects context with: .Values, .fullName, .application
*/}}
{{- define "helm.lang.endpoint.list" -}}
{{- $disableDefaults := dig "networking" "istio" "disableDefaultEndpoints" false .application -}}
{{- if and (eq .Values.global.language "csharp") (not $disableDefaults) -}}
- kind: "exact"
  match: "/liveness"
- kind: "exact"
  match: "/health"
{{- if contains "api" (.fullName | lower) }}
- kind: "prefix"
  match: "/api"
{{- end }}
{{- /* Swagger is intentionally reachable on dev/feature environments only. It must stay
       unreachable on preprod and prod, which is why this is gated on the dev metaenv. */ -}}
{{- if eq (include "helm.metaEnvironment" .) "dev" }}
- kind: "prefix"
  match: "/swagger"
{{- end -}}
{{- end -}}
{{- end -}}

{{/*
Standard alerts per language: every standard alert's default settings (see ALERTS.md). helm.lang.alerts returns
them for global.language; a language without an entry has no standard alerts. alerts.standard overrides them.
*/}}
{{- define "helm.lang.alerts.csharp" -}}
serverErrorRatio:
  enabled: true
  severity: sev1
  threshold: 30
  for: 5m
clientErrorRatio:
  enabled: true
  severity: sev2
  threshold: 30
  for: 5m
serverErrorCount:
  enabled: true
  severity: sev3
  threshold: 5
  for: 5m
http503Returned:
  enabled: true
  severity: sev1
  threshold: 0
  for: 0m
  probePaths:
    - /liveness
    - /health
    - /healthz
    - /readiness
    - /startup
    - /smc3-health
http503Received:
  enabled: true
  severity: sev2
  threshold: 0
  for: 0m
  excludedHosts:
    - localhost
    - 127.0.0.1
nonHttpErrors:
  enabled: true
  severity: sev3
  threshold: 5
  for: 5m
  apiServiceSuffix: Api
{{- end -}}

{{/* nodejs: the csharp alerts without the 503 alerts, with the non-HTTP error alert paused. */}}
{{- define "helm.lang.alerts.nodejs" -}}
{{- $alerts := include "helm.lang.alerts.csharp" . | fromYaml -}}
{{- $_ := set $alerts.http503Returned "enabled" false -}}
{{- $_ := set $alerts.http503Received "enabled" false -}}
{{- $_ := set $alerts.nonHttpErrors "paused" true -}}
{{- toYaml $alerts -}}
{{- end -}}

{{- define "helm.lang.alerts" -}}
{{- $language := lower (toString .Values.global.language) -}}
{{- if eq $language "csharp" -}}
{{ include "helm.lang.alerts.csharp" . }}
{{- else if eq $language "nodejs" -}}
{{ include "helm.lang.alerts.nodejs" . }}
{{- end -}}
{{- end -}}
