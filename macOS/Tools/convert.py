"""Rebuild Core ML programs from the official checkpoints and Windows reference code."""
import argparse
import hashlib
import io
import zipfile
from pathlib import Path

import coremltools as ct
import numpy as np
import torch

CHECKPOINTS = {
    "standard": ("RealESRGAN_x2plus.pth", "49fafd45f8fd7aa8d31ab2a22d14d91b536c34494a5cfe31eb5d89c2fa266abb"),
    "light": ("realesr-general-x4v3.pth", "8dc7edb9ac80ccdc30c3a5dca6616509367f05fbc184ad95b731f05bece96292"),
}


def convert(name, root, archive):
    filename, digest = CHECKPOINTS[name]
    path = root / "weights" / filename
    if hashlib.sha256(path.read_bytes()).hexdigest() != digest:
        raise ValueError(f"Unexpected SHA256 for {filename}")
    state = torch.load(path, map_location="cpu", weights_only=True)
    standard = name == "standard"
    script = "make_official_reference" if standard else "convert_realesrgan_compact"
    # Only load the network definitions from the verified VERO source archive.
    source = archive.read(f"VERO-1.0-Source/tools/{script}.py").decode("utf-8-sig")
    definitions = source.split("def main(")[0].replace("import onnx\n", "")
    scope = {}
    exec(compile(definitions, script, "exec"), scope)
    net = scope["RRDBNet" if standard else "SRVGGNetCompact"]().eval()
    net.load_state_dict(state.get("params_ema", state.get("params", state)), strict=True)
    fixture = "x2plus" if standard else "general_x4v3"
    data = archive.read(f"VERO-1.0-Source/tests/fixtures/{fixture}_reference.npz")
    with np.load(io.BytesIO(data), allow_pickle=False) as ref, torch.no_grad():
        pixels = torch.tensor(ref["input_rgb"]).permute(2, 0, 1)[None].float() / 255
        result = net(torch.pixel_unshuffle(pixels, 2) if standard else pixels)
        np.testing.assert_allclose(result.numpy(), ref["expected_chw"], atol=1e-4)
        # A whole inference tile also checks the Swift pixel-unshuffle and channel layout.
        size = 320 if standard else 256
        y, x = np.indices((size, size))
        rgb = np.stack((x % 256, y % 256, (x + y + 24 * ((x // 24) % 2)) % 256), -1).astype("uint8")
        rgb.tofile(root / f"{name}.rgb")
        sample = torch.from_numpy(rgb).permute(2, 0, 1)[None].float() / 255
        if standard:
            sample = torch.pixel_unshuffle(sample, 2)
        sample = sample.contiguous()
        net(sample).numpy().tofile(root / f"{name}.reference")
        traced = torch.jit.trace(net, sample, check_trace=False)
    model = ct.convert(traced,
                       inputs=[ct.TensorType(name="input", shape=sample.shape, dtype=np.float32)],
                       outputs=[ct.TensorType(name="result", dtype=np.float32)],
                       convert_to="mlprogram", minimum_deployment_target=ct.target.macOS13,
                       compute_precision=ct.precision.FLOAT16, skip_model_load=True)
    model.save(str(root / f"{name}.mlpackage"))
    print(name, "reference OK", flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("build", type=Path)
    args = parser.parse_args()
    torch.set_num_threads(4)
    path = Path(__file__).resolve().parents[2] / "VERO_1.0_Source.zip"
    if hashlib.sha256(path.read_bytes()).hexdigest() != "ab04a6abe85acc49e1de945ad9d0d172cb34194860834bb7a204b72f695438d3":
        raise ValueError("Expected the original VERO 1.0 source zip")
    with zipfile.ZipFile(path) as archive:
        for name in CHECKPOINTS:
            convert(name, args.build, archive)
