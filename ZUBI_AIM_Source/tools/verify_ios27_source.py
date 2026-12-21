#!/usr/bin/env python3
"""Static regression guard for ZUBI AIM's VPN-free iOS 26-27 access path.

Run from anywhere: python3 tools/verify_ios27_source.py
Exits non-zero if the LocalDevVPN / RemotePairing / Airlift tunnel code is
referenced again or if the PROXY IPA OB56 worse_query + MCM path is removed.
"""
from __future__ import annotations

import plistlib
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
APP = ROOT / "AppNew" / "ThreeOneOSFive"
PBX = ROOT / "AppNew" / "ThreeOneOSFive.xcodeproj" / "project.pbxproj"

failures: list[str] = []
checks = 0


def check(name: str, condition: bool, detail: str = "") -> None:
    global checks
    checks += 1
    if not condition:
        failures.append(f"{name}: {detail}" if detail else name)


def read(path: Path) -> str:
    return path.read_text(encoding="utf-8")


# 1. No VPN / pairing / Airlift tunnel implementation remains in the app or project.
forbidden = [
    "LocalDevVPN",
    "RemotePairing",
    "AirliftBridge",
    "AirliftFFI",
    "airlift_ffi",
    "al_log_init",
    "NSBonjourServices",
    "NSLocalNetworkUsageDescription",
]
scanned = list(APP.rglob("*.swift")) + list(APP.rglob("*.m")) + list(APP.rglob("*.h")) + list(APP.rglob("*.c"))
scanned += [PBX, APP / "Info.plist", APP / "3105.entitlements"]
for path in scanned:
    text = read(path)
    for token in forbidden:
        check(f"no {token}", token not in text, f"{path.relative_to(ROOT)} still contains {token!r}")

for removed in [
    APP / "helpers" / "LocalDevVPNBridge.swift",
    APP / "helpers" / "RemotePairingAdvertiser.swift",
    APP / "views" / "RemotePairingSheetView.swift",
]:
    check("removed VPN source", not removed.exists(), str(removed.relative_to(ROOT)))

check("removed Airlift framework", not (ROOT / "AppNew" / "Frameworks").exists())
check("removed VPN tests", not (ROOT / "tools" / "test_localdevvpn_detection.py").exists())

# 2. PROXY IPA OB56 iOS 26-27 path: worse_query (App Group) + MCM lookup + bad_query fallback.
container_store = read(APP / "helpers" / "ContainerStore.swift")
check("worse_query direct MCM resolve", "MCMContainerPathForIdentifier(2, bundleID, false, &pathError)" in container_store)
check("worse_query direct grant", "let handle = grantContainerAccess(directPath)" in container_store)
check("installed apps MCM fallback", "MCMContainerPathForIdentifier(2, bundleID, false, &lookupError)" in container_store)
check("metadata artifact match", "matchesContainerByBundleArtifacts" in container_store)
check("worse_query root scan", "worse_query root scan resolved" in container_store)

bad_query = read(APP / "exploit" / "bad_query.c")
check("worse_query_grant implementation", "int64_t worse_query_grant(" in bad_query)
check("SecTask App Group reader", "bad_query_sec_task_app_groups" in bad_query)
mcm_header = read(APP / "exploit" / "mcm_bridge.h")
check("MCMContainerPathForIdentifier declaration", "MCMContainerPathForIdentifier" in mcm_header)

kernel = read(APP / "helpers" / "KernelExploit.swift")
check("SecTask primary app group", "secTaskAppGroups.first ?? mobileprovisionAppGroups.first" in kernel)
support = read(APP / "helpers" / "SupportPolicy.swift")
check("iOS 27 support kept", "if major == 26 || major == 27" in support)
check("18.7.2-10 tunnel support removed", "patch >= 2 && patch <= 10" not in support)

device_patch = read(APP / "helpers" / "DevicePatchService.swift")
check("direct POSIX write kept", "Tier 1: Thử ghi trực tiếp POSIX" in device_patch)
check("readback verification kept", "static func verifiedRuleState(for rule: PatchRule)" in device_patch)
check("no Airlift staging", "stagingDir" not in device_patch)

# 3. Entitlements: App Group for worse_query only (matches PROXY OB56).
entitlements = plistlib.loads((APP / "3105.entitlements").read_bytes())
groups = entitlements.get("com.apple.security.application-groups", [])
check("App Group entitlement", "group.com.proxyvip.shared" in groups, repr(groups))
check("no keychain-access-groups", "keychain-access-groups" not in entitlements)
check("no associated-domains", "com.apple.developer.associated-domains" not in entitlements)

# 4. Info.plist / project version.
info = plistlib.loads((APP / "Info.plist").read_bytes())
check("Info.plist version", info.get("CFBundleShortVersionString") == "1.0.7", repr(info.get("CFBundleShortVersionString")))
check("Info.plist build", str(info.get("CFBundleVersion")) == "8", repr(info.get("CFBundleVersion")))
check("Info.plist display version", info.get("AppReleaseDisplayVersion") == "1.0.7")
check("no Bonjour keys in Info.plist", "NSBonjourServices" not in info and "NSLocalNetworkUsageDescription" not in info)

pbx = read(PBX)
check("pbx marketing version", pbx.count("MARKETING_VERSION = 1.0.7;") == 2)
check("pbx build version", pbx.count("CURRENT_PROJECT_VERSION = 8;") == 2)
check("pbx no Airlift link flag", "-lairlift_ffi" not in pbx)
check("pbx no removed source refs", "FF000011" not in pbx and "FF000013" not in pbx and "FF000015" not in pbx)
check("pbx no Airlift refs", "FF000020" not in pbx and "FF000021" not in pbx and "FF000028" not in pbx)
check("pbx braces balanced", pbx.count("{") == pbx.count("}"), f"{pbx.count('{')} vs {pbx.count('}')}")
check("pbx comments balanced", pbx.count("/*") == pbx.count("*/"))

# 5. Versioned server descriptor and docs.
server = read(ROOT / "ZUBI_AIM_Server.json")
check("server descriptor version", '"version": "1.0.7"' in server and '"build": "8"' in server)

workflow = ROOT.parent / ".github" / "workflows" / "build-zubi-aim.yml"
if workflow.exists():
    wf = read(workflow)
    check("workflow no VPN test", "test_localdevvpn" not in wf)
    check("workflow runs verify script", "tools/verify_ios27_source.py" in wf)

for path in [ROOT / "AppNew" / "ThreeOneOSFive" / "App.swift", ROOT / "tools" / "build_ipa.sh"]:
    check("migration artifact exists", path.exists(), str(path))

if failures:
    print(f"FAILED {len(failures)} of {checks} checks")
    for failure in failures:
        print(f" - {failure}")
    sys.exit(1)

print(f"PASS: {checks} static checks for the VPN-free ZUBI AIM iOS 26-27 access path")
