"""Install CI's development profiles and configure manual signing for both targets."""
import base64
import os
from pathlib import Path
import plistlib
import subprocess


def main():
    temporary = Path(os.environ["RUNNER_TEMP"])
    installed = Path.home() / "Library/Developer/Xcode/UserData/Provisioning Profiles"
    installed.mkdir(parents=True, exist_ok=True)
    targets = [
        ("LianAiKeyboard", "com.lianai.keyboard.ios", "APP_PROFILE_BASE64"),
        ("LianAiKeyboardExtension", "com.lianai.keyboard.ios.Keyboard", "KEYBOARD_PROFILE_BASE64"),
    ]
    teams = set()
    profiles = {}
    settings = []
    for target, bundle_id, variable in targets:
        raw = base64.b64decode(os.environ[variable], validate=True)
        decoded = subprocess.check_output(["security", "cms", "-D"], input=raw)
        profile = plistlib.loads(decoded)
        entitlements = profile["Entitlements"]
        prefix = profile["ApplicationIdentifierPrefix"][0]
        if (not entitlements.get("get-task-allow") or not profile.get("ProvisionedDevices")
                or entitlements["application-identifier"] != f"{prefix}.{bundle_id}"):
            raise ValueError(f"Expected a development profile for {bundle_id}")
        teams.add(profile["TeamIdentifier"][0])
        uuid = profile["UUID"]
        (installed / f"{uuid}.mobileprovision").write_bytes(raw)
        profiles[bundle_id] = uuid
        settings.append(f"PROFILE_{target} = {uuid}")

    if len(teams) != 1:
        raise ValueError("Both development profiles must belong to the same team")
    team = teams.pop()
    settings.extend([
        f"DEVELOPMENT_TEAM = {team}",
        "CODE_SIGN_STYLE = Manual",
        "CODE_SIGN_IDENTITY = Apple Development",
        "PROVISIONING_PROFILE_SPECIFIER = $(PROFILE_$(TARGET_NAME))",
    ])
    (temporary / "Development.xcconfig").write_text("\n".join(settings) + "\n")
    options = {
        "method": "debugging",
        "teamID": team,
        "signingStyle": "manual",
        "signingCertificate": "Apple Development",
        "provisioningProfiles": profiles,
        "manageAppVersionAndBuildNumber": False,
    }
    (temporary / "DevelopmentExport.plist").write_bytes(plistlib.dumps(options))


if __name__ == "__main__":
    main()
