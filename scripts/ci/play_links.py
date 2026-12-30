"""play_links.py <manifest.xml>

Reads an app's verified links from its manifest (apkanalyzer manifest print):
every intent-filter with android:autoVerify="true". Prints two lines:
  hosts: the hosts that must verify, space separated
  urls:  one https link per host and path prefix, space separated
Within one intent-filter Android combines every <data> host with every path,
so the links do too.
"""

import sys
import xml.etree.ElementTree as ET

A = "{http://schemas.android.com/apk/res/android}"
# A code every invite path accepts (/c/ takes 6 to 32 letters and digits, /f/ 4 to 32).
CODE = "Gate1234"

hosts, urls = [], []
for f in ET.parse(sys.argv[1]).getroot().iter("intent-filter"):
    if f.get(A + "autoVerify") != "true":
        continue
    data = f.findall("data")
    fh = [d.get(A + "host") for d in data if d.get(A + "host")]
    fp = [d.get(A + "pathPrefix") or d.get(A + "path") for d in data]
    fp = [p for p in fp if p] or ["/"]
    for h in fh:
        if h not in hosts:
            hosts.append(h)
        for p in fp:
            u = f"https://{h}{p.rstrip('/')}/{CODE}"
            if u not in urls:
                urls.append(u)

print(" ".join(hosts))
print(" ".join(urls))
