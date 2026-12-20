#!/usr/bin/env python3
"""Exercise the packaged or source-built dab executable without accessing credentials."""

import argparse
import json
import select
import subprocess


def smoke_test(executable, version):
    with subprocess.Popen(
        [executable, "mcp", "serve"],
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        bufsize=0,
    ) as process:
        def send(message):
            process.stdin.write((json.dumps(message) + "\n").encode())

        def reply(request_id):
            if not select.select([process.stdout], [], [], 10)[0]:
                raise RuntimeError("Timed out waiting for MCP response")
            message = json.loads(process.stdout.readline())
            assert message["id"] == request_id, message
            return message["result"]

        try:
            send({"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {
                "protocolVersion": "2025-11-25",
                "capabilities": {"experimental": {"codex/auth-change": {}}},
                "clientInfo": {"name": "dab-smoke-test", "version": "1.0"},
            }})
            initialized = reply(1)
            assert initialized["protocolVersion"] == "2025-11-25", initialized
            server = initialized["serverInfo"]
            assert server["name"] == "AppDabMCP", server
            if version is not None:
                assert server["version"] == version, server
            send({"jsonrpc": "2.0", "method": "notifications/initialized"})
            send({"jsonrpc": "2.0", "id": 2, "method": "tools/list", "params": {}})
            tools = {tool["name"] for tool in reply(2)["tools"]}
            assert {"list_accounts", "list_apps", "upload_screenshot", "download_screenshot"} <= tools, tools
            process.stdin.close()
            process.stdin = None
            stdout, stderr = process.communicate(timeout=10)
            assert process.returncode == 0, (process.returncode, stderr)
            assert stdout == b"", stdout
            print(f"MCP {server['version']}: {len(tools)} tools, clean stdout and shutdown.")
        finally:
            if process.poll() is None:
                process.kill()
                process.wait(timeout=10)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("executable")
    parser.add_argument("--expected-version")
    args = parser.parse_args()
    smoke_test(args.executable, args.expected_version)
