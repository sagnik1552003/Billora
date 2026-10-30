"""Billora detection service: YOLOv8 inference behind a tiny Flask API.

Contract (unchanged from the hackathon version, relied on by the Flutter app):

    POST /predict
      multipart/form-data, one file field named "images" containing a .zip
      of .png/.jpg/.jpeg/.webp images.
    200 -> {"detections": {"<class name>": <count>, ...},
            "boxes": [[x1, y1, x2, y2], ...]}
    400 -> {"error": "<reason>"}

    GET /classes
    200 -> {"classes": ["<class name>", ...]}   (feeds the app's item-name
           suggestions; replaced the Supabase `newproducts` table)

Changes in the 2026 refactor are operational only (see decisions.md §7):
configuration from environment variables, the Werkzeug debugger off by
default, and limits on upload size / zip contents.
"""

import io
import os
import zipfile

import numpy as np
from flask import Flask, jsonify, request
from PIL import Image
from ultralytics import YOLO

MODEL_PATH = os.environ.get("BILLORA_MODEL_PATH", "best_2.pt")
HOST = os.environ.get("BILLORA_HOST", "0.0.0.0")
PORT = int(os.environ.get("BILLORA_PORT", "5000"))
# The interactive Werkzeug debugger allows arbitrary code execution for
# anyone who can reach the port. Never enable it on a shared network.
DEBUG = os.environ.get("BILLORA_DEBUG", "0") == "1"
# Writing annotated images to runs/ on every request costs disk and latency.
SAVE_PREDICTIONS = os.environ.get("BILLORA_SAVE_PREDICTIONS", "0") == "1"

CONFIDENCE = 0.20
IMAGE_SIZE = 480
IMAGE_EXTENSIONS = (".png", ".jpg", ".jpeg", ".webp")
MAX_UPLOAD_BYTES = 50 * 1024 * 1024  # whole request
MAX_IMAGES = 20  # per request
MAX_IMAGE_BYTES = 20 * 1024 * 1024  # per uncompressed image (zip-bomb guard)

model = YOLO(MODEL_PATH)

app = Flask(__name__)
app.config["MAX_CONTENT_LENGTH"] = MAX_UPLOAD_BYTES


@app.get("/health")
def health():
    return jsonify({"status": "ok", "classes": len(model.names)})


@app.get("/classes")
def classes():
    return jsonify({"classes": sorted(model.names.values(), key=str.lower)})


@app.post("/predict")
def predict():
    if "images" not in request.files:
        return jsonify({"error": "No image files found in request"}), 400

    file = request.files["images"]
    if not file:
        return jsonify({"error": "No file uploaded"}), 400

    try:
        archive = zipfile.ZipFile(io.BytesIO(file.read()))
    except zipfile.BadZipFile:
        return jsonify({"error": "Upload is not a valid zip file"}), 400

    entries = [
        info
        for info in archive.infolist()
        if not info.is_dir() and info.filename.lower().endswith(IMAGE_EXTENSIONS)
    ]
    if not entries:
        return jsonify({"error": "Zip contains no images"}), 400
    if len(entries) > MAX_IMAGES:
        return jsonify({"error": f"Too many images (max {MAX_IMAGES})"}), 400
    if any(info.file_size > MAX_IMAGE_BYTES for info in entries):
        return jsonify({"error": "An image in the zip is too large"}), 400

    detection_map = {}
    result_data = []
    names = model.names

    with archive:
        for info in entries:
            with archive.open(info) as img_file:
                image = Image.open(io.BytesIO(img_file.read()))
                if image.mode != "RGB":
                    image = image.convert("RGB")

                results = model.predict(
                    image, save=SAVE_PREDICTIONS, conf=CONFIDENCE, imgsz=IMAGE_SIZE, verbose=False
                )

                for r in results:
                    for c in r.boxes.cls:
                        class_name = names[int(c)]
                        detection_map[class_name] = detection_map.get(class_name, 0) + 1

                    for box in r.boxes.xyxy.cpu().numpy():
                        if not np.isnan(box).any():
                            result_data.append(box.tolist())

    return jsonify({"detections": detection_map, "boxes": result_data})


@app.errorhandler(413)
def too_large(_):
    return jsonify({"error": "Upload too large"}), 413


if __name__ == "__main__":
    # Development server. For anything beyond a single shop counter, run
    # behind a WSGI server, e.g.: gunicorn -w 1 -b 0.0.0.0:5000 server:app
    app.run(host=HOST, port=PORT, debug=DEBUG)
