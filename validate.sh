#!/usr/bin/env bash
set -euo pipefail

TEAM="${1:?Usage: validate.sh <team_name> [custom_command]}"
STATE_DIR=".omo/state/omo-piteam/${TEAM}"
MANIFEST="${STATE_DIR}/manifest.json"
CUSTOM_CMD="${2:-}"

if [[ ! -f "$MANIFEST" ]]; then
  echo "ERROR: Team '${TEAM}' not found."
  exit 1
fi

detect_validate_cmd() {
  if [[ -n "$CUSTOM_CMD" ]]; then
    echo "$CUSTOM_CMD"
    return
  fi

  if [[ -f "package.json" ]]; then
    echo "npm test"
  elif [[ -f "Makefile" ]] && grep -q "^test:" Makefile 2>/dev/null; then
    echo "make test"
  elif [[ -f "pytest.ini" ]] || [[ -f "pyproject.toml" ]] && grep -q "pytest" pyproject.toml 2>/dev/null; then
    echo "pytest"
  elif [[ -f "Cargo.toml" ]]; then
    echo "cargo test"
  elif [[ -f "go.mod" ]]; then
    echo "go test ./..."
  elif [[ -f "pom.xml" ]]; then
    echo "mvn test"
  else
    echo ""
  fi
}

VALIDATE_CMD=$(detect_validate_cmd)

if [[ -z "$VALIDATE_CMD" ]]; then
  echo "NO_VALIDATION" > "${STATE_DIR}/validation-result.txt"
  echo "No test runner detected. Skipping validation."
  exit 0
fi

echo "Running validation: ${VALIDATE_CMD}"

VALIDATE_EXIT=0
$VALIDATE_CMD > "${STATE_DIR}/validation-output.txt" 2>&1 || VALIDATE_EXIT=$?

if [[ $VALIDATE_EXIT -eq 0 ]]; then
  echo "PASS" > "${STATE_DIR}/validation-result.txt"
  echo "Validation PASSED"
else
  echo "FAIL (exit ${VALIDATE_EXIT})" > "${STATE_DIR}/validation-result.txt"
  echo "Validation FAILED (exit code: ${VALIDATE_EXIT})"
  echo "Output:"
  tail -20 "${STATE_DIR}/validation-output.txt"
fi

exit $VALIDATE_EXIT
