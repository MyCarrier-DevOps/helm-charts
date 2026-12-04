#!/usr/bin/env bash
# kube-linter on rendered stacks that create a ServiceAccount (applications.<app>.serviceAccount.create), run the way
# chart-renderer's render check runs it; chart_renderer_kubelinter.sh holds its configuration.
#
# The first stack that turned the feature on (a labs POC that needs its own account for a projected token) failed its
# render on schema-validation: the chart put automountServiceAccountToken under a `spec`, and a ServiceAccount has no
# spec ("additional properties 'spec' not allowed"). This checks that:
#   1. stacks that create a ServiceAccount lint clean: by default, with the token automount off, with annotations, and
#      with the projected token a labs POC mounts (global.projectedToken);
#   2. the check stays on: a ServiceAccount with a spec still fails schema-validation.
#
# Usage: test_serviceaccount_kubelinter.sh   (KUBE_LINTER=<path> to choose the binary)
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
  language: python
applications:
  api:
    deploymentType: deployment
    image: {registry: registry.example.com, repository: api, tag: "1.0.0"}
    ports: {http: 8080}
    serviceAccount:
      create: true
EOF

cat > "$TMP/no-automount.yaml" <<'EOF'
applications:
  api:
    serviceAccount:
      automountServiceAccountToken: false
EOF

cat > "$TMP/annotations.yaml" <<'EOF'
applications:
  api:
    serviceAccount:
      annotations:
        example.com/owner: platform
EOF

cat > "$TMP/projected-token.yaml" <<'EOF'
global:
  projectedToken:
    audience: snowflakecomputing.com
EOF

# render NAME ENVIRONMENT [values file...]: the rendered dir on stdout.
render() {
  local out="$TMP/$1" env=$2 args=() f
  shift 2
  for f in "$@"; do args+=(-f "$TMP/$f.yaml"); done
  helm template example "$TMP/mycarrier-helm" "${args[@]}" --set "environment.name=$env" --output-dir "$out" >/dev/null
  printf '%s' "$out"
}
# clean NAME ENVIRONMENT [values file...]: the ServiceAccount renders, the Deployment runs as it, and the stack lints
# clean.
clean() {
  local name=$1 out tdir res rc=0
  out=$(render "$@")
  tdir="$out/mycarrier-helm/templates"
  grep -q 'kind: ServiceAccount' "$tdir/serviceaccount.yaml" || rc=1
  grep -q 'serviceAccountName: example-api' "$tdir/deployment.yaml" || rc=1
  check "$name: the ServiceAccount renders, and the Deployment runs as it" "$rc"
  res=$(lint "$out")
  rc=0; grep -qE "$lint_error_re" <<<"$res" && rc=1
  check "$name: passes chart-renderer's kube-linter" "$rc"
  [ "$rc" = 0 ] || printf '%s\n' "$res"
}
clean lab-dev lab-dev stack
clean lab-dev-no-automount lab-dev stack no-automount
clean lab-dev-annotations lab-dev stack annotations
clean lab-dev-projected-token lab-dev stack projected-token
clean prod prod stack

# The check stays on: a ServiceAccount with a spec, as the chart rendered it before, still fails schema-validation.
out="$TMP/spec"
mkdir -p "$out"
cat > "$out/serviceaccount.yaml" <<'EOF'
apiVersion: v1
kind: ServiceAccount
metadata:
  name: example-api
  namespace: dev
spec:
  automountServiceAccountToken: true
EOF
res=$(lint "$out")
rc=0
grep -qE "$lint_error_re" <<<"$res" || rc=1
grep -q "additional properties 'spec' not allowed" <<<"$res" || rc=1
check "a ServiceAccount with a spec still fails schema-validation" "$rc"
[ "$rc" = 0 ] || printf '%s\n' "$res"

if [ "$fail" -ne 0 ]; then echo "$fail check(s) failed"; exit 1; fi
echo "all kube-linter checks passed"
