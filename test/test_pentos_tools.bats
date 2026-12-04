#!/usr/bin/env bats
# ==============================================================================
# test/test_pentos_tools.bats
# PentOS RHEL 10 Automated Acceptance Test Suite (Bats Framework)
#
# Validates core OS, toolchain, penetration testing tools, SDR drivers,
# and security compliance baselines.
# ==============================================================================

setup() {
    export PATH="/opt/pentos/bin:/usr/local/bin:/usr/sbin:/usr/bin:${PATH}"
    TEST_DIR="$(cd "$(dirname "${BATS_TEST_FILENAME}")" && pwd)"
}

# ------------------------------------------------------------------------------
# 1. Base OS & System Environment
# ------------------------------------------------------------------------------
@test "OS Release: Confirms RHEL 10 or compatible modern enterprise Linux" {
    if [ -f /etc/os-release ]; then
        run grep -E '(Red Hat Enterprise Linux|CentOS Stream|Fedora|Ubuntu)' /etc/os-release
        [ "$status" -eq 0 ]
    fi
}

@test "Kernel Architecture: Confirms 64-bit Linux kernel" {
    run uname -m
    [ "$status" -eq 0 ]
    [ "$output" = "x86_64" ]
}

@test "SELinux Status: Enforcing or Permissive (Not Disabled)" {
    if [ -f /.dockerenv ] || [ ! -d /sys/fs/selinux ]; then
        skip "SELinux kernel interface not active in container environment"
    elif command -v getenforce >/dev/null 2>&1; then
        run getenforce
        [ "$status" -eq 0 ]
        [[ "$output" =~ (Enforcing|Permissive) ]]
    else
        skip "getenforce not available on non-SELinux host"
    fi
}

# ------------------------------------------------------------------------------
# 2. Python 3 Environment & PEP 668 Compliance
# ------------------------------------------------------------------------------
@test "Python 3: Verifies modern Python 3.10+ runtime" {
    run python3 --version
    [ "$status" -eq 0 ]
    [[ "$output" =~ Python\ 3\.(1[0-9]|[2-9][0-9]) ]]
}

@test "Pipx: Verifies standalone application manager availability" {
    if command -v pipx >/dev/null 2>&1; then
        run pipx --version
        [ "$status" -eq 0 ]
    else
        skip "pipx not installed in local environment"
    fi
}

@test "PentOS Virtualenv: Checks /opt/pentos/venvs/pentos-sec integrity" {
    if [ -d /opt/pentos/venvs/pentos-sec ]; then
        run /opt/pentos/venvs/pentos-sec/bin/python3 -c "import impacket, cryptography; print('OK')"
        [ "$status" -eq 0 ]
        [ "$output" = "OK" ]
    else
        skip "PentOS venv not staged in host test harness"
    fi
}

# ------------------------------------------------------------------------------
# 3. Port Scanning & Reconnaissance Tools
# ------------------------------------------------------------------------------
@test "Nmap: Verifies Nmap scanner execution" {
    if command -v nmap >/dev/null 2>&1; then
        run nmap --version
        [ "$status" -eq 0 ]
        [[ "$output" =~ Nmap\ version ]]
    else
        skip "nmap binary not found"
    fi
}

@test "Masscan: Verifies Masscan high-speed scanner execution" {
    if command -v masscan >/dev/null 2>&1; then
        run masscan --version
        [ "$status" -eq 0 ] || [ "$status" -eq 1 ]
        [[ "$output" =~ Masscan ]]
    else
        skip "masscan binary not found"
    fi
}

# ------------------------------------------------------------------------------
# 4. Password Cracking & Cryptanalysis
# ------------------------------------------------------------------------------
@test "John the Ripper: Verifies JtR Jumbo execution" {
    if command -v john >/dev/null 2>&1; then
        run john
        [ "$status" -eq 0 ] || [ "$status" -eq 1 ]
        [[ "$output" =~ John\ the\ Ripper ]]
    else
        skip "john binary not found"
    fi
}

@test "John the Ripper: Functional hash cracking against test fixture" {
    if command -v john >/dev/null 2>&1 && [ -f "${TEST_DIR}/metasploitable.passwd" ]; then
        POT_FILE=$(mktemp)
        run john --pot="${POT_FILE}" "${TEST_DIR}/metasploitable.passwd"
        rm -f "${POT_FILE}"
        [ "$status" -eq 0 ]
    else
        skip "john or test fixture not found"
    fi
}

# ------------------------------------------------------------------------------
# 5. Web Application Auditing & Screen Capture
# ------------------------------------------------------------------------------
@test "Nikto: Verifies Nikto web server scanner execution" {
    if command -v nikto >/dev/null 2>&1; then
        run nikto -Version
        [ "$status" -eq 0 ]
        [[ "$output" =~ Nikto ]]
    else
        skip "nikto binary not found"
    fi
}

@test "GoWitness: Verifies GoWitness web screenshot utility" {
    if command -v gowitness >/dev/null 2>&1; then
        run gowitness version
        [ "$status" -eq 0 ]
    else
        skip "gowitness binary not found"
    fi
}

@test "OWASP ZAP: Verifies ZAP entrypoint availability" {
    if [ -x /usr/local/bin/zap ] || [ -d /opt/pentos/apps/zap ]; then
        [ -f /opt/pentos/apps/zap/zap.sh ] || [ -x /usr/local/bin/zap ]
    else
        skip "OWASP ZAP not installed"
    fi
}

# ------------------------------------------------------------------------------
# 6. Network Exploitation & Enumeration
# ------------------------------------------------------------------------------
@test "NetExec: Verifies nxc CLI tool execution" {
    if command -v nxc >/dev/null 2>&1; then
        run nxc --version
        [ "$status" -eq 0 ] || [ "$status" -eq 1 ]
    elif command -v netexec >/dev/null 2>&1; then
        run netexec --version
        [ "$status" -eq 0 ] || [ "$status" -eq 1 ]
    else
        skip "netexec binary not found"
    fi
}

@test "Metasploit: Verifies msfconsole CLI tool availability" {
    if command -v msfconsole >/dev/null 2>&1; then
        run msfconsole -v
        [ "$status" -eq 0 ]
        [[ "$output" =~ Framework\ Version ]]
    else
        skip "msfconsole binary not found"
    fi
}

# ------------------------------------------------------------------------------
# 7. Software Defined Radio (SDR)
# ------------------------------------------------------------------------------
@test "RTL-SDR: Verifies rtl_test utility availability" {
    if command -v rtl_test >/dev/null 2>&1; then
        run rtl_test -h
        [ "$status" -eq 1 ] || [ "$status" -eq 0 ]
    else
        skip "rtl_test not installed"
    fi
}

@test "HackRF: Verifies hackrf_info utility availability" {
    if command -v hackrf_info >/dev/null 2>&1; then
        run hackrf_info -h
        [ "$status" -eq 0 ] || [ "$status" -eq 1 ]
    else
        skip "hackrf_info not installed"
    fi
}

@test "GNU Radio: Verifies GNU Radio Python 3 module import" {
    run python3 -c "import gnuradio; print(gnuradio.__version__)"
    if [ "$status" -eq 0 ]; then
        [[ "$output" =~ ^3\.1[0-9] ]]
    else
        skip "gnuradio python module not installed in host environment"
    fi
}

# ------------------------------------------------------------------------------
# 8. Security Hardening & Compliance Baselines
# ------------------------------------------------------------------------------
@test "Authselect: Verifies declarative PAM profile integrity" {
    if command -v authselect >/dev/null 2>&1; then
        run authselect check
        [ "$status" -eq 0 ]
    else
        skip "authselect not installed on host"
    fi
}

@test "Crypto Policies: Verifies active cryptographic policy" {
    if command -v update-crypto-policies >/dev/null 2>&1; then
        run update-crypto-policies --check
        [ "$status" -eq 0 ]
    else
        skip "update-crypto-policies not installed on host"
    fi
}

@test "OpenSCAP: Verifies RHEL 10 Security Guide Datastream availability" {
    if [ -f /usr/share/xml/scap/ssg/content/ssg-rhel10-ds.xml ]; then
        run oscap info /usr/share/xml/scap/ssg/content/ssg-rhel10-ds.xml
        [ "$status" -eq 0 ]
    else
        skip "ssg-rhel10-ds.xml datastream not present on host"
    fi
}
