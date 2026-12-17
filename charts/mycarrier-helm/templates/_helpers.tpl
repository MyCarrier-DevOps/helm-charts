{{- define "helm.domain" -}}
{{/* Get standardized context with defaults - use cached version if available */}}
{{- $ctx := .ctx -}}
{{- if not $ctx -}}
  {{- $ctx = include "helm.context" . | fromJson -}}
{{- end -}}
{{- $envName := $ctx.defaults.environmentName -}}

{{- if and .Values.environment (hasKey .Values.environment "domainOverride") (hasKey .Values.environment.domainOverride "enabled") -}}
  {{- if .Values.environment.domainOverride.enabled -}}
    {{- .Values.environment.domainOverride.domain -}}
  {{- else -}}
    {{- hasPrefix "prod" $envName | ternary "mycarriertms.com" "mycarrier.dev" -}}
  {{- end -}}
{{- else -}}
  {{- hasPrefix "prod" $envName | ternary "mycarriertms.com" "mycarrier.dev" -}}
{{- end -}}
{{- end -}}

{{/* Validate an application's external-host configuration. useRootDomain (publish at the apex
     domain with no hostname) and staticHostname are mutually exclusive; setting both is a
     misconfiguration and fails the render with a clear message.
     Usage: {{ include "helm.assertExternalHostConfig" (dict "appName" $name "application" $values) }} */}}
{{- define "helm.assertExternalHostConfig" -}}
{{- if and (dig "useRootDomain" false .application) (dig "staticHostname" "" .application) -}}
{{- fail (printf "application %q: set either useRootDomain or staticHostname, not both" .appName) -}}
{{- end -}}
{{- if and (dig "networking" "krakend" "enabled" false .application) (dig "networking" "istio" "externalEnabled" false .application) -}}
{{- fail (printf "application %q: networking.krakend.enabled publishes it through the API gateway, so it has no public host of its own; remove networking.istio.externalEnabled: true" .appName) -}}
{{- end -}}
{{- if and (dig "isFrontend" false .application) (not (hasKey .application "public")) (not (hasKey (dig "networking" "istio" dict .application) "externalEnabled")) (not (dig "networking" "krakend" "enabled" false .application)) -}}
{{- fail (printf "application %q: isFrontend is true but public is not set; set public: true to give it its public host, or public: false to keep it inside the cluster" .appName) -}}
{{- end -}}
{{- if and (ne (include "helm.istio.externalEnabled" .application) "true") (or (dig "useRootDomain" false .application) (dig "staticHostname" "" .application) (dig "networking" "istio" "hosts" list .application) (dig "networking" "istio" "legacyHostAliases" list .application)) -}}
{{- fail (printf "application %q: %s, so it has no public host; remove useRootDomain, staticHostname, networking.istio.hosts and networking.istio.legacyHostAliases, or publish it with public: true (networking.istio.externalEnabled: false and networking.krakend.enabled: true override it)" .appName (include "helm.istio.privateReason" .application)) -}}
{{- end -}}
{{- end -}}

{{/* Does this resolved namespace belong to a protected shared environment?

     This is the chart's single definition of that question. Anything needing a different or
     broader notion of "protected" should extend this helper rather than introduce a second list,
     so the two cannot drift apart.

     Used to keep networking.istio.allowAllEndpoints out of environments it must never weaken,
     while leaving custom dev namespaces alone. It names the protected set rather than allowlisting
     "dev" and "feature*": environment.namespaceOverride is a supported way to land a dev-metaenv
     release in a custom namespace (mc-environment's own fixture uses platform-dev), and rejecting
     those would fail renders for a setting that is a no-op there.

     Matching is by PREFIX over the chart's protected environment vocabulary, so it fails closed
     for the dangerous direction: production, prod-eu, prod2, preprod2 and uat2 are all protected,
     not just the bare names. An exact-match list accepted every one of those.

     The knowing trade is the other direction: a dev-ish namespace whose name starts with one of
     these roots - production-sandbox, say - is rejected and has to be renamed or leave the flag
     unset. That is the safer way round, and the render says exactly what to do.

     The roots are the environment names this chart knows (see helm.metaEnvironment). A namespace
     outside that vocabulary - prd, live - is NOT matched; add the root here if such a name is ever
     adopted.

     Usage: {{ include "helm.isProtectedNamespace" $namespace }} -> "true" | "false" */}}
{{- define "helm.isProtectedNamespace" -}}
{{- $ns := . -}}
{{- $protected := false -}}
{{- range (list "prod" "preprod" "uat" "qa" "demo") -}}
{{- if hasPrefix . $ns -}}
{{- $protected = true -}}
{{- end -}}
{{- end -}}
{{- if $protected -}}
{{- printf "true" -}}
{{- else -}}
{{- printf "false" -}}
{{- end -}}
{{- end -}}

{{/* Validate networking.istio.allowAllEndpoints, which switches off the endpoint allowlist.
     It only takes effect on the dev metaenv, so setting it anywhere else is a mistake - usually
     the value landing in a shared values file rather than the dev one - and is rejected rather
     than silently ignored.

     The environment must be dev metaenv and the RESOLVED namespace must not be protected.
     helm.namespace returns environment.namespaceOverride when set, so `name: dev` with
     `namespaceOverride: prod` targets the prod namespace while reporting a dev metaenv; checking
     the name alone would let an unrestricted VirtualService into prod. See
     helm.isProtectedNamespace for why this rejects the protected set rather than allowlisting
     dev/feature.

     NOTE ON BLAST RADIUS: fail aborts the whole release render, not just the VirtualService, so a
     stray value stops every manifest in the release. On the direct-values path the deploy
     pipeline's render step catches it before the GitOps commit, so nothing reaches ArgoCD. On the
     mc-environment path there is no pre-flight - ArgoCD renders this chart itself - so it surfaces
     as a ComparisonError that stalls that environment's Application. That is the intended trade (a
     silently-ignored security control is worse), and it is why the message names the file to move
     the value to.

     Usage: {{ include "helm.assertDevOnlyEndpointEscape" (dict "appName" $name "application" $values "metaenv" $metaenv "namespace" $namespace "envName" $envName) }} */}}
{{- define "helm.assertDevOnlyEndpointEscape" -}}
{{- $istioConfig := default dict (dig "networking" "istio" dict .application) -}}
{{- if dig "allowAllEndpoints" false $istioConfig -}}
{{- $nsProtected := eq (include "helm.isProtectedNamespace" .namespace) "true" -}}
{{- if or (ne .metaenv "dev") $nsProtected -}}
{{- fail (printf "application %q: networking.istio.allowAllEndpoints is only supported on dev and feature environments, but this render targets environment %q in namespace %q. It has no effect here and the endpoint allowlist stays enforced. Move it to your dev values file." .appName .envName .namespace) -}}
{{- end -}}
{{- end -}}
{{- end -}}

{{/* Build a whitelabel VirtualService host from a label and the environment-resolved domain.
     Renders <label>.<domain> in prod/preprod/dev and <label>.<env>.<domain> elsewhere.
     Call from a (tpl-evaluated) networking.istio.hosts entry:
       {{ include "helm.whitelabelHost" (dict "label" "estes" "ctx" $) }}
     ctx must be the root context ($); domain follows environment.domainOverride. */}}
{{- define "helm.whitelabelHost" -}}
{{- $label := required "helm.whitelabelHost requires a label" .label -}}
{{- $ctx := required "helm.whitelabelHost requires ctx (pass \"ctx\" $)" .ctx -}}
{{- $env := $ctx.Values.environment.name -}}
{{- $domain := include "helm.domain" $ctx -}}
{{- if has $env (list "prod" "preprod" "dev") -}}
{{- printf "%s.%s" $label $domain -}}
{{- else -}}
{{- printf "%s.%s.%s" $label $env $domain -}}
{{- end -}}
{{- end -}}

{{- define "helm.domain.prefix" -}}
{{/* Get standardized context with defaults - use cached version if available */}}
{{- $ctx := .ctx -}}
{{- if not $ctx -}}
  {{- $ctx = include "helm.context" . | fromJson -}}
{{- end -}}
{{- $envName := $ctx.defaults.environmentName -}}
{{- $metaenv := (include "helm.metaEnvironment" . ) -}}

{{- hasPrefix "prod" $envName | ternary "api" $metaenv -}}
{{- end -}}

{{/* Compose a legacy VirtualService host alias FQDN from a plain alias string and the root
     context. Reuses helm.domain.prefix + helm.domain only — no new prod idiom.
     Call: {{ include "helm.legacyHostFqdn" (dict "alias" "integrations-orderapi" "ctx" $) }}
     ctx must be the root context ($).

     WHY plain data + chart-side composition (not a values-side template expression): legacy
     host aliases are consumed by ArgoCD ApplicationSet matrix generators (goTemplate: true),
     which run EVERY string leaf of the generator params — including this chart's own
     offloads.yaml `list.elements` entries — through Go's text/template.Parse with a
     sprig-only FuncMap before the real Helm render ever happens. A values string containing
     `{{ include ... }}` is therefore a parse-time hard error at the generator stage, not a
     Helm error, and it bricks the offload generator for the whole appStack. Composing the
     FQDN here, inside a chart template where `include` is native, keeps
     networking.istio.legacyHostAliases as plain data (safe to pass through the generator
     verbatim) while still reusing the existing domain-resolution helpers.

     Shapes (env resolved the same way helm.whitelabelHost resolves it: $ctx.Values.environment.name):
       dev:      <alias>.dev.mycarrier.dev
       preprod:  <alias>.preprod.mycarrier.dev
       prod:     <alias>.api.mycarriertms.com
       feature*: <alias>-<envName>.dev.mycarrier.dev  (hasPrefix "feature" $envName; unique per
                 feature env, single label under .dev., wildcard-cert covered, no shared-gateway
                 collision with the dev VirtualService) */}}
{{- define "helm.legacyHostFqdn" -}}
{{- $alias := required "helm.legacyHostFqdn requires an alias" .alias -}}
{{- $ctx := required "helm.legacyHostFqdn requires ctx (pass \"ctx\" $)" .ctx -}}
{{- $envName := $ctx.Values.environment.name -}}
{{- $domainPrefix := include "helm.domain.prefix" $ctx -}}
{{- $domain := include "helm.domain" $ctx -}}
{{- if hasPrefix "feature" $envName -}}
{{- printf "%s-%s.%s.%s" $alias $envName $domainPrefix $domain -}}
{{- else -}}
{{- printf "%s.%s.%s" $alias $domainPrefix $domain -}}
{{- end -}}
{{- end -}}

{{- define "helm.namespace" -}}
{{/* Get standardized context with defaults - use cached version if available */}}
{{- $ctx := .ctx -}}
{{- if not $ctx -}}
  {{- $ctx = include "helm.context" . | fromJson -}}
{{- end -}}
{{- $envName := $ctx.defaults.environmentName -}}
{{- $appStack := $ctx.defaults.appStack -}}

{{/* Allow namespace override: if environment.namespaceOverride is set, use it instead of environment name */}}
{{- if and .Values .Values.environment .Values.environment.namespaceOverride -}}
{{ .Values.environment.namespaceOverride }}
{{- else -}}
{{ $envName }}
{{- end -}}

{{- end -}}

{{- define "helm.fullname" -}}
{{/* Get standardized context with defaults - use cached version if available */}}
{{- $ctx := .ctx -}}
{{- if not $ctx -}}
  {{- $ctx = include "helm.context" . | fromJson -}}
{{- end -}}
{{- $envName := $ctx.defaults.environmentName -}}
{{- $appStack := $ctx.defaults.appStack -}}

{{/* Get app name - first try .appName, then from application if present */}}
{{- $appName := .appName | default "" -}}
{{- if not $appName -}}
  {{- if and .Values .Values.application .Values.application.name -}}
    {{- $appName = .Values.application.name -}}
  {{- end -}}
{{- end -}}

{{- if hasPrefix "feature" $envName }}
{{- (list $appStack $appName $envName) | join "-" | lower | trunc 63 | trimSuffix "-" -}}
{{- else }}
{{- (list $appStack $appName) | join "-" | lower | trunc 63 | trimSuffix "-" -}}
{{- end }}
{{- end -}}

{{- define "helm.basename" -}}
{{/* Get standardized context with defaults - use cached version if available */}}
{{- $ctx := .ctx -}}
{{- if not $ctx -}}
  {{- $ctx = include "helm.context" . | fromJson -}}
{{- end -}}
{{- $envName := $ctx.defaults.environmentName -}}
{{- $appStack := $ctx.defaults.appStack -}}

{{/* Get app name - first try .appName, then from application if present */}}
{{- $appName := .appName | default "" -}}
{{- if not $appName -}}
  {{- if and .Values .Values.application .Values.application.name -}}
    {{- $appName = .Values.application.name -}}
  {{- end -}}
{{- end -}}
{{- (list $appStack $appName) | join "-" | lower | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{- define "helm.instance" -}}
{{/* Get standardized context with defaults - use cached version if available */}}
{{- $ctx := .ctx -}}
{{- if not $ctx -}}
  {{- $ctx = include "helm.context" . | fromJson -}}
{{- end -}}
{{- $envName := $ctx.defaults.environmentName -}}
{{- $appStack := $ctx.defaults.appStack -}}

{{/* Get app name - first try .appName, then from application if present */}}
{{- $appName := .appName | default "" -}}
{{- if not $appName -}}
  {{- if and .Values .Values.application .Values.application.name -}}
    {{- $appName = .Values.application.name -}}
  {{- end -}}
{{- end -}}

{{- (list $appStack $appName $envName) | join "-" | lower | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{- define "helm.envScaling" -}}
{{- $ctx := .ctx -}}
{{- if not $ctx -}}
  {{- $ctx = include "helm.context" . | fromJson -}}
{{- end -}}
{{- $envName := $ctx.defaults.environmentName -}}
{{- $forceAutoscaling := $ctx.defaults.forceAutoscaling -}}

{{- $envList := list "dev" "preprod" -}}
{{- if and (or (has $envName $envList) (hasPrefix "feature" $envName)) (not $forceAutoscaling) -}}
  {{- 0 -}}
{{- else -}}
  {{- 1 -}}
{{- end -}}
{{- end -}}

{{/*
Determines if HPA should be created for an application
This is a partial that sets up the shouldCreateHPA check but doesn't return a value
It's meant to be used as an include that evaluates the condition inline
*/}}
{{- define "helm.hpaCondition" -}}
{{- $ctx := .ctx -}}
{{- if not $ctx -}}
  {{- $ctx = include "helm.context" . | fromJson -}}
{{- end -}}
{{- $globalForceAutoscaling := $ctx.defaults.forceAutoscaling }}
{{- $envScaling := include "helm.envScaling" . }}
{{- $appForceAutoscaling := dig "autoscaling" "forceAutoscaling" nil .application }}
{{/* 0. KEDA takes precedence - never create HPA when KEDA is enabled */}}
{{- if eq "true" (include "helm.kedaCondition" . | trim) }}false
{{/* 1. Explicit app-level enable always wins */}}
{{- else if dig "autoscaling" "enabled" false .application }}true
{{/* 2. App-level forceAutoscaling true creates HPA (even for migrations) */}}
{{- else if eq $appForceAutoscaling true }}true
{{/* 3. App-level forceAutoscaling false explicitly disables HPA */}}
{{- else if eq $appForceAutoscaling false }}false
{{/* 4. Global override (forceAutoscaling: false) blocks automatic scaling */}}
{{- else if eq $globalForceAutoscaling false }}false
{{/* 5. Global force or automatic prod scaling (but NOT for migrations) */}}
{{- else if and (not (contains "migration" .appName)) (or (eq $globalForceAutoscaling true) (eq $envScaling "1")) }}true
{{/* 6. Default: no HPA */}}
{{- else }}false
{{- end -}}
{{- end -}}

{{/*
Determines if KEDA ScaledObject should be created for an application.
Returns "true" if keda.enabled is true on the application and the environment is not a feature environment.
KEDA is blocked on feature environments to avoid unnecessary resource consumption.
*/}}
{{- define "helm.kedaCondition" -}}
{{- $ctx := .ctx -}}
{{- if not $ctx -}}
  {{- $ctx = include "helm.context" . | fromJson -}}
{{- end -}}
{{- $envName := $ctx.defaults.environmentName -}}
{{- if and (dig "keda" "enabled" false .application) (not (hasPrefix "feature" $envName)) }}true
{{- else }}false
{{- end -}}
{{- end -}}

{{- define "helm.annotations.istio" -}}
{{- if .application.istioDisabled }}
sidecar.istio.io/inject: 'false'
{{- else }}
proxy.istio.io/config: '{ "holdApplicationUntilProxyStarts": true }'
sidecar.istio.io/inject: 'true'
{{- end -}}
{{- end -}}

{{/*
Ingress gateway annotation for workload resources and their pod templates.
Context: an app context (dict containing .application).
Emits the resolved gateway designation for troubleshooting; omitted when istio
is disabled for the application (networking.istio.enabled false, istioDisabled,
or service.istioDisabled).
*/}}
{{- define "helm.annotations.gateway" -}}
{{- $istioEnabled := dig "networking" "istio" "enabled" true .application -}}
{{- $appIstioDisabled := dig "istioDisabled" false .application -}}
{{- $serviceIstioDisabled := dig "service" "istioDisabled" false .application -}}
{{- if and $istioEnabled (not $appIstioDisabled) (not $serviceIstioDisabled) (eq (include "helm.istio.externalEnabled" .application) "true") -}}
mycarrier.io/gateway: {{ include "helm.istio.gateway" .application }}
{{- end -}}
{{- end -}}

{{- define "helm.annotations.virtualservice" -}}
{{- /* Get cloudflareProxied from application's networking.istio.cloudflareProxied (default: true). An application
       without a public host (helm.istio.externalEnabled) gets no DNS annotation. */ -}}
{{- $cloudflareProxied := true -}}
{{- if .application -}}
  {{- $cloudflareProxied = dig "networking" "istio" "cloudflareProxied" true .application -}}
{{- end -}}
{{- /* networking.istio.virtualServiceAnnotations adds extra annotations (string values) to every VirtualService this
       helper feeds. They are emitted even without a public host and win over the cloudflare-proxied entry on
       a key conflict. The cloudflare line is written by hand to keep its single-quoted form; the extras go through
       toYaml, and the cloudflare key is skipped when an extra carries it, so a key appears once. Keys with the prefix
       argocd.argoproj.io/ are reserved: the VirtualService templates already write the sync-wave and sync-options
       annotations, so an extra with that prefix would duplicate a key. */ -}}
{{- $extras := dict -}}
{{- if .application -}}
  {{- $extras = dig "networking" "istio" "virtualServiceAnnotations" dict .application | default dict -}}
{{- end -}}
{{- range $key, $_ := $extras -}}
  {{- if hasPrefix "argocd.argoproj.io/" $key -}}
    {{- fail (printf "networking.istio.virtualServiceAnnotations: key %q has the prefix argocd.argoproj.io/, which is reserved by the chart" $key) -}}
  {{- end -}}
{{- end -}}
{{- $lines := list -}}
{{- if and (or (not .application) (eq (include "helm.istio.externalEnabled" .application) "true")) (not (hasKey $extras "external-dns.alpha.kubernetes.io/cloudflare-proxied")) -}}
  {{- $lines = append $lines (printf "external-dns.alpha.kubernetes.io/cloudflare-proxied: '%v'" $cloudflareProxied) -}}
{{- end -}}
{{- if $extras -}}
  {{- $lines = append $lines (toYaml $extras) -}}
{{- end -}}
{{- join "\n" $lines -}}
{{- end -}}

{{- define "helm.istioIngress.responseHeaders" -}}
response:
  set:
    X-Frame-Options: "DENY"
    X-XSS-Protection: "1; mode=block"
    X-Content-Type-Options: "nosniff"
    Referrer-Policy: "origin-when-cross-origin"
    Strict-Transport-Security: "max-age=7884000; includeSubDomains; preload"
    Content-Security-Policy: "default-src https: 'unsafe-eval' 'unsafe-inline' blob: data: wss:; object-src 'none'; img-src http://*.osm.org https: data: blob:;"
{{- end -}}

{{- define "helm.resources" -}}
{{- $ctx := .ctx -}}
{{- if not $ctx -}}
  {{- $ctx = include "helm.context" . | fromJson -}}
{{- end -}}
{{- $defaults := $ctx.chartDefaults.resources.application -}}
resources:
  requests:
    cpu: {{ dig "resources" "requests" "cpu" $defaults.requests.cpu .application }}
    memory: {{ dig "resources" "requests" "memory" $defaults.requests.memory .application }}
  limits:
    cpu: {{ dig "resources" "limits" "cpu" $defaults.limits.cpu .application }}
    memory: {{ dig "resources" "limits" "memory" $defaults.limits.memory .application }}
{{- end -}}

{{- define "helm.podDefaultNodeSelector" -}}
{{- with (dig "nodeSelector" "" .application) }}
nodeSelector:
  {{ toYaml . |  indent 2 | trim }}
{{- end }}
{{- end -}}

{{- define "helm.podDefaultPriorityClassName" -}}
{{- with (dig "priorityClassName" "" .application) }}
priorityClassName: {{ toYaml . |  indent 2 | trim }}
{{- end }}
{{- end -}}

{{- define "helm.selectorExpressions" -}}
{{- $instance := include "helm.instance" . -}}
- key: app.kubernetes.io/name
  operator: In
  values: 
    - {{ include "helm.fullname" . | trunc 63 | trimSuffix "-" }}
- key: app.kubernetes.io/instance
  operator: In
  values: 
    - {{ $instance | trunc 63 }} 
{{- end -}}

{{/* 
Create loop context for multiple applications
Usage: 
{{- range $appName, $appValues := .Values.applications }}
{{- $appContext := (merge (dict "appName" $appName "application" $appValues) $) }}
{{- include "helm.template-name" $appContext }}
{{- end }}
*/}}
{{- define "helm.apps.loop" -}}
{{- range $appName, $appValues := .Values.applications }}
{{- $appContext := (merge (dict "appName" $appName "application" $appValues) $) }}
{{ include . $appContext }}
{{- end }}
{{- end -}}


{{- define "helm.deployment" -}}
{{ .Values.deployment | default "deployment" }}
{{- end -}}
