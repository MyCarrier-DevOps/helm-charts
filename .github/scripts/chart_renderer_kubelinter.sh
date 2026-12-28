# chart-renderer's kube-linter and schema checks, for the scripts that lint rendered charts the way the pipeline does.
# Sourced.
#
# chart-renderer checks every rendered mycarrier-helm package with kube-linter and then kubeconform, configured in
# MyCarrier-DevOps/chart-renderer ci/render/internal/infrastructure/checks (kubelinter.go, kubeconform.go). This copies
# that configuration as of chart-renderer feace50 (kube-linter 0.8.3 and kubeconform 0.8.0, the versions in
# ci/render/Dockerfile); compare it with those files when the renderer changes:
#   - `kube-linter lint <dir> --exclude <each of kubeLinterExcludes> --ignore-paths <path> --add-all-built-in`, where
#     each ignored path is the full path of a file in the package named as in kubeLinterIgnored (it walks the dir);
#   - a render fails when the output matches `found [1-9]\d* lint error`;
#   - kubeconform validates against schemas on disk, so no check downloads one.
# The renderer writes one file per template (helm template --output-dir) and ignores by file name, so lint a directory
# rendered the same way.
#
# Unlike the renderer, which also has CRD schemas, kubeconform here gets the Kubernetes schemas only and skips the CRDs
# in skip_crds; any other kind without a schema fails. The schemas come from yannh/kubernetes-json-schema, at the commit
# and path that ci/render/schemas/SOURCES.yaml pins for `kubernetes` (the workflow checks them out; unit-tests.yaml holds
# the commit). Set KUBE_SCHEMAS to that directory:
#   git init <dir> && git -C <dir> remote add origin https://github.com/yannh/kubernetes-json-schema
#   git -C <dir> sparse-checkout set v1.36.6-standalone-strict
#   git -C <dir> fetch --depth 1 --filter=blob:none origin d1c4696e4196b30341bd6831f1eaead0585ce936
#   git -C <dir> checkout FETCH_HEAD
#   export KUBE_SCHEMAS=<dir>/v1.36.6-standalone-strict
#
# Defines: lint <rendered dir> (the output of both tools on stdout), lint_error_re, and check <description> <0 or 1>,
# which counts failures in fail. KUBE_LINTER and KUBECONFORM choose the binaries.

KUBE_LINTER=${KUBE_LINTER:-kube-linter}
KUBECONFORM=${KUBECONFORM:-kubeconform}
for t in helm "$KUBE_LINTER" "$KUBECONFORM"; do command -v "$t" >/dev/null || { echo "FAIL: $t is required"; exit 1; }; done
# A wrong directory fails every lint on a missing schema; say why up front.
[ -f "${KUBE_SCHEMAS:-}/serviceaccount-v1.json" ] ||
  { echo "FAIL: KUBE_SCHEMAS must be the Kubernetes schema directory (see chart_renderer_kubelinter.sh)"; exit 1; }
echo "kube-linter $("$KUBE_LINTER" version), kubeconform $("$KUBECONFORM" -v)"

# chart-renderer feace50: kubeLinterExcludes, kubeLinterIgnored, lintErrors.
excludes=(env-var-secret no-anti-affinity latest-tag sorted-keys required-annotation-email default-service-account
  restart-policy minimum-three-replicas no-readiness-probe dnsconfig-options required-label-owner no-node-affinity
  non-isolated-pod no-rolling-update-strategy no-read-only-root-fs hpa-minimum-three-replicas
  schema-validation) # kube-linter's downloads a schema per kind; kubeconform below does that check
ignored_names=(triggertestengine.yaml jobs.yaml)
# A test that renders a new CRD fails with "could not find schema for <Kind>": add its group/version/Kind here.
skip_crds=(argoproj.io/v1alpha1/AnalysisTemplate argoproj.io/v1alpha1/ApplicationSet argoproj.io/v1alpha1/Rollout
  extensions.istio.io/v1alpha1/WasmPlugin external-secrets.io/v1/ExternalSecret
  generators.external-secrets.io/v1alpha1/Password mongodbcommunity.mongodb.com/v1/MongoDBCommunity
  networking.istio.io/v1/ServiceEntry networking.istio.io/v1alpha3/VirtualService
  offload.mycarrier.dev/v1alpha1/OffloadBase)
lint_error_re='found [1-9][0-9]* lint error|^kubeconform failed'
lint() {
  local args=(lint "$1") c name path
  for c in "${excludes[@]}"; do args+=(--exclude "$c"); done
  for name in "${ignored_names[@]}"; do
    while IFS= read -r path; do args+=(--ignore-paths "$path"); done < <(find "$1" -type f -name "$name")
  done
  args+=(--add-all-built-in)
  "$KUBE_LINTER" "${args[@]}" 2>&1 || true
  "$KUBECONFORM" -strict -skip "$(IFS=,; echo "${skip_crds[*]}")" -ignore-filename-pattern '(^|/)triggertestengine\.yaml$' \
    -ignore-filename-pattern '(^|/)v2-offload\.yaml$' \
    -schema-location "$KUBE_SCHEMAS/{{.ResourceKind}}{{.KindSuffix}}.json" "$1" 2>&1 || echo 'kubeconform failed'
}

fail=0
check() { if [ "$2" = 0 ]; then echo "  PASS  $1"; else echo "  FAIL  $1"; fail=$((fail + 1)); fi; }
