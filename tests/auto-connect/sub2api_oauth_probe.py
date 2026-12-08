"""Exercise a disposable Sub2API instance with synthetic accounts and a real consent page."""

import argparse
import base64
import hashlib
import json
import re
import secrets
import threading
import uuid
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.error import HTTPError
from urllib.parse import parse_qs, urlencode, urlsplit
from urllib.request import Request, urlopen

from playwright.sync_api import expect, sync_playwright


ADMIN = {"email": "admin@fixture.example", "password": "SyntheticAdminPassword123"}
KEY_TO_CREATE = "auto-connect-created"


def request(url, data=None, *, token=None, form=False, mcp=False, expected=(200,)):
    if urlsplit(url).hostname != "127.0.0.1":
        raise ValueError("This test only accepts isolated IPv4 loopback services")
    headers = {}
    if token:
        headers["Authorization"] = "Bearer " + token
    if mcp:
        headers.update(Accept="application/json, text/event-stream")
        headers["MCP-Protocol-Version"] = "2025-06-18"
    body = None
    if data is not None:
        headers["Content-Type"] = "application/x-www-form-urlencoded" if form else "application/json"
        body = (urlencode(data) if form else json.dumps(data)).encode()
    try:
        response = urlopen(Request(url, body, headers), timeout=15)
    except HTTPError as error:
        response = error
    with response:
        if response.status not in expected:
            raise RuntimeError(f"{urlsplit(url).path}: unexpected HTTP {response.status}")
        return json.load(response)


def platform_data(base, path, data=None, token=None):
    reply = request(base + path, data, token=token)
    if reply.get("code") != 0:
        raise RuntimeError(f"{path}: platform rejected request, business code {reply.get('code')}")
    return reply["data"]


def rpc(resource, access, method, params=None):
    payload = {"jsonrpc": "2.0", "id": 1, "method": method, "params": params or {}}
    return request(resource, payload, token=access, mcp=True)


def tool(resource, access, name, arguments=None):
    reply = rpc(resource, access, "tools/call", {"name": name, "arguments": arguments or {}})
    assert "error" not in reply, f"{name}: JSON-RPC error"
    result = reply["result"]
    payload = json.loads(result["content"][0]["text"])
    assert not result.get("isError"), f"{name}: HTTP {payload.get('http_status')}"
    assert payload["http_status"] == 200, f"{name}: HTTP {payload['http_status']}"
    return payload["result"]["data"]


def grant(frontend, discovery, resource, page, account, write, first_login):
    state, verifier = secrets.token_urlsafe(30), secrets.token_urlsafe(48)
    received = {}

    class Callback(BaseHTTPRequestHandler):
        def log_message(self, *args):
            pass

        def do_GET(self):
            path = urlsplit(self.path)
            query = parse_qs(path.query)
            if path.path != "/callback" or query.get("state") != [state] or not query.get("code"):
                self.send_error(400)
                return
            received["code"] = query["code"][0]
            self.send_response(200)
            self.send_header("Content-Type", "text/plain")
            self.end_headers()
            self.wfile.write(b"Authorized callback received")

    with ThreadingHTTPServer(("127.0.0.1", 0), Callback) as callback:
        thread = threading.Thread(target=callback.serve_forever, daemon=True)
        thread.start()
        try:
            redirect = f"http://127.0.0.1:{callback.server_port}/callback"
            client = request(discovery["registration_endpoint"], {
                "client_name": "Synthetic desktop helper",
                "redirect_uris": [redirect],
                "token_endpoint_auth_method": "none",
                "grant_types": ["authorization_code", "refresh_token"],
                "response_types": ["code"],
            }, expected=(201,))
            assert "client_secret" not in client
            params = {
                "response_type": "code", "client_id": client["client_id"], "redirect_uri": redirect,
                "resource": resource, "scope": "mcp", "state": state, "code_challenge_method": "S256",
                "code_challenge": base64.urlsafe_b64encode(hashlib.sha256(verifier.encode()).digest()).decode().rstrip("="),
            }
            # The source-built API and Vite frontend are separate loopback ports in this fixture.
            authorization = frontend + urlsplit(discovery["authorization_endpoint"]).path + "?" + urlencode(params)
            page.goto(authorization)
            if first_login:
                page.wait_for_url(re.compile(r"/login\?"))
                page.locator("#email").fill(account["email"])
                page.locator("#password").fill(account["password"])
                page.locator("form button[type=submit]").click()
                page.wait_for_url(authorization)
                print("PASS logged-out browser returned to the original consent URL after password login", flush=True)
            page.get_by_test_id("approve").wait_for()
            assert page.get_by_test_id("client-name").inner_text() == "Synthetic desktop helper"
            page.locator("#mcp-consent-scope").click()
            expect(page.get_by_role("option")).to_have_count(1)
            page.get_by_role("option").first.click()
            expect(page.get_by_role("listbox")).to_have_count(0)
            page.locator("#mcp-consent-permissions").click()
            options = page.get_by_role("option")
            expect(options).to_have_count(2)
            expect(options.first).to_have_attribute("aria-selected", "true")
            options.nth(int(write)).click()
            page.get_by_test_id("approve").click()
            page.wait_for_url(re.compile(re.escape(redirect) + r"\?"))
            assert "code" in received
        finally:
            callback.shutdown()
            thread.join()

    token_url = discovery["token_endpoint"]
    client_id = client["client_id"]
    token = request(token_url, {
        "grant_type": "authorization_code", "client_id": client_id, "redirect_uri": redirect,
        "resource": resource, "code": received["code"], "code_verifier": verifier,
    }, form=True)
    rotated = request(token_url, {
        "grant_type": "refresh_token", "client_id": client_id, "resource": resource,
        "refresh_token": token["refresh_token"],
    }, form=True)
    assert token["access_token"] != rotated["access_token"]
    assert token["refresh_token"] != rotated["refresh_token"]
    print(f"PASS public client registration, S256, callback, code exchange, refresh rotation (read_write={write})", flush=True)
    return rotated["access_token"]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--api", required=True)
    parser.add_argument("--frontend", required=True)
    parser.add_argument("--chromium", required=True)
    args = parser.parse_args()
    for origin in (args.api, args.frontend):
        assert urlsplit(origin).hostname == "127.0.0.1"

    resource = args.api + "/api/v1/mcp"
    discovery = request(args.api + "/.well-known/oauth-authorization-server")
    metadata = request(args.api + "/.well-known/oauth-protected-resource/api/v1/mcp")
    assert metadata["resource"] == resource
    admin = platform_data(args.api, "/api/v1/auth/login", ADMIN)["access_token"]
    compliance = platform_data(args.api, "/api/v1/admin/compliance", token=admin)
    if compliance["required"]:
        platform_data(args.api, "/api/v1/admin/compliance/accept", {
            "phrase": compliance["ack_phrase_en"], "language": "en",
        }, admin)
    suffix = uuid.uuid4().hex[:8]
    account = {"email": f"user-{suffix}@fixture.example", "password": "SyntheticUserPassword123"}
    group = platform_data(args.api, "/api/v1/admin/groups", {
        "name": "synthetic-gemini-" + suffix, "platform": "gemini", "rate_multiplier": 1,
    }, admin)
    platform_data(args.api, "/api/v1/admin/users", {
        **account, "role": "user", "balance": 10, "concurrency": 1,
    }, admin)
    user = platform_data(args.api, "/api/v1/auth/login", account)["access_token"]
    seeded = platform_data(args.api, "/api/v1/keys", {"name": "already-exists", "group_id": group["id"]}, user)
    assert seeded["key"]

    with sync_playwright() as playwright:
        browser = playwright.chromium.launch(executable_path=args.chromium, headless=True, args=["--no-sandbox"])
        page = browser.new_page()
        page.set_default_timeout(25000)
        read_only = grant(args.frontend, discovery, resource, page, account, write=False, first_login=True)
        read_write = grant(args.frontend, discovery, resource, page, account, write=True, first_login=False)
        browser.close()

    for write, access in ((False, read_only), (True, read_write)):
        names = {entry["name"] for entry in rpc(resource, access, "tools/list")["result"]["tools"]}
        assert ("user_create_api_key" in names) == write
        assert ("user_update_api_key" in names) == write
        assert ("user_delete_api_key" in names) == write
        assert not any(name.startswith("admin_") for name in names)
        assert {"user_list_groups", "user_list_api_keys"} <= names
    print("PASS read-only excludes create; ordinary personal read-write includes create and excludes admin tools", flush=True)

    groups = tool(resource, read_write, "user_list_groups")
    assert any(entry["id"] == group["id"] for entry in groups)
    listed = tool(resource, read_write, "user_list_api_keys", {"query": {"page": 1, "page_size": 20}})
    found = next(item for item in listed["items"] if item["id"] == seeded["id"])
    assert not found.get("key") and seeded["key"] not in json.dumps(listed)
    detail = tool(resource, read_write, "user_get_api_key", {"id": seeded["id"]})
    assert detail["id"] == seeded["id"] and not detail.get("key") and seeded["key"] not in json.dumps(detail)
    print("PASS listed real groups and existing Key metadata; both list and detail redact the existing Key", flush=True)

    created = tool(resource, read_write, "user_create_api_key", {
        "idempotency_key": uuid.uuid4().hex,
        "body": {"name": KEY_TO_CREATE, "group_id": group["id"]},
    })
    assert created["key"] and created["id"] != seeded["id"]
    usage = request(args.api + "/v1/usage", token=created["key"])
    assert usage["isValid"] is True
    print("PASS user_create_api_key returned the new Key, and that Key fetched /v1/usage (HTTP 200, isValid=true)", flush=True)


if __name__ == "__main__":
    main()
