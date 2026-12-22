import pytest


def item(source, weight=1.0, **extra):
    return {"source": source, "weight": weight, **extra}


def analyze(client, *items, empire_id=1):
    return client.post("/ml/evidence", json={"empire_id": empire_id, "items": list(items)})


def test_no_evidence_is_an_empty_file(client):
    response = analyze(client, empire_id=7)
    assert response.status_code == 200
    assert response.json() == {"empire_id": 7, "node_count": 0, "total_weight": 0.0, "top_sources": []}


def test_a_file_with_one_source(client):
    body = analyze(client, item("tx:1", 2.5)).json()
    assert body["node_count"] == 1
    assert body["total_weight"] == 2.5
    assert body["top_sources"] == [{"source": "tx:1", "kind": "transaction", "weight": 2.5}]


def test_the_same_source_accumulates_weight(client):
    body = analyze(client, item("tx:1", 1.0), item("tx:1", 2.0)).json()
    assert body["node_count"] == 1
    assert body["total_weight"] == 3.0


def test_strongest_sources_come_first(client):
    body = analyze(client, item("a", 1), item("b", 5), item("d", 3), item("c", 3)).json()
    assert [s["source"] for s in body["top_sources"]] == ["b", "c", "d", "a"]


def test_only_the_top_five_are_listed(client):
    body = analyze(client, *(item(f"tx:{i}", i + 1) for i in range(8))).json()
    assert body["node_count"] == 8
    assert len(body["top_sources"]) == 5
    assert body["top_sources"][0]["source"] == "tx:7"


def test_nothing_is_remembered_between_requests(client):
    analyze(client, item("tx:1", 4))
    assert analyze(client).json()["node_count"] == 0


def test_kind_is_kept(client):
    assert analyze(client, item("wiretap:7", 2, kind="wiretap")).json()["top_sources"][0]["kind"] == "wiretap"


def test_a_source_named_like_the_empire_is_only_a_source(client):
    body = analyze(client, item("empire:1", 2)).json()
    assert body["node_count"] == 1
    assert body["top_sources"][0]["kind"] == "transaction"


def test_500_items_are_the_limit(client):
    assert analyze(client, *(item(f"tx:{i}") for i in range(500))).json()["node_count"] == 500
    assert analyze(client, *(item(f"tx:{i}") for i in range(501))).status_code == 422


@pytest.mark.parametrize(
    "payload",
    [
        {"empire_id": 1, "items": [{"source": "", "weight": 1}]},
        {"empire_id": 1, "items": [{"source": "x" * 81, "weight": 1}]},
        {"empire_id": 1, "items": [{"source": "tx", "weight": 0}]},
        {"empire_id": 1, "items": [{"source": "tx", "weight": -2}]},
        {"empire_id": 1, "items": [{"source": "tx", "weight": 5000}]},
        {"empire_id": -1, "items": []},
        {"items": []},
        {"empire_id": 1},
    ],
)
def test_invalid_evidence_is_rejected(client, payload):
    assert client.post("/ml/evidence", json=payload).status_code == 422
