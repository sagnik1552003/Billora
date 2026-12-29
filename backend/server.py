"""Billora detection service: YOLOv8 inference behind a small FastAPI app.

Contract (unchanged since the hackathon, relied on by the Flutter app):

    POST /predict
      multipart/form-data, one file field named "images" containing a .zip
      of .png/.jpg/.jpeg/.webp images.
    200 -> {"detections": {"<class name>": <count>, ...},
            "boxes": [[x1, y1, x2, y2], ...]}
    4xx -> {"error": "<reason>"}

    GET /classes
    200 -> {"classes": ["<class name>", ...]}   (feeds the app's item-name
           suggestions; replaced the Supabase `newproducts` table)

    GET /health
    200 -> {"status": "ok", "classes": <number of classes>}

Interactive API docs are served at /docs. Why FastAPI: decisions.md, ADR-018.
"""

import io
import os
import threading
import zipfile

import numpy as np
import uvicorn
from fastapi import FastAPI, File, HTTPException, Request, UploadFile
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from PIL import Image
from pydantic import BaseModel
from starlette.exceptions import HTTPException as StarletteHTTPException
from ultralytics import YOLO

MODEL_PATH = os.environ.get("BILLORA_MODEL_PATH", "best_2.pt")
HOST = os.environ.get("BILLORA_HOST", "0.0.0.0")
PORT = int(os.environ.get("BILLORA_PORT", "5000"))
# Writing annotated images to runs/ on every request costs disk and latency.
SAVE_PREDICTIONS = os.environ.get("BILLORA_SAVE_PREDICTIONS", "0") == "1"

CONFIDENCE = 0.20
IMAGE_SIZE = 480
IMAGE_EXTENSIONS = (".png", ".jpg", ".jpeg", ".webp")
MAX_UPLOAD_BYTES = 50 * 1024 * 1024  # whole request
MAX_IMAGES = 20  # per request
MAX_IMAGE_BYTES = 20 * 1024 * 1024  # per uncompressed image (zip-bomb guard)

model = YOLO(MODEL_PATH)
# FastAPI runs `def` routes in a thread pool, but one YOLO model must not be
# used by two threads at once, so scans take turns.
model_lock = threading.Lock()


# ─── Response shapes (validated by FastAPI and shown at /docs) ──────────────


class HealthResponse(BaseModel):
    status: str
    classes: int


class ClassesResponse(BaseModel):
    classes: list[str]


class PredictResponse(BaseModel):
    detections: dict[str, int]
    boxes: list[list[float]]


class ErrorResponse(BaseModel):
    error: str


app = FastAPI(title="Billora detection service")


# ─── Errors: the app reads {"error": ...}, FastAPI's default is {"detail": ...}


@app.exception_handler(StarletteHTTPException)
def http_error(_: Request, exc: StarletteHTTPException):
    return JSONResponse({"error": exc.detail}, status_code=exc.status_code, headers=exc.headers)


@app.exception_handler(RequestValidationError)
def invalid_request(_: Request, __: RequestValidationError):
    # The only validated input is the "images" file field, so it was missing.
    return JSONResponse({"error": "No image files found in request"}, status_code=400)


@app.middleware("http")
async def limit_upload_size(request: Request, call_next):
    """Reject oversized uploads before any of the body is read."""
    if request.method == "POST":
        length = request.headers.get("content-length", "")
        if not length.isdigit():
            return JSONResponse({"error": "Content-Length is required"}, status_code=411)
        if int(length) > MAX_UPLOAD_BYTES:
            return JSONResponse({"error": "Upload too large"}, status_code=413)
    return await call_next(request)


# ─── Routes ─────────────────────────────────────────────────────────────────


@app.get("/health", response_model=HealthResponse)
def health():
    return {"status": "ok", "classes": len(model.names)}


@app.get("/classes", response_model=ClassesResponse)
def classes():
    return {"classes": sorted(model.names.values(), key=str.lower)}


# A plain `def`, not `async def`: inference is blocking CPU/GPU work, and in an
# async route it would freeze every other request (including /health).
@app.post(
    "/predict",
    response_model=PredictResponse,
    responses={code: {"model": ErrorResponse} for code in (400, 411, 413)},
)
def predict(images: UploadFile = File(description="A .zip of product photos")):
    try:
        archive = zipfile.ZipFile(io.BytesIO(images.file.read()))
    except zipfile.BadZipFile:
        raise HTTPException(400, "Upload is not a valid zip file")

    entries = [
        info
        for info in archive.infolist()
        if not info.is_dir() and info.filename.lower().endswith(IMAGE_EXTENSIONS)
    ]
    if not entries:
        raise HTTPException(400, "Zip contains no images")
    if len(entries) > MAX_IMAGES:
        raise HTTPException(400, f"Too many images (max {MAX_IMAGES})")
    if any(info.file_size > MAX_IMAGE_BYTES for info in entries):
        raise HTTPException(400, "An image in the zip is too large")

    counts = {}
    boxes = []

    with archive:
        for info in entries:
            with archive.open(info) as img_file:
                image = Image.open(io.BytesIO(img_file.read()))
                if image.mode != "RGB":
                    image = image.convert("RGB")

            with model_lock:
                results = model.predict(
                    image, save=SAVE_PREDICTIONS, conf=CONFIDENCE, imgsz=IMAGE_SIZE, verbose=False
                )

            for r in results:
                for c in r.boxes.cls:
                    name = model.names[int(c)]
                    counts[name] = counts.get(name, 0) + 1

                for box in r.boxes.xyxy.cpu().numpy():
                    if not np.isnan(box).any():
                        boxes.append(box.tolist())

    # Sorted so the cart always lists the same products in the same order.
    return {"detections": dict(sorted(counts.items())), "boxes": boxes}


if __name__ == "__main__":
    uvicorn.run(app, host=HOST, port=PORT)
