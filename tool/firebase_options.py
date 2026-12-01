#!/usr/bin/env python3
"""Writes the real lib/firebase_options.dart for Tada's Firebase project.

It reads the project's web and Android apps from Firebase's Management API, as
`flutterfire configure` would (which needs `firebase login`; this needs only gcloud), plus
the web OAuth client id that Google sign-in on Android passes to the Credential Manager,
which exists once the Google sign-in provider is switched on in the Firebase console.

    python3 tool/firebase_options.py --account <google account> <project id>
    python3 tool/firebase_options.py --account ... <project id> --copy-to ~/Downloads/tada-move-to-new-mac

The file goes to ~/Library/Application Support/Tada/firebase/firebase_options.dart (--out to
change it), where tool/apk.sh and tool/mac.sh copy it from. It holds the project's API keys:
it never goes in this public repo (ARCHITECTURE.md, Sync). Access tokens come from
`gcloud auth print-access-token --account ...` and are only ever held in memory. Stdlib only.
"""

import argparse
import base64
import datetime
import json
import os
import shutil
import subprocess
import sys

PACKAGE = "dev.ranjit.tada"
FIREBASE = "https://firebase.googleapis.com/v1beta1"
IDENTITY = "https://identitytoolkit.googleapis.com/admin/v2"


class Api:
    def __init__(self, account, project):
        self.project = project
        self.token = subprocess.run(
            ["gcloud", "auth", "print-access-token", "--account", account],
            check=True,
            capture_output=True,
            text=True,
        ).stdout.strip()

    def get(self, url, missing_ok=False):
        # curl, not urllib: it uses macOS's certificates whatever python3 this is. The token
        # goes in on stdin, so it never shows in a process list.
        result = subprocess.run(
            ["curl", "-sS", "-H", "@-", "-H", f"x-goog-user-project: {self.project}",
             "-w", "\n%{http_code}", url],
            input=f"Authorization: Bearer {self.token}\n",
            capture_output=True,
            text=True,
        )
        if result.returncode != 0:
            sys.exit(f"firebase_options: couldn't reach {url}: {result.stderr.strip()}")
        body, _, code = result.stdout.rpartition("\n")
        if code == "404" and missing_ok:
            return None
        if code != "200":
            sys.exit(f"firebase_options: {url} answered {code}: {body[:300]}")
        return json.loads(body)


def options(name, values, keys):
    lines = [f"  static const FirebaseOptions {name} = FirebaseOptions("]
    lines += [f"    {key}: '{values[key]}'," for key in keys if values.get(key)]
    lines.append("  );")
    return "\n".join(lines)


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("project", help="the Firebase project id, e.g. tada-olf3w0")
    parser.add_argument("--account", required=True, help="the gcloud account that owns it")
    parser.add_argument(
        "--out",
        default=os.path.expanduser(
            "~/Library/Application Support/Tada/firebase/firebase_options.dart"
        ),
    )
    parser.add_argument("--copy-to", help="also copy the file into this folder")
    args = parser.parse_args()

    api = Api(args.account, args.project)
    base = f"{FIREBASE}/projects/{args.project}"

    web_apps = api.get(f"{base}/webApps").get("apps", [])
    if not web_apps:
        sys.exit("firebase_options: the project has no web app")
    web = api.get(f"{base}/webApps/{web_apps[0]['appId']}/config")

    android_apps = [
        app
        for app in api.get(f"{base}/androidApps").get("apps", [])
        if app.get("packageName") == PACKAGE
    ]
    if not android_apps:
        sys.exit(f"firebase_options: the project has no Android app {PACKAGE}")
    config = api.get(f"{base}/androidApps/{android_apps[0]['appId']}/config")
    services = json.loads(base64.b64decode(config["configFileContents"]))
    client = next(
        c
        for c in services["client"]
        if c["client_info"]["android_client_info"]["package_name"] == PACKAGE
    )
    android = {
        "apiKey": client["api_key"][0]["current_key"],
        "appId": client["client_info"]["mobilesdk_app_id"],
        "messagingSenderId": services["project_info"]["project_number"],
        "projectId": services["project_info"]["project_id"],
        "storageBucket": services["project_info"].get("storage_bucket", ""),
    }

    google = api.get(
        f"{IDENTITY}/projects/{args.project}/defaultSupportedIdpConfigs/google.com",
        missing_ok=True,
    )
    client_id = (google or {}).get("clientId") if (google or {}).get("enabled") else None
    client_line = f"'{client_id}'" if client_id else "null"

    today = datetime.date.today().isoformat()
    text = f"""// Tada's Firebase project {args.project} (ARCHITECTURE.md, Sync), in the shape FlutterFire's
// `flutterfire configure` writes; made by tool/firebase_options.py on {today}.
//
// It holds the project's API keys, so it stays out of the public repo: kept in
// ~/Library/Application Support/Tada/firebase/ (and the tada-move-to-new-mac folder), and
// tool/apk.sh and tool/mac.sh copy it to lib/firebase_options.dart (gitignored) before building
// lib/main_firebase.dart.
//
// ignore_for_file: type=lint
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {{
  static FirebaseOptions get currentPlatform {{
    if (kIsWeb) return web;
    switch (defaultTargetPlatform) {{
      case TargetPlatform.android:
        return android;
      default:
        throw UnsupportedError('Tada syncs on Android and the web only.');
    }}
  }}

{options('web', web, ['apiKey', 'appId', 'messagingSenderId', 'projectId', 'authDomain', 'storageBucket', 'measurementId'])}

{options('android', android, ['apiKey', 'appId', 'messagingSenderId', 'projectId', 'storageBucket'])}
}}

/// The project's web OAuth client id ("Web client (auto created by Google Service)"), which
/// Google sign-in on Android passes to the Credential Manager. Firebase creates that client when
/// the Google sign-in provider is switched on in the console; while this is null, Android can't
/// sign in (the web can), and tool/release.sh refuses to publish.
const String? googleServerClientId = {client_line};
"""
    os.makedirs(os.path.dirname(args.out), exist_ok=True)
    with open(args.out, "w") as out:
        out.write(text)
    os.chmod(args.out, 0o600)
    print(f"firebase_options: wrote {args.out}")
    if args.copy_to:
        target = os.path.join(os.path.expanduser(args.copy_to), "firebase_options.dart")
        shutil.copy2(args.out, target)
        print(f"firebase_options: copied it to {target}")
    if client_id:
        print("firebase_options: Google sign-in is on; Android has its client id")
    else:
        print(
            "firebase_options: Google sign-in isn't switched on yet, so Android can't sign in:"
            " switch it on in the Firebase console, then run this again"
        )
    return 0


if __name__ == "__main__":
    sys.exit(main())
