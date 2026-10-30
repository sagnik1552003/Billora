"""Contract tests for POST /predict, runnable without the model weights.

The YOLO model is replaced by a stub so these tests pin the *API shape*
the Flutter client depends on — including that a zip with STORED (not
deflated) entries, which the refactored client now sends, is accepted.

    pip install -r requirements.txt pytest
    pytest backend/tests
"""

import io
import sys
import types
import zipfile
from pathlib import Path

import numpy as np
import pytest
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

    server.app.config["TESTING"] = True
    return server.app.test_client()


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
        data={"images": (io.BytesIO(payload), "captured_images.zip")},
        content_type="multipart/form-data",
    )


@pytest.mark.parametrize("compression", [zipfile.ZIP_STORED, zipfile.ZIP_DEFLATED])
def test_counts_are_summed_across_images(client, compression):
    response = _post(client, _zip(["0_a.jpg", "1_b.jpg"], compression))
    assert response.status_code == 200
    body = response.get_json()
    assert body["detections"] == {"Parle G": 4, "Bingo": 2}
    assert len(body["boxes"]) == 6


def test_classes_lists_model_names_sorted(client):
    response = client.get("/classes")
    assert response.status_code == 200
    assert response.get_json() == {"classes": ["Bingo", "Parle G"]}


def test_missing_field_is_400_with_error_message(client):
    response = client.post("/predict", data={}, content_type="multipart/form-data")
    assert response.status_code == 400
    assert response.get_json() == {"error": "No image files found in request"}


def test_non_zip_upload_is_rejected(client):
    response = _post(client, b"not a zip")
    assert response.status_code == 400


def test_non_image_entries_are_ignored_and_empty_zip_rejected(client):
    response = _post(client, _zip(["notes.txt"]))
    assert response.status_code == 400
    assert "no images" in response.get_json()["error"].lower()


def test_debug_is_off_by_default(client):
    import server

    assert server.DEBUG is False
