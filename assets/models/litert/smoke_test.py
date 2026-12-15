import argparse
from hashlib import sha256
import json
from pathlib import Path

from ai_edge_litert.interpreter import Interpreter
import numpy as np

ROOT = Path(__file__).resolve().parent


def invoke(model, inputs):
    path = ROOT / model["path"]
    content = path.read_bytes()
    if len(content) != model["bytes"] or sha256(content).hexdigest() != model["sha256"]:
        raise RuntimeError(f"Model checksum mismatch: {path.name}")
    runtime = Interpreter(model_content=content, num_threads=2)
    for tensor in runtime.get_input_details():
        value = inputs[tensor["name"]]
        if value.shape != tuple(tensor["shape"]):
            runtime.resize_tensor_input(tensor["index"], value.shape, strict=True)
    runtime.allocate_tensors()
    for tensor in runtime.get_input_details():
        value = np.ascontiguousarray(inputs[tensor["name"]], dtype=tensor["dtype"])
        runtime.set_tensor(tensor["index"], value)
    runtime.invoke()
    outputs = {
        tensor["name"]: runtime.get_tensor(tensor["index"])
        for tensor in runtime.get_output_details()
    }
    if not all(value.size and np.isfinite(value).all() for value in outputs.values()):
        raise RuntimeError(f"Invalid output: {path.name}")
    print(path.name, {name: list(value.shape) for name, value in outputs.items()}, flush=True)
    return outputs


def main():
    manifest = json.loads((ROOT / "manifest.json").read_text(encoding="utf-8"))
    tasks = manifest["tasks"]
    parser = argparse.ArgumentParser(description="Smoke-test packaged LiteRT models.")
    parser.add_argument("--task", choices=["all", *tasks], default="all")
    args = parser.parse_args()
    order = manifest["execution_order"] if args.task == "all" else tasks[args.task]["execution_order"]
    models = {model["id"]: model for model in manifest["models"]}
    f32 = np.float32
    if "iqa" in order:
        invoke(models["iqa"], {"image": np.zeros((1, 224, 224, 3), f32)})
    if "encoder" in order:
        embedding = invoke(models["encoder"], {"rgb": np.zeros((1, 1024, 1024, 3), f32)})
        embedding = embedding["embedding"].transpose(0, 2, 3, 1)
    if "tongue" in order:
        invoke(models["tongue"], {"embedding": embedding})
    if "decoder" in order:
        invoke(models["decoder"], {
            "embedding": embedding,
            "coords": np.array([[[512, 80, 160, 850], [512, 80, 160, 850]]], f32),
            "labels": np.array([[1, 0, 2, 3]], f32),
            "mask_input": np.zeros((1, 256, 256, 1), f32),
            "has_mask": np.zeros(1, f32),
            "orig_size": np.array([128, 128], f32),
        })
    print(f"PASS: {args.task}", flush=True)



if __name__ == "__main__":
    main()
