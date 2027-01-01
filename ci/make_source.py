"""Prints an AltStore-format source, which lets Feather list the app and offer updates."""
import datetime
import json
import os
import sys

version, ipa = sys.argv[1:]
repo = os.environ["GH_REPO"]
icon = f"https://raw.githubusercontent.com/{repo}/main/App/Resources/Assets.xcassets/AppIcon.appiconset/icon.png"
json.dump({
    "name": "Unibox",
    "identifier": "io.github.hugogaquere.unibox.source",
    "apps": [{
        "name": "Unibox",
        "bundleIdentifier": "io.github.hugogaquere.unibox",
        "developerName": repo.split("/")[0],
        "localizedDescription": "One inbox for WhatsApp, Instagram and Messenger, through your own Matrix server.",
        "iconURL": icon,
        "versions": [{
            "version": version,
            "date": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
            "size": os.path.getsize(ipa),
            "downloadURL": f"https://github.com/{repo}/releases/download/v{version}/Unibox.ipa",
            "minOSVersion": "17.0",
        }],
    }],
}, sys.stdout, indent=2)
