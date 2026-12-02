# Alerts

mycarrier-helm renders a stack's Grafana alerting from its `alerts:` values: one `GrafanaAlertRuleGroup` with the
standard rules and any additional rules, two `GrafanaContactPoint`s (general and Sev1) and one
`GrafanaNotificationPolicyRoute`. Alerts are off by default (`alerts.enabled: false`). A stack whose alerts should not
page renders the rule group alone (`alerts.contactPoints.enabled: false`, see [Routing](#routing)).

## How alerts reach Grafana

Every alert resource lives under `templates/alerts/` and is rendered into namespace `monitoring`:

| Stack deployed with | GitOps path |
| --- | --- |
| mycarrier-helm | `Apps/<metaEnv>-<project>/<project>-<app>/alerts/` |
| mc-environment | `Apps/<metaEnv>-<project>/<project>-<app>/<env>/alerts/` (written by the pipeline's render step, chart-renderer) |

Application clusters never apply them: the app-cluster Applications exclude `*/alerts/*`, and the Applications that
mc-environment's ApplicationSet generates (which render this chart from the Helm repository and so do render the
alerts) run on an Argo CD that excludes the `grafana.integreatly.org` group. The management cluster applies only
`*/alerts/*`. Alerts render wherever `alerts.enabled` is true, so enable them in the values file of the environment
they belong to, normally prod: the queries read production telemetry, and resource names do not include the
environment.

## Enabling alerts for a stack

```yaml
alerts:
  enabled: true
  serviceName: MC.Invoice
  displayName: Invoice
```

- `serviceName` is the HyperDX `ServiceName` prefix the queries match (`ServiceName LIKE '<serviceName>%'`).
- `displayName` (letters and digits) names the resources (`invoice-alerts`, `invoice`, `invoice-sev1`), the Grafana
  contact points (`Invoice`, `Invoice Sev1`) and the rule uids.

`alerts:` belongs to the stack, next to `secrets:`. Put the shared settings (`serviceName`, `displayName`, overrides,
additional rules) in `helm/values.yaml` and `enabled: true` in the prod values file (`helm/values.prod.yaml`); an
mc-environment stack does the same at the top level of its values files.

The Squadcast webhooks must exist in Vault under the keys `<serviceName lowercased>` and
`<serviceName lowercased>-sev1` (the `squadcast-webhooks` secret in `monitoring`), or set
`alerts.contactPoints.secretKey`. A stack with `alerts.contactPoints.enabled: false` needs no webhooks.

Other settings:

| Value | Default | Purpose |
| --- | --- | --- |
| `alerts.interval` | `60s` | Rule group evaluation interval |
| `alerts.paused` | `false` | `isPaused` for every standard and compact rule that does not set its own `paused`; raw rules keep their own `isPaused` |
| `alerts.contactPoints.enabled` | `true` | `false` renders the rule group only, without the stack's contact points and route: its alerts take Grafana's default notification route (see [Routing](#routing)) |
| `alerts.contactPoints.secretName` | `squadcast-webhooks` | Secret in `monitoring` holding the webhook URLs |
| `alerts.contactPoints.secretKey` | `serviceName` lowercased | Key of the general webhook; the Sev1 contact point uses `<secretKey>-sev1` |
| `alerts.additional.<key>.enabled` | `true` | `false` leaves that additional rule out |

## Standard alerts

`global.language` selects the standard alerts and their defaults:

| Key | Default title | Fires when | csharp | nodejs |
| --- | --- | --- | --- | --- |
| `serverErrorRatio` | `[Sev1] <displayName> Server HTTP Errors > 30% in 5m` | 5xx responses exceed `threshold` percent of non-error responses | on | on |
| `clientErrorRatio` | `[Sev2] <displayName> Client HTTP Errors > 30% in 5m` | 4xx responses exceed `threshold` percent of non-error responses | on | on |
| `serverErrorCount` | `[Sev3] <displayName> HTTP Errors > 5 in 5m` | more than `threshold` 5xx responses | on | on |
| `http503Returned` | `[Sev1] <displayName> HTTP 503 Service Unavailable in 5m` | the service returned more than `threshold` 503s outside `probePaths` (default threshold 0: any 503) | on | off |
| `http503Received` | `[Sev2] <displayName> Dependency HTTP 503 in 5m` | the service received more than `threshold` 503s from dependencies outside `excludedHosts` (default threshold 0: any 503) | on | off |
| `nonHttpErrors` | `[Sev3] <displayName> Non HTTP Errors > 5 in 5m` | more than `threshold` error log lines outside the `apiServiceSuffix` service (default `Api`) | on | on, paused |

Other languages (`python`, `go`) have no standard alerts; use `alerts.additional`.

A nodejs stack's HTTP and log queries are curant's: they select requests by route (`http.route`) and match
`ServiceName` case-insensitively (`ILIKE`).

The chart has no availability alert for any language: availability alerts come from Hyperping.

`alerts.standard.<key>` overrides the language's defaults for that alert: `enabled`, `severity` (`sev1`, `sev2`,
`sev3`), `threshold`, `for`, `title`, `paused`, `noDataState`, `execErrState`, `annotations`, and the alert's own
`probePaths`, `excludedHosts` or `apiServiceSuffix`. An override replaces the default, including `false`, `0` and an
empty list. `annotations` are merged over the rule's `description` annotation, for example a `runbook_url` that
opens the stack's own runbook section; a `description` key replaces the default text:

```yaml
alerts:
  standard:
    serverErrorRatio:
      threshold: 10
    http503Returned:
      enabled: true
      annotations:
        runbook_url: https://github.com/MyCarrier-Engineering/MC.Example/blob/integration/Runbook.md#http-503-returned
```

Severity sets the `[SevN]` title prefix and the `severity` label, which selects the Sev1 contact point. Rule uids never
change with severity or title, so Grafana keeps the rule's state, silences and history. The render fails when
`alerts.standard` is set for a language without standard alerts, and when alerts are enabled with no rule at all.

`alerts.filters.excludedPaths` leaves paths out of the alerts on the service's own HTTP responses (`serverErrorRatio`
and `clientErrorRatio` on both sides of the ratio, `serverErrorCount`, `http503Returned`): `url.path` values, or
`http.route` values for a nodejs stack, for example synthetic monitoring endpoints:

```yaml
alerts:
  filters:
    excludedPaths:
      - /api/v1/customer-health
```

`serviceName` is a prefix, so it also matches any other stack whose services start with the same letters:
`MC.Integration` matches `MC.Integration.*`, `MC.Integrations.*` and `MC.IntegrationAsService.*`, and a fault in the
other stack pages under both stacks' rules. `alerts.filters.excludedServices` lists `ServiceName` prefixes to leave out
of every standard rule. Each adds `AND ServiceName NOT LIKE '<prefix>%'` (`NOT ILIKE` for a nodejs stack) beside the
`serviceName` filter. The `service` label, contact points and rule uids do not change. `_` and `%` in a prefix are
`LIKE` wildcards, as in `serviceName`. Compact and raw additional rules carry their own SQL and are not changed; the
HyperDX links on the rules still search on `serviceName` alone.

```yaml
alerts:
  serviceName: MC.Integration
  filters:
    excludedServices:
      - MC.IntegrationAsService
```

## Additional rules

`alerts.additional` is a map keyed by rule name. The compact form builds a ClickHouse rule like the standard ones:

```yaml
alerts:
  additional:
    smc3ParseErrors:
      title: "[Sev3] MC.Invoice.InboundIntegration.Worker SMC3 Parse Errors"
      severity: sev3
      sql: |
        SELECT COUNT(1)
        FROM hyperdx.prod_otel_logs
        WHERE Body LIKE 'Processing of DocumentCreatedEvent failed because the retry limit was reached.%'
          AND ServiceName = 'MC.Invoice.InboundIntegration.Worker'
          AND SeverityText = 'Error'
          AND Timestamp > now() - INTERVAL 1 MINUTE
      condition:
        threshold: 1
        reducer: min
      for: 0m
      annotations:
        description: More than 1 smc3 document parse error in the last minute.
```

Defaults: `uid` `<displayName lowercased>_<key in snake_case>`, `alertType` `<key in snake_case>`, `timeRange` 300
(seconds), `condition.type` `gt`, `condition.reducer` `last`, `for` `5m`, `noDataState` `OK`, `execErrState`
`KeepLast`, `paused` `alerts.paused`. `labels` and `annotations` merge over the defaults.

The raw form passes a Grafana `AlertRule` through unchanged; `uid`, `title`, `condition`, `data`, `for`,
`noDataState` and `execErrState` are required, as the `GrafanaAlertRuleGroup` CRD requires them. The chart adds
`alertSource` and, when absent, `service`. Grafana templating such as `{{ $labels.PartnerId }}` is never evaluated by
Helm:

```yaml
alerts:
  additional:
    sustainedRetries:
      rule:
        uid: integration_sustained_retries
        title: "[Sev2] Integration Sustained Retries"
        condition: C
        data:
          - refId: A
            datasourceUid: clickhouse
            relativeTimeRange:
              from: 3600
              to: 0
            model:
              refId: A
              rawSql: SELECT ...
          - refId: C
            datasourceUid: __expr__
            model:
              refId: C
              type: threshold
              expression: A
              conditions:
                - evaluator:
                    type: gt
                    params:
                      - 0
        for: 10m
        noDataState: OK
        execErrState: KeepLast
        annotations:
          summary: "{{ $labels.Connector }} partner {{ $labels.PartnerId }} is retrying outbound calls"
        labels:
          alertType: sustained_retries
          severity: sev2
```

Rule uids must be unique and at most 40 characters of `[A-Za-z0-9_-]`; the render fails otherwise.

## Routing

The route matches `service = <serviceName lowercased>`, sends to `<displayName>` and has a `severity = sev1` child
route to `<displayName> Sev1`. `alerts.routing.routes` appends child routes after it, for example a dedicated
grouping:

```yaml
alerts:
  routing:
    routes:
      - receiver: Integration
        object_matchers:
          - - alertType
            - "="
            - sustained_retries
        group_by:
          - grafana_folder
          - alertname
          - PartnerId
```

The central `GrafanaNotificationPolicy` picks the route up through its `routeSelector`
(`mycarrier.tech/notification-policy: mycarrier`) for alerts labelled `alertSource: mycarrier-helm`.

### Alerts that do not page

A stack whose alerts should not page, such as a test app, sets `alerts.contactPoints.enabled: false`. The chart then
renders the rule group only: no contact points and no notification route, so no webhooks are needed. The rules keep
every label, including `alertSource: mycarrier-helm` and `service`, and with no route of the stack's own to match
them they take Grafana's default notification route for chart alerts.

```yaml
alerts:
  enabled: true
  serviceName: MC.TestApp
  displayName: TestApp
  contactPoints:
    enabled: false
```

`alerts.routing.routes` needs the stack's route, so the render fails when it is set with
`alerts.contactPoints.enabled: false`.

## Migrating a stack from AlertManagement

| AlertManagement (`service-alert.yaml` header) | mycarrier-helm value |
| --- | --- |
| `appstack_display_name` | `alerts.displayName` |
| `appstack_service_name` | `alerts.serviceName` |
| `error_threshold` | `alerts.standard.serverErrorCount.threshold` and `alerts.standard.nonHttpErrors.threshold` |
| `server_error_percent` | `alerts.standard.serverErrorRatio.threshold` |
| `client_error_percent` | `alerts.standard.clientErrorRatio.threshold` |
| `is_paused` | `alerts.paused` |
| `provisioning/specialAlerts/<stack>/*` | `alerts.additional` (raw form where needed) and `alerts.routing.routes` |

Template special cases become values: MyCarrier (`nonHttpErrors.apiServiceSuffix: API`), IntegrationEventPublisher
(every standard rule except `nonHttpErrors` disabled), Integration (`filters.excludedPaths`), Invoice
(`additional.smc3ParseErrors` with `uid: invoice_sev2_smc3_parse_errors`).

AlertManagement's `<stack>_avail_probe_fail` rules (and curant's anomaly rules) have no chart counterpart; they are
dropped when the stack moves. Availability alerts come from Hyperping.
