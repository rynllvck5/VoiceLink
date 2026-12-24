import json
import os
import urllib.error
import urllib.request

TOKEN = os.environ["GH_TOKEN"]
REPO = "rynllvck5/VoiceLink"
TAG = "v1.0.2"
NAME = "VoiceLink 1.0.2"
APK_NAME = "app-release.apk"
BODY = (
    "VoiceLink 1.0.2\n\n"
    "- Fixed the Speaker button during a call. Speaker on uses the loudspeaker. "
    "Speaker off uses the earpiece (like a normal phone call).\n"
    "- Connected wired headsets and Bluetooth earphones now work with the call audio.\n"
    "- If Bluetooth earphones connect during a call, the audio moves to them when "
    "the speaker is off.\n\n"
    "Download the APK below and install it on both phones. To update, install over the "
    "old version. Your settings stay."
)
HEADERS = {
    "Authorization": f"Bearer {TOKEN}",
    "Accept": "application/vnd.github+json",
    "X-GitHub-Api-Version": "2022-11-28",
    "User-Agent": "VoiceLink-Release",
}


def api(url, data=None, method=None, content_type=None):
    req = urllib.request.Request(url, data=data, method=method)
    for key, value in HEADERS.items():
        req.add_header(key, value)
    if content_type:
        req.add_header("Content-Type", content_type)
    with urllib.request.urlopen(req, timeout=600) as response:
        return json.loads(response.read().decode())


try:
    release = api(f"https://api.github.com/repos/{REPO}/releases/tags/{TAG}")
except urllib.error.HTTPError as error:
    if error.code != 404:
        raise
    payload = json.dumps(
        {
            "tag_name": TAG,
            "target_commitish": "main",
            "name": NAME,
            "body": BODY,
            "draft": False,
            "prerelease": False,
        }
    ).encode("utf-8")
    release = api(
        f"https://api.github.com/repos/{REPO}/releases",
        data=payload,
        method="POST",
        content_type="application/json",
    )
print("release:", release["html_url"])

for asset in release.get("assets", []):
    if asset["name"] == APK_NAME:
        api(asset["url"], method="DELETE")
        break

with open(os.environ["APK_PATH"], "rb") as apk_file:
    apk = apk_file.read()
print("apk bytes:", len(apk))
upload_url = release["upload_url"].split("{")[0] + f"?name={APK_NAME}"
asset = api(
    upload_url,
    data=apk,
    method="POST",
    content_type="application/vnd.android.package-archive",
)
print("asset:", asset["name"], asset["size"], asset["browser_download_url"])
