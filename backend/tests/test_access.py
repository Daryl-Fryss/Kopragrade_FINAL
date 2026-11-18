"""Privacy tests: a buyer sees a farmer's records only after that farmer approves access.

These tests check the API, not the Flutter screens: hiding a button in the app is never enough.
"""
from .conftest import new_user, upload


def ask(client, buyer, farmer, message="I would like to buy your copra."):
    return client.post(
        "/api/access/requests",
        headers=buyer["headers"],
        json={"farmer_id": farmer["id"], "message": message},
    )


def respond(client, farmer, request_id, action):
    return client.post(
        f"/api/access/requests/{request_id}/respond",
        headers=farmer["headers"],
        json={"action": action},
    )


def approve(client, buyer, farmer):
    created = ask(client, buyer, farmer)
    assert created.status_code == 201, created.text
    request_id = created.json()["request"]["request_id"]
    decided = respond(client, farmer, request_id, "approve")
    assert decided.status_code == 200, decided.text
    return request_id, decided.json()["request"]


def test_buyer_without_approval_sees_no_records_or_photos(client, farmer, buyer, fake):
    grading = upload(client, farmer).json()["grading"]

    history = client.get("/api/history", headers=buyer["headers"]).json()
    assert history["total"] == 0 and history["items"] == []

    detail = client.get(f"/api/gradings/{grading['id']}", headers=buyer["headers"])
    assert detail.status_code == 403
    assert "access request" in detail.json()["error"]

    image = client.get(grading["image_url"], headers=buyer["headers"])
    assert image.status_code == 404  # do not even confirm that the photo exists
    assert client.get(grading["image_url"]).status_code == 401  # must be logged in

    # The owner still sees everything.
    assert client.get("/api/history", headers=farmer["headers"]).json()["total"] == 1
    assert client.get(grading["image_url"], headers=farmer["headers"]).status_code == 200


def test_buyer_requests_and_farmer_approves(client, farmer, buyer, fake):
    grading = upload(client, farmer).json()["grading"]

    # 1. the buyer finds the farmer (name only, no records)
    directory = client.get("/api/access/farmers", headers=buyer["headers"]).json()
    found = next(item for item in directory["items"] if item["user_id"] == farmer["id"])
    assert found["name"] == "Juan Dela Cruz"
    assert found["request_status"] is None and found["request_id"] is None
    assert "email" not in found  # the directory never exposes contact details

    # 2. request access
    created = ask(client, buyer, farmer)
    assert created.status_code == 201, created.text
    request = created.json()["request"]
    request_id = request["request_id"]
    assert request["status"] == "pending"
    assert request["message"] == "I would like to buy your copra."
    assert request["farmer"] == {"user_id": farmer["id"], "name": "Juan Dela Cruz", "email": None, "contact": None}
    assert request["buyer"]["email"] is None  # the buyer does not learn anything new either

    # no duplicate pending request
    duplicate = ask(client, buyer, farmer)
    assert duplicate.status_code == 409
    assert "already waiting" in duplicate.json()["error"]

    # 3. both sides can list the request and see the right counters
    outgoing = client.get("/api/access/requests", headers=buyer["headers"]).json()
    assert outgoing["total"] == 1 and outgoing["items"][0]["request_id"] == request_id
    incoming = client.get("/api/access/incoming", headers=farmer["headers"]).json()
    assert incoming["total"] == 1
    assert incoming["items"][0]["buyer"]["email"] == buyer["email"]  # farmer must be able to verify the buyer
    assert client.get("/api/access/summary", headers=farmer["headers"]).json()["pending_incoming"] == 1
    assert client.get("/api/access/summary", headers=buyer["headers"]).json()["pending_outgoing"] == 1

    # still no access while pending
    assert client.get("/api/history", headers=buyer["headers"]).json()["total"] == 0
    assert client.get(grading["image_url"], headers=buyer["headers"]).status_code == 404

    # another farmer cannot answer somebody else's request
    other_farmer = new_user(client, "farmer", name="Other Farmer")
    assert respond(client, other_farmer, request_id, "approve").status_code == 404

    # 4. approve
    decided = respond(client, farmer, request_id, "approve")
    assert decided.status_code == 200, decided.text
    assert decided.json()["request"]["status"] == "approved"
    assert decided.json()["request"]["buyer"]["email"] == buyer["email"]

    # 5. access is now real
    history = client.get("/api/history", headers=buyer["headers"]).json()
    assert history["total"] == 1 and history["items"][0]["id"] == grading["id"]
    assert client.get(f"/api/gradings/{grading['id']}", headers=buyer["headers"]).status_code == 200
    assert client.get(grading["image_url"], headers=buyer["headers"]).status_code == 200

    buyers = client.get("/api/access/buyers", headers=farmer["headers"]).json()
    assert buyers["total"] == 1 and buyers["items"][0]["buyer"]["user_id"] == buyer["id"]
    summary = client.get("/api/access/summary", headers=farmer["headers"]).json()
    assert summary["approved_buyers"] == 1 and summary["pending_incoming"] == 0
    assert client.get("/api/access/summary", headers=buyer["headers"]).json()["approved_farmers"] == 1

    # the directory now shows the approved state instead of offering a second request button
    directory = client.get("/api/access/farmers", headers=buyer["headers"]).json()
    found = next(item for item in directory["items"] if item["user_id"] == farmer["id"])
    assert found["request_status"] == "approved"

    assert ask(client, buyer, farmer).status_code == 409
    assert respond(client, farmer, request_id, "reject").status_code == 409  # already answered


def test_rejected_request_gives_no_access_and_can_be_asked_again(client, farmer, buyer, fake):
    grading = upload(client, farmer).json()["grading"]
    created = ask(client, buyer, farmer)
    request_id = created.json()["request"]["request_id"]

    rejected = respond(client, farmer, request_id, "reject")
    assert rejected.status_code == 200
    assert rejected.json()["request"]["status"] == "rejected"

    assert client.get("/api/history", headers=buyer["headers"]).json()["total"] == 0
    assert client.get(grading["image_url"], headers=buyer["headers"]).status_code == 404
    assert client.get("/api/access/summary", headers=buyer["headers"]).json()["pending_outgoing"] == 0

    # a rejected buyer may politely ask again; the same row goes back to pending
    again = ask(client, buyer, farmer, "Please reconsider.")
    assert again.status_code == 201, again.text
    row = again.json()["request"]
    assert row["request_id"] == request_id
    assert row["status"] == "pending" and row["message"] == "Please reconsider."

    approve_again = respond(client, farmer, request_id, "approve")
    assert approve_again.status_code == 200
    assert client.get(grading["image_url"], headers=buyer["headers"]).status_code == 200


def test_buyer_scopes_separate_private_scans_from_shared_farmers(client, farmer, buyer, fake):
    farmer_grading = upload(client, farmer).json()["grading"]
    own_grading = upload(client, buyer).json()["grading"]
    request_id, _ = approve(client, buyer, farmer)

    own = client.get("/api/history", headers=buyer["headers"], params={"scope": "own"}).json()
    assert [item["id"] for item in own["items"]] == [own_grading["id"]]

    shared = client.get("/api/history", headers=buyer["headers"], params={"scope": "farmers"}).json()
    assert [item["id"] for item in shared["items"]] == [farmer_grading["id"]]

    combined = client.get("/api/history", headers=buyer["headers"], params={"limit": 100}).json()
    assert {item["id"] for item in combined["items"]} == {farmer_grading["id"], own_grading["id"]}

    # Revoking the farmer's access removes the shared record but never the buyer's own scan.
    assert client.post(f"/api/access/requests/{request_id}/revoke", headers=farmer["headers"]).status_code == 200
    assert client.get("/api/history", headers=buyer["headers"], params={"scope": "farmers"}).json()["total"] == 0
    assert client.get("/api/history", headers=buyer["headers"], params={"scope": "own"}).json()["total"] == 1
    assert client.get(own_grading["image_url"], headers=buyer["headers"]).status_code == 200


def test_revoking_access_is_immediate(client, farmer, buyer, fake):
    grading = upload(client, farmer).json()["grading"]
    request_id, _ = approve(client, buyer, farmer)
    assert client.get("/api/history", headers=buyer["headers"]).json()["total"] == 1

    revoked = client.post(f"/api/access/requests/{request_id}/revoke", headers=farmer["headers"])
    assert revoked.status_code == 200, revoked.text
    assert revoked.json()["request"]["status"] == "revoked"

    assert client.get("/api/history", headers=buyer["headers"]).json()["total"] == 0
    detail = client.get(f"/api/gradings/{grading['id']}", headers=buyer["headers"])
    assert detail.status_code == 403
    assert client.get(grading["image_url"], headers=buyer["headers"]).status_code == 404
    assert client.get("/api/access/buyers", headers=farmer["headers"]).json()["total"] == 0
    assert client.get("/api/access/summary", headers=farmer["headers"]).json()["approved_buyers"] == 0

    again = client.post(f"/api/access/requests/{request_id}/revoke", headers=farmer["headers"])
    assert again.status_code == 409

    # the buyer can request again, but stays blocked until a new approval
    assert ask(client, buyer, farmer).status_code == 201
    assert client.get(grading["image_url"], headers=buyer["headers"]).status_code == 404


def test_revoke_from_authorized_buyers_list(client, farmer, buyer, fake):
    approve(client, buyer, farmer)
    res = client.delete(f"/api/access/buyers/{buyer['id']}", headers=farmer["headers"])
    assert res.status_code == 200 and res.json() == {"ok": True}
    assert client.get("/api/history", headers=buyer["headers"]).json()["total"] == 0
    assert client.delete(f"/api/access/buyers/{buyer['id']}", headers=farmer["headers"]).status_code == 404


def test_buyer_only_sees_farmers_who_approved(client, fake):
    farmer_a = new_user(client, "farmer", name="Farmer A")
    farmer_b = new_user(client, "farmer", name="Farmer B")
    farmer_c = new_user(client, "farmer", name="Farmer C")
    buyer = new_user(client, "buyer", name="Buyer Two")

    a = upload(client, farmer_a).json()["grading"]
    b = upload(client, farmer_b).json()["grading"]
    c = upload(client, farmer_c).json()["grading"]

    approve(client, buyer, farmer_a)
    created = ask(client, buyer, farmer_b)
    respond(client, farmer_b, created.json()["request"]["request_id"], "reject")
    # farmer_c was never asked

    history = client.get("/api/history", headers=buyer["headers"], params={"limit": 100}).json()
    assert [item["id"] for item in history["items"]] == [a["id"]]
    assert client.get(f"/api/gradings/{b['id']}", headers=buyer["headers"]).status_code == 403
    assert client.get(f"/api/gradings/{c['id']}", headers=buyer["headers"]).status_code == 403
    assert client.get(b["image_url"], headers=buyer["headers"]).status_code == 404
    assert client.get(c["image_url"], headers=buyer["headers"]).status_code == 404
    assert client.get("/api/access/summary", headers=buyer["headers"]).json() == {
        "pending_incoming": 0,
        "approved_buyers": 0,
        "pending_outgoing": 0,
        "approved_farmers": 1,
    }


def test_access_endpoints_are_role_protected(client, farmer, buyer):
    assert client.get("/api/access/farmers", headers=farmer["headers"]).status_code == 403
    assert ask(client, farmer, new_user(client, "farmer", name="Someone")).status_code == 403
    assert client.get("/api/access/requests", headers=farmer["headers"]).status_code == 403

    assert client.get("/api/access/incoming", headers=buyer["headers"]).status_code == 403
    assert client.get("/api/access/buyers", headers=buyer["headers"]).status_code == 403
    assert respond(client, buyer, 1, "approve").status_code == 403
    assert client.post("/api/access/requests/1/revoke", headers=buyer["headers"]).status_code == 403
    assert client.delete("/api/access/buyers/1", headers=buyer["headers"]).status_code == 403

    assert client.get("/api/access/farmers").status_code == 401
    assert client.get("/api/access/incoming").status_code == 401
    assert client.get("/api/access/summary").status_code == 401


def test_cannot_request_access_from_a_buyer_or_unknown_id(client, buyer):
    another_buyer = new_user(client, "buyer", name="Another Buyer")
    res = ask(client, buyer, another_buyer)
    assert res.status_code == 404
    assert res.json() == {"error": "Farmer not found."}
    assert ask(client, buyer, {"id": 2_000_000_000}).status_code == 404
    bad = client.post("/api/access/requests", headers=buyer["headers"], json={"farmer_id": 0})
    assert bad.status_code == 400  # the app's validation handler uses 400 for bad input
