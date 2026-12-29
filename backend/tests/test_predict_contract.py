"""Contract tests for POST /predict, runnable without the model weights.

The YOLO model is replaced by a stub so these tests pin the *API shape*
the Flutter client depends on — including that a zip with STORED (not
deflated) entries, which the refactored client now sends, is accepted.

    pip install -r requirements.txt pytest httpx
    pytest tests
"""

import io
import sys
import types
import zipfile
from pathlib import Path

import numpy as np
import pytest
from fastapi.testclient import TestClient
from PIL import Image


class _Boxes:
    def __init__(self, classes):
        self.cls = classes
        self.xyxy = types.SimpleNamespace(
            cpu=lambda: types.SimpleNamespace(numpy=lambda: np.array([[1.0, 2.0, 3.0, 4.0]] * len(classes)))
        )


class _StubYOLO:
    names = {0: "Parle G", 1: "Bingo"}

    def __init__(self, _path):
        pass

    def predict(self, image, **kwargs):
        assert image.mode == "RGB"
        assert kwargs["imgsz"] == 480
        return [types.SimpleNamespace(boxes=_Boxes([0, 0, 1]))]


@pytest.fixture()
def client():
    sys.modules["ultralytics"] = types.SimpleNamespace(YOLO=_StubYOLO)
    sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
    sys.modules.pop("server", None)
    import server

    return TestClient(server.app)


def _jpeg_bytes():
    buf = io.BytesIO()
    Image.new("RGB", (8, 8), "white").save(buf, format="JPEG")
    return buf.getvalue()


def _zip(names, compression=zipfile.ZIP_STORED):
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w", compression=compression) as zf:
        for name in names:
            zf.writestr(name, _jpeg_bytes())
    return buf.getvalue()


def _post(client, payload):
    return client.post(
        "/predict",
        files={"images": ("captured_images.zip", payload, "application/octet-stream")},
    )


@pytest.mark.parametrize("compression", [zipfile.ZIP_STORED, zipfile.ZIP_DEFLATED])
def test_counts_are_summed_across_images(client, compression):
    response = _post(client, _zip(["0_a.jpg", "1_b.jpg"], compression))
    assert response.status_code == 200
    body = response.json()
    assert body["detections"] == {"Parle G": 4, "Bingo": 2}
    assert len(body["boxes"]) == 6


def test_classes_lists_model_names_sorted(client):
    response = client.get("/classes")
    assert response.status_code == 200
    assert response.json() == {"classes": ["Bingo", "Parle G"]}


def test_missing_field_is_400_with_error_message(client):
    response = client.post("/predict")
    assert response.status_code == 400
    assert response.json() == {"error": "No image files found in request"}


def test_non_zip_upload_is_rejected(client):
    response = _post(client, b"not a zip")
    assert response.status_code == 400


def test_non_image_entries_are_ignored_and_empty_zip_rejected(client):
    response = _post(client, _zip(["notes.txt"]))
    assert response.status_code == 400
    assert "no images" in response.json()["error"].lower()


def test_text_instead_of_a_file_is_400_with_error_message(client):
    response = client.post("/predict", data={"images": "not a file"})
    assert response.status_code == 400
    assert response.json() == {"error": "No image files found in request"}


def test_oversized_upload_is_413_with_error_message(client, monkeypatch):
    import server

    monkeypatch.setattr(server, "MAX_UPLOAD_BYTES", 100)
    response = _post(client, _zip(["0_a.jpg"]))
    assert response.status_code == 413
    assert response.json() == {"error": "Upload too large"}


def test_too_many_images_is_400(client):
    response = _post(client, _zip([f"{i}.jpg" for i in range(21)]))
    assert response.status_code == 400
    assert "too many images" in response.json()["error"].lower()


def test_unknown_route_uses_the_error_shape(client):
    response = client.get("/nope")
    assert response.status_code == 404
    assert "error" in response.json()


def test_debug_is_off_by_default(client):
    import server

    assert server.app.debug is False
