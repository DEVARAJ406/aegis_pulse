"""Generates the quantized TensorFlow Lite trust classifier for AegisPulse.

Trains a compact 12 -> 24 -> 12 -> 1 neural trust scorer using the owner and
intruder feature distributions in assets/datasets/benchmark_profiles.json and
exports assets/models/aegispulse_trust_model.tflite.
"""

from __future__ import annotations

import json
from pathlib import Path
import numpy as np


def build_training_data(dataset_path: Path, samples_per_class: int = 1200) -> tuple[np.ndarray, np.ndarray]:
    data = json.loads(dataset_path.read_text(encoding="utf-8"))
    centroid = np.array(data["ownerBaseline"]["centroid"], dtype=np.float32)
    std_dev = np.array(data["ownerBaseline"]["stdDev"], dtype=np.float32)

    rng = np.random.default_rng(42)

    # Positive class (legitimate owner with natural micro-drift)
    owner_samples = rng.normal(loc=centroid, scale=std_dev * 0.9, size=(samples_per_class, 12))
    owner_samples = np.clip(owner_samples, 0.0, 1.0).astype(np.float32)
    owner_labels = np.ones((samples_per_class, 1), dtype=np.float32)

    # Negative class (synthetic intruder profiles + random adversarial vectors)
    intruder_vecs = []
    for profile in data["intruderProfiles"]:
        for sample in profile["samples"]:
            intruder_vecs.append(np.array(sample, dtype=np.float32))

    neg_list = []
    per_seed = samples_per_class // (len(intruder_vecs) + 3)
    for vec in intruder_vecs:
        noisy = rng.normal(loc=vec, scale=0.08, size=(per_seed, 12))
        neg_list.append(np.clip(noisy, 0.0, 1.0))

    remaining = samples_per_class - sum(len(x) for x in neg_list)
    random_intruders = rng.uniform(0.0, 1.0, size=(remaining, 12))
    # Ensure random negative samples are meaningfully far from owner centroid
    for i in range(remaining):
        if np.linalg.norm(random_intruders[i] - centroid) < 0.45:
            random_intruders[i] = np.clip(1.0 - centroid + rng.normal(0, 0.12, size=12), 0.0, 1.0)
    neg_list.append(random_intruders)

    intruder_samples = np.vstack(neg_list).astype(np.float32)
    intruder_labels = np.zeros((len(intruder_samples), 1), dtype=np.float32)

    x = np.vstack([owner_samples, intruder_samples])
    y = np.vstack([owner_labels, intruder_labels])

    perm = rng.permutation(len(x))
    return x[perm], y[perm]


def main() -> None:
    import tensorflow as tf  # Imported lazily so script is clear about dependency

    root = Path(__file__).resolve().parent.parent
    dataset_path = root / "assets" / "datasets" / "benchmark_profiles.json"
    out_path = root / "assets" / "models" / "aegispulse_trust_model.tflite"
    out_path.parent.mkdir(parents=True, exist_ok=True)

    x, y = build_training_data(dataset_path)

    model = tf.keras.Sequential([
        tf.keras.layers.Input(shape=(12,), dtype=tf.float32, name="behavioral_features"),
        tf.keras.layers.Dense(24, activation="relu"),
        tf.keras.layers.Dropout(0.1),
        tf.keras.layers.Dense(12, activation="relu"),
        tf.keras.layers.Dense(1, activation="sigmoid", name="trust_probability"),
    ])

    model.compile(
        optimizer=tf.keras.optimizers.Adam(learning_rate=0.002),
        loss="binary_crossentropy",
        metrics=["accuracy"],
    )

    model.fit(x, y, epochs=18, batch_size=64, validation_split=0.15, verbose=2)

    converter = tf.lite.TFLiteConverter.from_keras_model(model)
    converter.optimizations = [tf.lite.Optimize.DEFAULT]
    tflite_bytes = converter.convert()
    out_path.write_bytes(tflite_bytes)

    interpreter = tf.lite.Interpreter(model_path=str(out_path))
    interpreter.allocate_tensors()
    in_details = interpreter.get_input_details()
    out_details = interpreter.get_output_details()
    print(f"Generated {out_path} ({len(tflite_bytes) / 1024:.1f} KB)")
    print(f"Input:  {in_details[0]['shape']} {in_details[0]['dtype']}")
    print(f"Output: {out_details[0]['shape']} {out_details[0]['dtype']}")


if __name__ == "__main__":
    main()
