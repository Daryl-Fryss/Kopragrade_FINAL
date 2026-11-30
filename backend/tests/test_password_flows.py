"""Password change and password reset flows."""
import uuid

from .conftest import new_user


def _change(client, headers, current, new):
    return client.post(
        "/api/users/me/password",
        headers=headers,
        json={"current_password": current, "new_password": new},
    )


def _forgot(client, email):
    return client.post("/api/auth/forgot-password", json={"email": email})


def _reset(client, token, new):
    return client.post("/api/auth/reset-password", json={"token": token, "new_password": new})


def _login(client, email, password):
    return client.post("/api/auth/login", json={"email": email, "password": password})


def test_change_password_needs_the_current_password(client, farmer):
    res = _change(client, farmer["headers"], "wrong-password", "newpassword456")
    assert res.status_code == 400
    assert "current password" in res.json()["error"].lower()


def test_change_password_rejects_the_same_password(client, farmer):
    res = _change(client, farmer["headers"], farmer["password"], farmer["password"])
    assert res.status_code == 400


def test_change_password_replaces_the_password_and_ends_old_sessions(client, farmer):
    new_password = "newpassword456"
    res = _change(client, farmer["headers"], farmer["password"], new_password)
    assert res.status_code == 200

    # the token that was used to change the password is now refused
    assert client.get("/api/users/me", headers=farmer["headers"]).status_code == 401

    assert _login(client, farmer["email"], farmer["password"]).status_code == 401
    after = _login(client, farmer["email"], new_password)
    assert after.status_code == 200
    assert after.json()["user"]["user_id"] == farmer["id"]


def test_forgot_password_answers_the_same_for_unknown_email(client):
    body = {"email": f"nobody-{uuid.uuid4().hex[:8]}@example.com"}
    res = client.post("/api/auth/forgot-password", json=body)
    assert res.status_code == 200
    assert "reset code" in res.json()["message"].lower()


def test_reset_password_flow(client, farmer, monkeypatch):
    sent: list[tuple[str, str]] = []

    def capture(email: str, code: str) -> bool:
        sent.append((email, code))
        return True

    monkeypatch.setattr("app.routers.auth.send_password_reset", capture)

    assert _forgot(client, farmer["email"]).status_code == 200
    assert sent and sent[-1][0] == farmer["email"]
    code = sent[-1][1]

    new_password = "resetpassword789"
    res = _reset(client, code, new_password)
    assert res.status_code == 200

    # the code is single use
    assert _reset(client, code, "anotherpassword321").status_code == 400

    # old sessions and the old password no longer work
    assert client.get("/api/users/me", headers=farmer["headers"]).status_code == 401
    assert _login(client, farmer["email"], farmer["password"]).status_code == 401
    assert _login(client, farmer["email"], new_password).status_code == 200


def test_reset_password_rejects_an_invalid_code(client, farmer):
    res = _reset(client, "not-a-real-code", "anotherpassword321")
    assert res.status_code == 400
    assert "invalid or has expired" in res.json()["error"].lower()


def test_reset_password_rejects_an_expired_code(client, farmer, db, monkeypatch):
    sent: list[str] = []

    def capture(email: str, code: str) -> bool:
        sent.append(code)
        return True

    monkeypatch.setattr("app.routers.auth.send_password_reset", capture)
    assert _forgot(client, farmer["email"]).status_code == 200

    # move the expiry into the past (the column stores UTC, while NOW() uses the server zone)
    db(
        "UPDATE kopragrade.users "
        "SET reset_token_expires = (NOW() AT TIME ZONE 'UTC') - INTERVAL '1 minute' "
        "WHERE email = $1",
        farmer["email"],
    )
    assert _reset(client, sent[-1], "anotherpassword321").status_code == 400
