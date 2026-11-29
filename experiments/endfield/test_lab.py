# SPDX-License-Identifier: MPL-2.0

"""Tests for the freeze recorder parsers in lab.py."""

import json
import plistlib
from datetime import UTC, datetime

import installer
import lab
import pytest

VM_STAT = """\
Mach Virtual Memory Statistics: (page size of 16384 bytes)
Pages free:                                    74209.
Pages active:                                 377762.
Pages occupied by compressor:                  41459.
Swapins:                                        123.
Swapouts:                                       456.
"""


def test_parse_vm_stat_reads_bytes_and_counters():
    assert lab.parse_vm_stat(VM_STAT) == {
        "freeBytes": 74209 * 16384,
        "compressedBytes": 41459 * 16384,
        "swapins": 123,
        "swapouts": 456,
    }


def test_parse_swap_usage_converts_units():
    text = "vm.swapusage: total = 2.00G  used = 512.50M  free = 1536.00M  (encrypted)"
    assert lab.parse_swap_usage(text) == {
        "totalBytes": 2 * 1024**3,
        "usedBytes": 537_395_200,
        "freeBytes": 1_610_612_736,
    }


def test_parse_memory_pressure_prefers_the_level():
    assert lab.parse_memory_pressure("The system has memory pressure level: warn") == {
        "level": "warn"
    }


def test_parse_memory_pressure_accepts_the_free_percentage():
    text = (
        "The system has 17179869184 (1048576 pages with a page size of 16384).\n"
        "System-wide memory free percentage: 81%\n"
    )
    assert lab.parse_memory_pressure(text) == {"freePercent": 81}


def test_parse_gpu_statistics_keeps_the_known_counters():
    payload = plistlib.dumps(
        [
            {
                "PerformanceStatistics": {
                    "Device Utilization %": 13,
                    "In use system memory": 914_685_952,
                    "Alloc system memory": 1_672_839_168,
                    "recoveryCount": 0,
                    "Tiler Utilization %": 13,
                }
            }
        ]
    )
    assert lab.parse_gpu_statistics(payload) == {
        "Device Utilization %": 13,
        "In use system memory": 914_685_952,
        "Alloc system memory": 1_672_839_168,
        "recoveryCount": 0,
    }


def test_parse_gpu_statistics_rejects_malformed_output():
    assert lab.parse_gpu_statistics(b"<plist><array>") is None


@pytest.mark.parametrize(
    ("alloc", "limit", "expected"),
    [
        (
            10 * 1024**3 + 1,
            10 * 1024**3,
            lab.GuardTrigger(lab.GuardKind.GPU_ALLOC, 10 * 1024**3 + 1, 10 * 1024**3),
        ),
        (10 * 1024**3, 10 * 1024**3, None),
        (65 * 1024**3, 0, None),
        (None, 10 * 1024**3, None),
    ],
)
def test_gpu_alloc_trigger_fires_only_above_the_limit(alloc, limit, expected):
    assert lab.gpu_alloc_trigger(alloc, limit) == expected


@pytest.mark.parametrize(
    ("message", "fires"),
    [
        ("IOGPUCommandDescriptor::prepare: remainingBytes < 0", True),
        ("IOGPUMemory: allocation exceeded the wired limit", True),
        ("AppleARMIODevice: unrelated message", False),
    ],
)
def test_kernel_fault_trigger_matches_iogpu_faults(message, fires):
    line = json.dumps({"eventMessage": message, "processID": 0})
    expected = lab.GuardTrigger(lab.GuardKind.KERNEL_FAULT, message, None)
    assert lab.kernel_fault_trigger(line) == (expected if fires else None)


def test_kernel_fault_trigger_skips_the_stream_banner():
    assert lab.kernel_fault_trigger("Filtering the log data using ...") is None


@pytest.mark.parametrize(
    ("message", "fires"),
    [
        ("AGX: Channel error 2", True),
        ("AGX: exceeded compiled variants footprint limit", False),
        ("IOGPUCommandDescriptor::prepare: remainingBytes < 0", False),
    ],
)
def test_gpu_hang_trigger_matches_only_channel_errors(message, fires):
    line = json.dumps({"eventMessage": message, "processID": 0})
    expected = lab.GuardTrigger(lab.GuardKind.GPU_HANG, message, None)
    assert lab.gpu_hang_trigger(line) == (expected if fires else None)


def test_gpu_hang_message_names_the_kernel_line():
    line = json.dumps({"eventMessage": "AGX: Channel error 2", "processID": 0})
    trigger = lab.gpu_hang_trigger(line)
    assert trigger.message() == (
        "the kernel logged an AGX GPU channel error (AGX: Channel error 2); ending the prefix"
    )


def test_resolve_game_dir_prefers_environment_then_state_file_then_lab(tmp_path):
    assert installer.resolve_game_dir(tmp_path, {}) == tmp_path / "game"
    installer.save_game_dir(tmp_path, tmp_path / "saved")
    assert installer.resolve_game_dir(tmp_path, {}) == tmp_path / "saved"
    environ = {installer.GAME_DIR_ENVIRONMENT: str(tmp_path / "env")}
    assert installer.resolve_game_dir(tmp_path, environ) == tmp_path / "env"


def test_parse_ps_samples_reads_pid_rss_name_and_command():
    text = (
        "  101  1024 wine64-preloader wine64-preloader C:\\stepministrator\\stepministrator.exe\n"
        "  102  2048 Endfield.exe G:\\Endfield.exe -launcher_lang=en-us\n"
    )
    samples = lab.parse_ps_samples(text)
    assert [(sample.pid, sample.resident, sample.name) for sample in samples] == [
        (101, 1024 * 1024, "wine64-preloader"),
        (102, 2048 * 1024, "Endfield.exe"),
    ]
    assert samples[1].command == "G:\\Endfield.exe -launcher_lang=en-us"


def test_game_usage_sums_wine_processes_and_finds_the_game():
    text = (
        "  101  1024 wine64-preloader wine64-preloader C:\\stepministrator\\stepministrator.exe\n"
        "  102  2048 wine64-preloader wine64-preloader G:\\Endfield.exe -launcher_lang=en-us\n"
        "  103  4096 wineserver wineserver\n"
        "  200   512 bash bash -c grep Endfield.exe\n"
    )
    assert lab.game_usage(text) == ([102], (1024 + 2048 + 4096) * 1024)


def test_runtime_from_processes_reads_the_binary_path(tmp_path):
    (tmp_path / "bin").mkdir()
    (tmp_path / "bin/wineserver").touch()
    text = f"  42  2048 wineserver {tmp_path}/bin/wineserver -w\n"
    assert lab.runtime_from_processes(text) == tmp_path


def test_runtime_from_processes_ignores_commands_without_a_runtime():
    text = "  42  2048 bash bash -c ls /nonexistent/bin/wine64\n"
    assert lab.runtime_from_processes(text) is None


def test_is_freeze_report_selects_windowserver_and_skips_unrelated():
    assert lab.is_freeze_report(
        "WindowServer_2026-11-26-231701_Mina.userspace_watchdog_timeout.spin"
    )
    assert lab.is_freeze_report("gpuEvent-WindowServer-2026-11-22-193357.ips")
    assert not lab.is_freeze_report("ContextStoreAgent-2026-11-22-084542.ips")


def test_last_record_time_skips_a_partial_tail():
    text = (
        '{"timestamp":"2026-11-26T23:16:57Z"}\n'
        '{"timestamp":"2026-11-26T23:16:58Z"}\n'
        '{"timestamp":"2026-11-26T23:1'
    )
    assert lab.last_record_time(text) == datetime(2026, 11, 26, 23, 16, 58, tzinfo=UTC)


LAUNCHER_LATEST = {
    "action": 1,
    "version": "1.6.0",
    "request_version": "",
    "zip_package_url": "https://launcher.hg-cdn.com/TiaytKBUIEdoEwRT/launcher/6/6/official/1.6.0_s2nHVJbcPQrJnjb8/2BI9Aq6G/GRYPHLINK_v1.6.0.1612_6_6_official.zip",
    "md5": "d4575a6643792fae65ffcff58beb704c",
    "package_size": "117679901",
    "total_size": "375902887",
    "description": "",
}


def test_parse_launcher_latest_reads_the_version_url_md5_and_size():
    assert lab.parse_launcher_latest(LAUNCHER_LATEST) == lab.LauncherRelease(
        version="1.6.0",
        url="https://launcher.hg-cdn.com/TiaytKBUIEdoEwRT/launcher/6/6/official/1.6.0_s2nHVJbcPQrJnjb8/2BI9Aq6G/GRYPHLINK_v1.6.0.1612_6_6_official.zip",
        md5="d4575a6643792fae65ffcff58beb704c",
        size=117679901,
    )


@pytest.mark.parametrize(
    "override",
    [
        {"zip_package_url": "https://evil.example.com/GRYPHLINK.zip"},
        {"md5": "d4575a66"},
        {"version": "../1.6.0"},
    ],
)
def test_parse_launcher_latest_rejects_unsafe_responses(override):
    with pytest.raises(installer.InstallError):
        lab.parse_launcher_latest({**LAUNCHER_LATEST, **override})


LAUNCHER_ZIP_NAMES = [
    "Games.exe",
    "Launcher.exe",
    "Qt5Core.dll",
    "plugins/platforms/qwindows.dll",
]


def test_check_launcher_zip_accepts_the_flat_layout():
    lab.check_launcher_zip(LAUNCHER_ZIP_NAMES)


@pytest.mark.parametrize(
    "name", ["/etc/passwd", "../Games.exe", "plugins/../../x.dll", "..\\x.dll"]
)
def test_check_launcher_zip_rejects_unsafe_members(name):
    with pytest.raises(installer.InstallError, match="unsafe paths"):
        lab.check_launcher_zip([*LAUNCHER_ZIP_NAMES, name])


def test_check_launcher_zip_requires_games_exe():
    with pytest.raises(installer.InstallError, match="no Games.exe"):
        lab.check_launcher_zip(["Launcher.exe"])


@pytest.mark.parametrize(
    ("text", "overrides", "expected"),
    [
        (
            "a=1\nenable-pso-warmup=1\nb=2\n",
            [("enable-pso-warmup", "0")],
            "a=1\nenable-pso-warmup=0\nb=2\n",
        ),
        ("a=1\n", [("new-key", "x")], "a=1\nnew-key=x\n"),
        (
            "# note\nkey=old=value\nfoo=1",
            [("key", "new"), ("bar", "2")],
            "# note\nkey=new\nfoo=1\nbar=2\n",
        ),
    ],
)
def test_apply_boot_overrides_replaces_appends_and_keeps_other_lines(
    text, overrides, expected
):
    assert lab.apply_boot_overrides(text, overrides) == expected
