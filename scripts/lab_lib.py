#!/usr/bin/env python3
"""Shared helpers for OWASP Juice Shop lab tasks."""

import base64
import json
import os
import random
import shutil
import string
import subprocess
import time
import urllib.error
import urllib.request
from pathlib import Path

BASE_URL = "http://127.0.0.1:3000"
ARTIFACTS = Path("artifacts")
IMAGE_TAG = "bkimminich/juice-shop:v20.5.0"


def parse_body(raw):
    try:
        return json.loads(raw)
    except json.JSONDecodeError:
        return raw[:1000]


def request_json(method, path, payload=None, token=None, timeout=15):
    headers = {"Accept": "application/json"}
    data = None
    if payload is not None:
        data = json.dumps(payload).encode("utf-8")
        headers["Content-Type"] = "application/json"
    if token:
        headers["Authorization"] = "Bearer " + token
    req = urllib.request.Request(BASE_URL + path, data=data, headers=headers, method=method)
    try:
        with urllib.request.urlopen(req, timeout=timeout) as res:
            return res.status, parse_body(res.read().decode("utf-8", errors="replace"))
    except urllib.error.HTTPError as err:
        return err.code, parse_body(err.read().decode("utf-8", errors="replace"))


def wait_for_lab(timeout=120):
    deadline = time.time() + timeout
    last_error = ""
    url = BASE_URL + "/rest/admin/application-version"
    while time.time() < deadline:
        try:
            req = urllib.request.Request(url, headers={"Accept": "application/json"})
            with urllib.request.urlopen(req, timeout=5) as res:
                if res.status == 200:
                    print("The lab is ready.")
                    return
        except Exception as error:
            last_error = str(error)
        time.sleep(2)
    raise RuntimeError("The lab did not start in %s seconds: %s" % (timeout, last_error))


def capture_screenshot(name):
    chrome = None
    for candidate in ("google-chrome", "google-chrome-stable", "chromium", "chromium-browser"):
        chrome = shutil.which(candidate)
        if chrome:
            break
    if not chrome:
        print("No Chrome binary found. Skip the screenshot.")
        return None
    path = (ARTIFACTS / name).resolve()
    cmd = [
        chrome, "--headless=new", "--no-sandbox", "--disable-gpu",
        "--disable-dev-shm-usage", "--hide-scrollbars",
        "--window-size=1440,1000", "--virtual-time-budget=5000",
        "--screenshot=" + str(path), BASE_URL + "/",
    ]
    try:
        result = subprocess.run(cmd, capture_output=True, text=True, timeout=60)
        if result.returncode == 0 and path.exists():
            print("Screenshot saved: " + str(path))
            return name
        print("The screenshot command failed.")
        print(result.stderr[-1000:])
    except Exception as error:
        print("The screenshot command failed: " + str(error))
    return None


def decode_jwt_payload(token):
    try:
        part = token.split(".")[1]
        part += "=" * (-len(part) % 4)
        return json.loads(base64.urlsafe_b64decode(part).decode("utf-8"))
    except Exception:
        return {}


def random_suffix(length=8):
    alphabet = string.ascii_lowercase + string.digits
    return "".join(random.choice(alphabet) for _ in range(length))


def unwrap(body):
    if isinstance(body, dict) and "data" in body:
        return body["data"]
    return body


def create_user():
    email = "lab-" + random_suffix() + "@example.com"
    password = "LabPass!2345"
    status, body = request_json("POST", "/api/Users", payload={
        "email": email, "password": password, "passwordRepeat": password,
    })
    print("Register user: HTTP %s" % status)
    if status not in (200, 201):
        raise RuntimeError("User registration failed: HTTP %s %s" % (status, body))
    return email, password


def login_user(email, password):
    status, body = request_json("POST", "/rest/user/login", payload={
        "email": email, "password": password,
    })
    print("Login user: HTTP %s" % status)
    if status != 200 or not isinstance(body, dict):
        raise RuntimeError("Login failed: HTTP %s %s" % (status, body))
    auth = body.get("authentication", {})
    token = auth.get("token")
    bid = auth.get("bid")
    if not token or bid is None:
        raise RuntimeError("The login response has no token or basket ID: %s" % body)
    return token, bid


def challenge_state(key):
    status, body = request_json("GET", "/api/Challenges")
    if status != 200:
        return {"status": status, "error": "The challenge endpoint failed."}
    items = body.get("data", []) if isinstance(body, dict) else []
    if not isinstance(items, list):
        items = []
    for item in items:
        if isinstance(item, dict) and item.get("key") == key:
            return {k: item.get(k) for k in ("key", "name", "solved", "difficulty", "category")}
    return {"key": key, "found": False}


def write_outputs(evidence, report):
    ARTIFACTS.mkdir(parents=True, exist_ok=True)
    (ARTIFACTS / "evidence.json").write_text(json.dumps(evidence, indent=2), encoding="utf-8")
    (ARTIFACTS / "report.md").write_text(report, encoding="utf-8")
    summary = os.environ.get("GITHUB_STEP_SUMMARY")
    if summary:
        with open(summary, "a", encoding="utf-8") as handle:
            handle.write(report + "\n")


def write_error(task, error):
    evidence = {"task": task, "passed": False, "error": "%s: %s" % (type(error).__name__, error)}
    report = "\n".join([
        "# Juice Shop Lab Report", "", "## Summary", "",
        "- Task: `%s`" % task, "- Result: `failed`", "",
        "## Error", "", "`%s: %s`" % (type(error).__name__, error), "",
        "Read the workflow log for more details.", "",
    ])
    write_outputs(evidence, report)
