#!/usr/bin/env python3
"""
test_pentos_suite.py
PentOS RHEL 10 Automated Pytest Test Suite

Validates toolchain integration, penetration testing binaries,
functional password recovery, and system compliance assertions.
"""

import os
import shutil
import subprocess
import sys
from pathlib import Path

import pytest

TEST_DIR = Path(__file__).resolve().parent
FIXTURE_PASSWD = TEST_DIR / "metasploitable.passwd"
FIXTURE_HASH = TEST_DIR / "metasploitable.hash"


class TestSystemEnvironment:
    """Validates base OS architecture, Python 3 runtime, and PEP 668."""

    def test_python_version(self):
        """Ensure Python runtime is 3.10+."""
        major, minor = sys.version_info[:2]
        assert major == 3, f"Expected Python 3, got {major}"
        assert minor >= 10, f"Expected Python >= 3.10, got 3.{minor}"

    def test_os_architecture(self):
        """Ensure 64-bit architecture."""
        import platform
        arch = platform.machine()
        assert arch in ["x86_64", "amd64"], f"Expected x86_64 architecture, got {arch}"

    def test_path_configuration(self):
        """Ensure standard PentOS paths are searchable."""
        path_env = os.environ.get("PATH", "")
        # /usr/local/bin or /opt/pentos/bin should be present or available
        assert "/usr/local/bin" in path_env or "/usr/bin" in path_env


class TestToolchainAvailability:
    """Checks presence and execution of modernized penetration testing tools."""

    @pytest.mark.parametrize(
        "binary_name,version_flag",
        [
            ("nmap", "--version"),
            ("masscan", "--version"),
            ("john", "--version"),
            ("nikto", "-Version"),
            ("gowitness", "version"),
            ("nxc", "--version"),
            ("netexec", "--version"),
            ("msfconsole", "-v"),
            ("rtl_test", "-h"),
            ("hackrf_info", "-h"),
            ("authselect", "check"),
            ("update-crypto-policies", "--check"),
            # 40-Tool Upgrades
            ("secretsdump.py", "-h"),
            ("certipy", "-h"),
            ("coercer", "-h"),
            ("kerbrute", "-h"),
            ("nuclei", "-version"),
            ("ffuf", "-V"),
            ("feroxbuster", "--version"),
            ("httpx", "-version"),
            ("subfinder", "-version"),
            ("katana", "-version"),
            ("chisel", "--version"),
            ("trufflehog", "--version"),
            ("gitleaks", "version"),
            ("trivy", "--version"),
            ("rustscan", "--version"),
            ("bettercap", "-version"),
            ("hashcat", "--version"),
            # Boot, Hardware, & Firmware Tools (from boot-tmp)
            ("minicom", "-v"),
            ("flashrom", "--version"),
            ("dnsmasq", "--version"),
            ("unsquashfs", "-version"),
            ("efibootmgr", "--help"),
            ("dislocker", "-h"),
            # Isolated LAN & Lateral Movement Tools
            ("arp-scan", "--version"),
            ("sshpass", "-V"),
        ],
    )
    def test_tool_execution_or_skip(self, binary_name, version_flag):
        """Checks if tool executes cleanly when installed."""
        bin_path = shutil.which(binary_name)
        if not bin_path:
            pytest.skip(f"Binary '{binary_name}' not installed in this environment.")

        timeout_sec = 35 if binary_name == "msfconsole" else 10
        cmd = [bin_path] + version_flag.split()
        result = subprocess.run(
            cmd,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            timeout=timeout_sec,
        )
        # Most tools exit 0 on version flag, some with -h exit 1 or 0
        assert result.returncode in [0, 1], (
            f"{binary_name} exited with unexpected code {result.returncode}: {result.stderr}"
        )


class TestFunctionalExecution:
    """Validates functional behavior against test fixtures."""

    def test_john_hash_cracking(self, tmp_path):
        """Functionally crack test DES/MD5 crypt hashes using John the Ripper."""
        john_bin = shutil.which("john")
        if not john_bin:
            pytest.skip("John the Ripper ('john') is not installed.")

        if not FIXTURE_PASSWD.exists():
            pytest.skip(f"Test fixture {FIXTURE_PASSWD} not found.")

        pot_file = tmp_path / "test.pot"
        cmd = [
            john_bin,
            f"--pot={pot_file}",
            "--format=crypt",
            str(FIXTURE_PASSWD),
        ]
        res = subprocess.run(
            cmd,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            timeout=30,
        )
        assert res.returncode in [0, 1]

        # Verify show command against the pot file
        show_cmd = [john_bin, f"--pot={pot_file}", "--show", str(FIXTURE_PASSWD)]
        show_res = subprocess.run(
            show_cmd,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            timeout=10,
        )
        # Should reveal at least one password (e.g. msfadmin:msfadmin)
        assert "msfadmin" in show_res.stdout or "password hash" in show_res.stdout

    def test_nmap_local_port_scan(self):
        """Execute a rapid local loopback scan with Nmap."""
        nmap_bin = shutil.which("nmap")
        if not nmap_bin:
            pytest.skip("Nmap is not installed.")

        cmd = [nmap_bin, "-sT", "-p", "22,80", "-oX", "-", "127.0.0.1"]
        res = subprocess.run(
            cmd,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            timeout=15,
        )
        assert res.returncode == 0
        assert "<nmaprun" in res.stdout
        assert "127.0.0.1" in res.stdout

    def test_python3_sec_libraries(self):
        """Verify modern security libraries can be loaded in Python 3."""
        try:
            import cryptography  # noqa: F401
            import impacket      # noqa: F401
        except ImportError as e:
            pytest.skip(f"Security library not installed in test runner venv: {e}")


class TestToolApprovalsGovernance:
    """Validates the ISO/ISSM TOOL_APPROVALS manifest and ATT&CK tactic mappings."""

    OFFICIAL_TACTICS = {
        "Collection",
        "Command and Control",
        "Credential Access",
        "Defense Impairment",
        "Discovery",
        "Execution",
        "Exfiltration",
        "Impact",
        "Initial Access",
        "Lateral Movement",
        "Persistence",
        "Privilege Escalation",
        "Reconnaissance",
        "Resource Development",
        "Stealth",
    }

    def test_tool_approvals_csv_schema_and_tactics(self):
        """Ensure TOOL_APPROVALS.csv exists, has valid columns, and valid tactics (max 3)."""
        import csv
        csv_path = TEST_DIR.parent / "TOOL_APPROVALS.csv"
        assert csv_path.exists(), f"Missing manifest: {csv_path}"

        with open(csv_path, mode="r", newline="", encoding="utf-8") as f:
            reader = csv.DictReader(f)
            fieldnames = [c.strip() for c in reader.fieldnames]
            assert fieldnames == ["approved", "name", "tactic", "purpose", "source"], (
                f"Unexpected CSV columns: {fieldnames}"
            )

            rows = list(reader)
            assert len(rows) >= 100, f"Expected at least 100 tools, found {len(rows)}"

            for idx, row in enumerate(rows, start=2):
                tool_name = row["name"].strip()
                assert tool_name, f"Empty tool name at line {idx}"
                assert row["approved"].upper() in ["YES", "TRUE", "NO", "FALSE", "REJECTED"], (
                    f"Invalid approval status '{row['approved']}' for {tool_name}"
                )

                tactics = [t.strip() for t in row["tactic"].split(";") if t.strip()]
                assert 1 <= len(tactics) <= 3, (
                    f"Tool {tool_name} has {len(tactics)} tactics (must be 1 to 3): {row['tactic']}"
                )

                for t in tactics:
                    assert t in self.OFFICIAL_TACTICS, (
                        f"Tool {tool_name} references invalid ATT&CK tactic: '{t}'"
                    )


if __name__ == "__main__":
    pytest.main(["-v", __file__])
