#!/usr/bin/env python3
"""Trains the Android currency reader's model the way the iPhone's was made.

The iPhone model is Create ML: Apple's frozen image feature extractor, with a
small classifier trained on top. Android has no Apple extractor, so this does
the same with a frozen MobileNetV3 (ImageNet): features are taken once for
every training image, a logistic-regression head is trained on them, and the
extractor and head become one TensorFlow Lite model (float16, ~2 MB).

It is measured exactly as the iPhone model was: on test folders the model
never saw, with the app's confidence threshold of 0.85, counting how often it
names the right note, stays silent, or names a wrong note with confidence.

usage: train_tflite.py <dataset dir from prepare_v2.py> <output dir>
Output: riyal.tflite, labels.txt, metrics.json
"""

import json
import sys
from pathlib import Path

import numpy as np
import tensorflow as tf

SIZE = 224
THRESHOLD = 0.85
dataset, output = Path(sys.argv[1]), Path(sys.argv[2])
output.mkdir(parents=True, exist_ok=True)

labels = sorted(p.name for p in (dataset / "train").iterdir() if p.is_dir())
print("labels:", labels)

base = tf.keras.applications.MobileNetV3Large(
    input_shape=(SIZE, SIZE, 3), include_top=False, weights="imagenet", pooling="avg",
    include_preprocessing=True)  # takes 0-255 pixels, as the app sends them
base.trainable = False


def load(path: str) -> np.ndarray:
    image = tf.io.decode_jpeg(tf.io.read_file(path), channels=3)
    # The images are already the centre square; the app sends the centre square too.
    return tf.image.resize(image, (SIZE, SIZE), antialias=True).numpy()


def features(folder: Path, augment: bool = False):
    paths, ys = [], []
    for index, label in enumerate(labels):
        for file in sorted((folder / label).glob("*.jpg")) if (folder / label).exists() else []:
            paths.append(str(file)); ys.append(index)
    out = []
    for start in range(0, len(paths), 64):
        batch = np.stack([load(p) for p in paths[start:start + 64]])
        if augment:
            # Exposure and noise, as the iPhone training added.
            batch = np.clip(batch * np.random.uniform(0.75, 1.25, (len(batch), 1, 1, 1))
                            + np.random.normal(0, 6, batch.shape), 0, 255)
        out.append(base(batch, training=False).numpy())
        print(f"{folder.name}: {min(start + 64, len(paths))}/{len(paths)}", flush=True)
    return (np.concatenate(out) if out else np.zeros((0, base.output_shape[-1]))), np.array(ys)


x, y = features(dataset / "train")
xa, ya = features(dataset / "train", augment=True)
x, y = np.concatenate([x, xa]), np.concatenate([y, ya])

head = tf.keras.Sequential([
    tf.keras.layers.Input((x.shape[1],)),
    tf.keras.layers.Dropout(0.2),
    tf.keras.layers.Dense(len(labels), activation="softmax",
                          kernel_regularizer=tf.keras.regularizers.l2(1e-4)),
])
head.compile(optimizer=tf.keras.optimizers.Adam(1e-3), loss="sparse_categorical_crossentropy", metrics=["accuracy"])
order = np.random.default_rng(1).permutation(len(x))
head.fit(x[order], y[order], epochs=60, batch_size=128, validation_split=0.1, verbose=2,
         callbacks=[tf.keras.callbacks.EarlyStopping(patience=8, restore_best_weights=True)])

# One model: pixels in, the nine probabilities out.
inputs = tf.keras.Input((SIZE, SIZE, 3))
model = tf.keras.Model(inputs, head(base(inputs, training=False)))
converter = tf.lite.TFLiteConverter.from_keras_model(model)
converter.optimizations = [tf.lite.Optimize.DEFAULT]
converter.target_spec.supported_types = [tf.float16]
(output / "riyal.tflite").write_bytes(converter.convert())
(output / "labels.txt").write_text("\n".join(labels) + "\n")


def measure(folder: Path) -> dict:
    if not folder.exists():
        return {}
    fx, fy = features(folder)
    if len(fx) == 0:
        return {}
    probabilities = head.predict(fx, verbose=0)
    report = {}
    for index, label in enumerate(labels):
        mask = fy == index
        if not mask.any():
            continue
        p = probabilities[mask]
        best, confidence = p.argmax(1), p.max(1)
        confident = confidence >= THRESHOLD
        report[label] = {
            "total": int(mask.sum()),
            "top1_correct": round(float((best == index).mean()), 4),
            "confident_correct": round(float((confident & (best == index)).mean()), 4),
            "confident_wrong": round(float((confident & (best != index)).mean()), 4),
            "silent": round(float((~confident).mean()), 4),
        }
    total = int(len(fy))
    best, confidence = probabilities.argmax(1), probabilities.max(1)
    report["all"] = {
        "total": total,
        "top1_correct": round(float((best == fy).mean()), 4),
        "confident_wrong": round(float(((confidence >= THRESHOLD) & (best != fy)).mean()), 4),
        "silent": round(float((confidence < THRESHOLD).mean()), 4),
    }
    return report


metrics = {"threshold": THRESHOLD, "extractor": "MobileNetV3Large ImageNet (frozen)", "labels": labels,
           "test_scans": measure(dataset / "test_scans"), "test_photos_field": measure(dataset / "test_photos_field")}
(output / "metrics.json").write_text(json.dumps(metrics, indent=1, ensure_ascii=False))
print(json.dumps(metrics, indent=1))
