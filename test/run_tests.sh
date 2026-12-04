#!/usr/bin/env bash
# ==============================================================================
# test/run_tests.sh
# PentOS RHEL 10 Automated Test Suite Runner (Pytest + Bats)
# ==============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "${SCRIPT_DIR}"

echo "======================================================================"
echo "==> [PentOS RHEL 10] Running Automated Verification Test Suites"
echo "======================================================================"

EXIT_CODE=0

# 1. Run Pytest Suite
if command -v pytest >/dev/null 2>&1; then
    echo -e "\n--> Running Pytest Test Suite (test_pentos_suite.py)..."
    pytest -v "${SCRIPT_DIR}/test_pentos_suite.py" || EXIT_CODE=1
elif python3 -m pytest --version >/dev/null 2>&1; then
    echo -e "\n--> Running Pytest Test Suite via python3 -m pytest..."
    python3 -m pytest -v "${SCRIPT_DIR}/test_pentos_suite.py" || EXIT_CODE=1
else
    echo -e "\n[ WARN ] Pytest not installed in current environment. Running standalone test script:"
    python3 "${SCRIPT_DIR}/test_pentos_suite.py" || EXIT_CODE=1
fi

export TERM="${TERM:-xterm}"

# 2. Run Bats Suite
if command -v bats >/dev/null 2>&1; then
    echo -e "\n--> Running Bats Test Suite (test_pentos_tools.bats)..."
    bats "${SCRIPT_DIR}/test_pentos_tools.bats" || EXIT_CODE=1
else
    echo -e "\n[ INFO ] Bats test runner not installed on host. Bats tests staged for guest execution."
fi

echo "======================================================================"
if [ ${EXIT_CODE} -eq 0 ]; then
    echo "==> [PentOS RHEL 10] ALL TEST SUITES PASSED"
else
    echo "==> [PentOS RHEL 10] TEST SUITE ENCOUNTERED FAILURES"
fi
echo "======================================================================"

exit ${EXIT_CODE}
