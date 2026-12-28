#!/usr/bin/env bash
# kube-linter on rendered stacks with a scheduled test definition (AQA-90), run the way chart-renderer's render check
# runs it; chart_renderer_kubelinter.sh holds its configuration.
#
# A scheduled definition renders as its own CronJob from scheduledtriggertestengine.yaml. chart-renderer ignores the
# PostSync hook's file (triggertestengine.yaml) by name, but not this one, so the CronJob is linted like any workload:
# its container runs to completion and has no liveness probe, so the chart marks it for no-liveness-probe, as it marks
# the cronjobs[] entries. This checks that stacks with a scheduled definition lint clean, beside a plain definition
# (the PostSync hook) and on their own, in dev and in prod.
#
# Usage: KUBE_SCHEMAS=<dir> test_scheduled_trigger_kubelinter.sh   (chart_renderer_kubelinter.sh says what <dir> is;
#        KUBE_LINTER=<path> and KUBECONFORM=<path> choose the binaries)
set -euo pipefail
cd "$(dirname "$0")/../.."

# shellcheck source=chart_renderer_kubelinter.sh
source .github/scripts/chart_renderer_kubelinter.sh

TMP=$(mktemp -d)
trap 'rm -rf -- "$TMP"' EXIT
# A copy of the charts, so the dependency build never writes into the working tree.
cp -R charts/mycarrier-helm charts/mc-mongodb "$TMP/"
helm dependency build "$TMP/mycarrier-helm" >/dev/null

cat > "$TMP/stack.yaml" <<'EOF'
global:
  appStack: example
  language: csharp
  correlationId: 11111111-2222-4333-8444-555555555555
applications:
  web:
    deploymentType: deployment
    image: {registry: registry.example.com, repository: web, tag: "1.0.0"}
    ports: {http: 8080}
    testtrigger:
      apikey: vault:DevOps/data/testengine/api#encoded_header
      testdefinitions:
        - name: uitests
          containerImage: testing/example/tests
          containerTag: "1.0.0"
          secretId: vault:QA/data/app_auth#SecretId
          filters: [TestCategory=UI]
        - name: looptest-prod
          schedule: "*/5 * * * *"
          targetEnvironment: prodactive
          containerImage: testing/example/constantloop
          containerTag: "1.0.0"
          secretId: vault:QA/data/app_auth#SecretId
          filters: [TestCategory=LoopUITest]
EOF

# Only the scheduled definition: no PostSync hook renders, only the CronJob.
cat > "$TMP/only-scheduled.yaml" <<'EOF'
applications:
  web:
    testtrigger:
      testdefinitions:
        - name: looptest-prod
          schedule: "*/5 * * * *"
          containerImage: testing/example/constantloop
          containerTag: "1.0.0"
          secretId: vault:QA/data/app_auth#SecretId
          filters: [TestCategory=LoopUITest]
EOF

# render NAME ENVIRONMENT [values file...]: the rendered dir on stdout.
render() {
  local out="$TMP/$1" env=$2 args=() f
  shift 2
  for f in "$@"; do args+=(-f "$TMP/$f.yaml"); done
  helm template example "$TMP/mycarrier-helm" "${args[@]}" --set "environment.name=$env" --namespace "$env" \
    --output-dir "$out" >/dev/null
  printf '%s' "$out"
}

# clean NAME ENVIRONMENT [values file...]: the CronJob renders with the kube-linter mark, and the stack lints clean.
clean() {
  local name=$1 out file res rc=0
  out=$(render "$@")
  file="$out/mycarrier-helm/templates/scheduledtriggertestengine.yaml"
  grep -q 'kind: CronJob' "$file" || rc=1
  grep -q 'ignore-check.kube-linter.io/no-liveness-probe:' "$file" || rc=1
  check "$name: the scheduled definition's CronJob renders, marked for no-liveness-probe" "$rc"
  res=$(lint "$out")
  rc=0; grep -qE "$lint_error_re" <<<"$res" && rc=1
  check "$name: passes chart-renderer's kube-linter" "$rc"
  [ "$rc" = 0 ] || printf '%s\n' "$res"
}

clean dev dev stack
clean prod prod stack
clean dev-only-scheduled dev stack only-scheduled

if [ "$fail" -ne 0 ]; then echo "$fail check(s) failed"; exit 1; fi
echo "all kube-linter checks passed"
