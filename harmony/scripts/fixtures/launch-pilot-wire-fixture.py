"""Test-only launcher; no production config. Takes path to existing issuer fixture."""
import json
from pathlib import Path
import sqlite3
import sys

sys.path.insert(0, str(Path(sys.argv[1]).resolve(strict=True)))
from pilot_enrollment import Binding, Issuer, new_nonce, sha
from pilot_http_fixture import LoopbackFixture

def main():
    owner, env, install = "owner-A", "env-A", "install-A"
    origin = "https://push.example.test"
    key, binder = b"p"*32, new_nonce()
    with sqlite3.connect(":memory:", isolation_level=None) as db:
        issuer = Issuer(db, owner=owner, environment=env, origin=origin, admin_key=key,
                        clock=lambda: 1234567800)
        ticket = issuer.issue_after_local_owner_approval(key, Binding(owner, env, install, origin), sha(binder))
        with LoopbackFixture(issuer) as server:
            print(json.dumps({"port": server.server_port, "ticket": ticket, "binder": binder}), flush=True)
            # The selected scenario is fixed and exits after exactly its test requests.
            request_count = 8 if len(sys.argv) == 3 and sys.argv[2] == "staged" else 5
            for count in range(request_count):
                server.handle_request()

if __name__ == "__main__":
    main()
