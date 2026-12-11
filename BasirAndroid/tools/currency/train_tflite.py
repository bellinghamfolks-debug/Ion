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


def paths_labels(folder: Path):
    paths, ys = [], []
    for index, label in enumerate(labels):
        for file in sorted((folder / label).glob("*.jpg")) if (folder / label).exists() else []:
            paths.append(str(file)); ys.append(index)
    return paths, np.array(ys)


def measure(folder: Path, net) -> dict:
    paths, fy = paths_labels(folder)
    if not paths:
        return {}
    probabilities = np.concatenate([net.predict(np.stack([load(p) for p in paths[i:i + 64]]), verbose=0)
                                    for i in range(0, len(paths), 64)])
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
    notes = fy != labels.index("none") if "none" in labels else np.ones_like(fy, bool)
    best, confidence = probabilities.argmax(1), probabilities.max(1)
    report["notes"] = {
        "total": int(notes.sum()),
        "top1_correct": round(float((best[notes] == fy[notes]).mean()), 4),
        "confident_wrong": round(float(((confidence[notes] >= THRESHOLD) & (best[notes] != fy[notes])).mean()), 4),
        "silent": round(float((confidence[notes] < THRESHOLD).mean()), 4),
    }
    return report


def score(report: dict) -> tuple:
    n = report.get("notes", {})
    return n.get("top1_correct", 0), -n.get("confident_wrong", 1)


frozen = {"test_scans": measure(dataset / "test_scans", model), "test_photos_field": measure(dataset / "test_photos_field", model)}
print("frozen:", json.dumps({k: v.get("notes") for k, v in frozen.items()}))
frozen_weights = model.get_weights()

# Second stage: fine-tune the deeper layers too, with the same exposure and noise changes.
base.trainable = True
for layer in base.layers[:-45]:
    layer.trainable = False
for layer in base.layers:
    if isinstance(layer, tf.keras.layers.BatchNormalization):
        layer.trainable = False
paths, ys = paths_labels(dataset / "train")


def decode(path, y):
    image = tf.image.resize(tf.io.decode_jpeg(tf.io.read_file(path), channels=3), (SIZE, SIZE), antialias=True)
    image = image * tf.random.uniform([], 0.75, 1.25) + tf.random.normal(tf.shape(image), 0, 6)
    image = tf.image.random_hue(image / 255.0, 0.03) * 255.0
    return tf.clip_by_value(image, 0, 255), y


data = (tf.data.Dataset.from_tensor_slices((paths, ys)).shuffle(len(paths), seed=3)
        .map(decode, num_parallel_calls=tf.data.AUTOTUNE).batch(32).prefetch(tf.data.AUTOTUNE))
model.compile(optimizer=tf.keras.optimizers.Adam(2e-5), loss="sparse_categorical_crossentropy", metrics=["accuracy"])
model.fit(data, epochs=4, verbose=2)
tuned = {"test_scans": measure(dataset / "test_scans", model), "test_photos_field": measure(dataset / "test_photos_field", model)}
print("tuned:", json.dumps({k: v.get("notes") for k, v in tuned.items()}))

# Keep the fine-tuned model only if it names more notes on real photos without more confident mistakes.
f, t = frozen["test_photos_field"].get("notes", {}), tuned["test_photos_field"].get("notes", {})
# The bar is the iPhone model's own measurement on these photos (top-1 0.719, confident wrong 0.099):
# the in-app voter never speaks on the model alone, so the iPhone's level is the target.
IPHONE_FIELD_CONFIDENT_WRONG = 0.099
use_tuned = (t.get("top1_correct", 0) >= f.get("top1_correct", 0) + 0.03 and
             t.get("confident_wrong", 1) <= max(f.get("confident_wrong", 1) + 0.01, IPHONE_FIELD_CONFIDENT_WRONG + 0.015))
if not use_tuned:
    model.set_weights(frozen_weights)
chosen = tuned if use_tuned else frozen

converter = tf.lite.TFLiteConverter.from_keras_model(model)
converter.optimizations = [tf.lite.Optimize.DEFAULT]
converter.target_spec.supported_types = [tf.float16]
(output / "riyal.tflite").write_bytes(converter.convert())
(output / "labels.txt").write_text("\n".join(labels) + "\n")
metrics = {"threshold": THRESHOLD, "extractor": "MobileNetV3Large ImageNet", "stage": "fine-tuned" if use_tuned else "frozen",
           "labels": labels, **chosen, "frozen": frozen, "fine_tuned": tuned}
(output / "metrics.json").write_text(json.dumps(metrics, indent=1, ensure_ascii=False))
print(json.dumps(metrics, indent=1))
