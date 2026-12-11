#!/usr/bin/env python3
"""Exercise the API contract against a running Blaise Shop."""

import argparse
import concurrent.futures
import json
from pathlib import Path
import ssl
import urllib.error
import urllib.parse
import urllib.request
import uuid


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("origin")
    parser.add_argument("ca")
    parser.add_argument("--read-owner", type=int)
    parser.add_argument("--ids-file")
    parser.add_argument("--commit-failure", action="store_true")
    parser.add_argument("--pet-commit-failure", type=int, metavar="OWNER_ID")
    args = parser.parse_args()
    context = ssl.create_default_context(cafile=args.ca)
    fixture_path = (
        Path(__file__).resolve().parents[1]
        / "backend/petshop/src/test/resources/contract/clinic.json"
    )
    fixture = json.loads(fixture_path.read_text(encoding="utf-8"))

    def request(method, path, status, data=None, *, empty_body=False):
        body = json.dumps(data).encode() if data is not None else None
        message = urllib.request.Request(
            args.origin + path,
            data=body,
            method=method,
            headers={"Accept": "application/json", "Content-Type": "application/json"},
        )
        try:
            response = urllib.request.urlopen(message, context=context, timeout=8)
        except urllib.error.HTTPError as error:
            response = error
        with response:
            payload = response.read()
            assert response.status == status, (method, path, response.status, payload)
            identifier = response.headers["X-Request-ID"]
            assert uuid.UUID(identifier), (method, path, identifier)
            if status == 204 or empty_body:
                assert payload == b"", (method, path, payload)
                return None, identifier
            assert response.headers.get_content_type() == "application/json", (method, path)
            return json.loads(payload), identifier

    def get(path):
        return request("GET", path, 200)[0]

    if args.read_owner:
        owner = get(f"/api/owner/{args.read_owner}")
        assert owner["pets"][0]["visits"][0]["description"] == fixture["visitWrite"]["description"]
        print(f"Owner {args.read_owner}, pet, and visit survived a backend restart.")
        return

    if args.commit_failure:
        data = {
            "firstName": "Commit",
            "lastName": "ShopCommitFailure",
            "address": "5 Test Lane",
            "city": "Test City",
            "telephone": "1234567890",
        }
        error, request_id = request("POST", "/api/owners", 500, data)
        assert error["fieldErrors"] == {}
        assert error["error"] == "Internal server error"
        assert get("/api/owners?lastName=ShopCommitFailure") == []
        print(request_id)
        return

    if args.pet_commit_failure:
        owner_id = args.pet_commit_failure
        previous = get(f"/api/owner/{owner_id}")["pets"][0]
        pet_id = previous["id"]
        path = f"/api/owners/{owner_id}/pets/{pet_id}"
        data = {
            "name": "ShopPetCommitFailure",
            "typeId": previous["type"]["id"],
            "birthDate": previous["birthDate"],
        }
        error, missing_id = request("PUT", f"/api/owners/{owner_id + 10000000}/pets/{pet_id}", 404, data)
        assert error["message"] == "Pet not found for owner"
        _, failure_id = request("PUT", path, 500, data, empty_body=True)
        assert get(path) == previous
        print(missing_id, failure_id)
        return

    request("GET", "/ready", 204)
    types = get("/api/pettypes")
    assert len(types) >= 2 and all(t["id"] > 0 and not t["isNew"] for t in types)
    vets = get("/api/vets")
    assert vets and any(vet["specialties"] for vet in vets)
    assert get("/api/owners?lastName=%25") == fixture["empty"]
    assert get("/api/owners?lastName=%5F") == []
    request("GET", "/api/owners?lastName=%", 400)
    request("DELETE", "/api/owners", 405)
    request("GET", "/api/no-such-resource", 404)

    name = "Shop" + uuid.uuid4().hex[:12]
    data = {
        **fixture["ownerWrite"],
        "lastName": name,
        "id": 0,
        "isNew": True,
        "pets": [{"name": "Ignored"}],
    }
    error, _ = request("POST", "/api/owners", 400, {**data, "telephone": "invalid"})
    assert error["fieldErrors"]["telephone"]["field"] == "telephone"
    assert get("/api/owners?lastName=" + urllib.parse.quote(name)) == []
    owner, _ = request("POST", "/api/owners", 201, data)
    owner_id = owner["id"]
    assert owner_id > 0 and not owner["isNew"] and owner["pets"] == []
    assert owner["telephone"] == data["telephone"]
    editable, _ = request("PUT", f"/api/owners/{owner_id}", 200, {**data, "city": "New City"})
    assert editable["city"] == "New City" and editable["id"] == owner_id
    owners = get("/api/owners?lastName=" + urllib.parse.quote(name[:-2]))
    assert [value["id"] for value in owners] == [owner_id]

    pets_path = f"/api/owners/{owner_id}/pets"
    pet = {**fixture["petWrite"], "typeId": str(types[0]["id"])}
    request("POST", pets_path, 400, {**pet, "birthDate": "2021/02/29"})
    assert get(f"/api/owner/{owner_id}")["pets"] == []
    request("POST", pets_path, 204, pet)
    saved = get(f"/api/owner/{owner_id}")["pets"][0]
    pet_id = saved["id"]
    assert saved["type"]["id"] == types[0]["id"] and saved["birthDate"] == "2021/04/12"
    request("GET", f"/api/owners/{owner_id + 10000000}/pets/{pet_id}", 404)
    request(
        "PUT", f"{pets_path}/{pet_id}", 204,
        {"name": "Pippa", "typeId": types[1]["id"], "birthDate": None},
    )
    saved = get(f"{pets_path}/{pet_id}")
    assert saved["birthDate"] is None and saved["name"] == "Pippa"
    assert saved["type"]["id"] == types[1]["id"]
    request(
        "POST", f"{pets_path}/{pet_id}/visits", 204,
        fixture["visitWrite"],
    )
    visits = get(f"{pets_path}/{pet_id}")["visits"]
    assert len(visits) == 1 and visits[0]["date"] == "2024/11/19"

    with concurrent.futures.ThreadPoolExecutor(max_workers=2) as executor:
        jobs = [executor.submit(request, "GET", "/api/pettypes", 200) for _ in range(2)]
        first, second = [job.result() for job in jobs]
        assert first[0] == second[0] and first[1] != second[1]
    if args.ids_file:
        with open(args.ids_file, "w", encoding="ascii") as output:
            output.write(str(owner_id))
    print("All 10 HTTP routes passed, including validation, parent checks, and concurrent requests.")


if __name__ == "__main__":
    main()
