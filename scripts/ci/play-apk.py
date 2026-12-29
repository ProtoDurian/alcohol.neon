"""play-apk.py <package> <versionCode> <out.apk>

Downloads the universal APK Play generated and signed for a release: what a
Play install of that versionCode gets (Play's signing key, Play's build of the
bundle). Play makes it a few minutes after the upload, so this waits up to
20 minutes for it.

Env: GOOGLE_PLAY_SERVICE_ACCOUNT_JSON (the Play publishing service account).
"""

import json
import os
import sys
import time

from google.auth.transport.requests import AuthorizedSession
from google.oauth2 import service_account

pkg, vc, out = sys.argv[1], sys.argv[2], sys.argv[3]
creds = service_account.Credentials.from_service_account_info(
    json.loads(os.environ["GOOGLE_PLAY_SERVICE_ACCOUNT_JSON"]),
    scopes=["https://www.googleapis.com/auth/androidpublisher"],
)
s = AuthorizedSession(creds)
base = f"https://androidpublisher.googleapis.com/androidpublisher/v3/applications/{pkg}/generatedApks/{vc}"

deadline = time.time() + 20 * 60
while True:
    res = s.get(base)
    body = res.json() if res.ok else {}
    uni = next(
        (a for a in body.get("generatedApks", []) if a.get("generatedUniversalApk")),
        None,
    )
    if uni:
        break
    if time.time() > deadline:
        sys.exit(f"Play has no universal APK for {pkg} {vc}: {res.status_code} {json.dumps(body)[:300]}")
    time.sleep(30)

print("signed by", uni.get("certificateSha256Hash"))
r = s.get(
    f"{base}/downloads/{uni['generatedUniversalApk']['downloadId']}:download",
    params={"alt": "media"},
)
r.raise_for_status()
with open(out, "wb") as f:
    f.write(r.content)
print("saved", out, len(r.content), "bytes")
