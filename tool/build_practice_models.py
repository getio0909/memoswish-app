#!/usr/bin/env python3
"""Build assets/practice from pinned upstream files. / 从固定版本的上游文件生成 assets/practice。

    python3 -m venv /tmp/practice && /tmp/practice/bin/pip install onnx==1.24.0 numpy==2.6.0
    /tmp/practice/bin/python tool/build_practice_models.py

What it does to each file is written down in docs/licensing/practice-models.md.
"""

import gzip
import hashlib
import io
import json
import pathlib
import sys
import tarfile
import unicodedata
import urllib.request
import zipfile

import numpy as np
import onnx
from onnx import TensorProto, helper, numpy_helper

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / "assets" / "practice"

SOURCES = {
    "writing": (
        "https://files.pythonhosted.org/packages/95/6b/9867b4316ef83931a631470c9a79145a4f1206866085363b012b7bf58c75/rapidocr-3.10.1-py3-none-any.whl",
        "2ee479ab844a802aaffb22b8dd3ae05b5a5f73094578cfdd533c16bf8431a31d",
    ),
    "speech": (
        "https://github.com/k2-fsa/sherpa-onnx/releases/download/kws-models/"
        "sherpa-onnx-kws-zipformer-zh-en-3M-2025-12-20.tar.bz2",
        "68447f4fbc67e70eee3a93961f36e81e98f47aef73ce7e7ca00885c6cd3616a6",
    ),
    "english": (
        "https://files.pythonhosted.org/packages/fe/1c/580ae2d5b3eef081305b4b8bd89f7e7945c4d6351c10069ecd2590da1310/cmudict-1.1.3-py3-none-any.whl",
        "e4d421341bf9fa774bcded8e7d6c5d73a1bf8f88edbe129207713850abac4995",
    ),
    "pinyin": (
        "https://files.pythonhosted.org/packages/56/b3/22faa9366922669d356cb01edf1daae4d7bc8cdbe9738c4e3c8d6eb6bc03/pypinyin-0.56.0-py2.py3-none-any.whl",
        "6b7d286e06e362ad8a099112e0b53ab0159fb9e6239940f50b27b2873eba24fa",
    ),
    # Only the licence texts; the app gets the library itself from Maven, the tests get it from here.
    "runtime": (
        "https://github.com/microsoft/onnxruntime/releases/download/v1.32.0/onnxruntime-linux-x64-1.32.0.tgz",
        "bb169b7e374731730d2ae406fb39de7be4b315f413a9132efe896261c31bb503",
    ),
}
RECORD = ROOT / "tool" / "practice-models.json"
RECORDS: dict[str, dict] = {}

# One letter per phone keeps the word list small. The order is the order of PHONES in speech_target.dart.
PHONES = (
    "AA AE AH AO AW AY B CH D DH EH ER EY F G HH IH IY JH K L M N NG "
    "OW OY P R S SH T TH UH UW V W Y Z ZH"
).split()


def fetch(name: str, cache: pathlib.Path) -> bytes:
    url, digest = SOURCES[name]
    path = cache / digest
    if not path.exists():
        with urllib.request.urlopen(url) as response:
            path.write_bytes(response.read())
    data = path.read_bytes()
    if hashlib.sha256(data).hexdigest() != digest:
        sys.exit(f"{name}: unexpected digest for {url}")
    return data


def write(name: str, data: bytes, *sources: str) -> None:
    (OUT / name).write_bytes(data)
    digest = hashlib.sha256(data).hexdigest()
    RECORDS[name] = {
        "sha256": digest,
        "sources": [{"url": SOURCES[s][0], "sha256": SOURCES[s][1]} for s in sources],
    }
    print(f"{digest}  {len(data):>9}  {name}")


def pack(name: str, text: str, *sources: str) -> None:
    write(name, gzip.compress(text.encode(), 9, mtime=0), *sources)


def writing(wheel: bytes) -> None:
    """Store the weights as 16-bit floats; the runtime widens them once while loading."""
    model = onnx.load_from_string(zipfile.ZipFile(io.BytesIO(wheel)).read("rapidocr/models/PP-OCRv6_rec_small.onnx"))
    letters = next(p.value for p in model.metadata_props if p.key == "character")
    graph = model.graph
    weights, casts = [], []
    for tensor in graph.initializer:
        values = numpy_helper.to_array(tensor)
        if values.dtype != np.float32 or values.size < 64:
            weights.append(tensor)
            continue
        half = values.astype(np.float16)
        assert np.isfinite(half).all(), tensor.name
        weights.append(numpy_helper.from_array(half, f"{tensor.name}.f16"))
        casts.append(helper.make_node("Cast", [f"{tensor.name}.f16"], [tensor.name], to=TensorProto.FLOAT))
    nodes = casts + list(graph.node)
    del graph.initializer[:], graph.node[:], model.metadata_props[:]
    graph.initializer.extend(weights)
    graph.node.extend(nodes)
    onnx.checker.check_model(model)
    write("writing.onnx", model.SerializeToString(deterministic=True), "writing")
    pack("writing.txt.gz", letters, "writing")


def speech(archive: bytes) -> None:
    files = tarfile.open(fileobj=io.BytesIO(archive), mode="r:bz2")
    folder = "sherpa-onnx-kws-zipformer-zh-en-3M-2025-12-20/"
    read = lambda name: files.extractfile(folder + name).read()  # noqa: E731
    tag = "epoch-13-avg-2-chunk-16-left-64"
    encoder = read(f"encoder-{tag}.int8.onnx")
    write("speech-encoder.onnx", encoder, "speech")
    write("speech-decoder.onnx", read(f"decoder-{tag}.onnx"), "speech")
    write("speech-joiner.onnx", read(f"joiner-{tag}.int8.onnx"), "speech")
    graph = onnx.load_from_string(encoder).graph
    states = [
        [
            value.name,
            "i64" if value.type.tensor_type.elem_type == TensorProto.INT64 else "f32",
            [d.dim_value or 1 for d in value.type.tensor_type.shape.dim],
        ]
        for value in graph.input[1:]
    ]
    outputs = [value.name for value in graph.output]
    assert outputs == ["encoder_out"] + [f"new_{name}" for name, _, _ in states]
    tokens = [line.rsplit(" ", 1)[0] for line in read("tokens.txt").decode().splitlines()]
    settings = json.dumps({"tokens": tokens, "states": states}, ensure_ascii=False, separators=(",", ":"))
    pack("speech.json.gz", settings, "speech")


def english(wheel: bytes) -> None:
    letter = {phone: chr(ord("A") + i) for i, phone in enumerate(PHONES)}
    words: dict[str, list[str]] = {}
    for line in zipfile.ZipFile(io.BytesIO(wheel)).read("cmudict/data/cmudict.dict").decode().splitlines():
        word, *phones = line.split(" #")[0].split()
        word = word.split("(")[0]
        # 重音写在元音后面，非重读元音不标。
        code = "".join(letter[p.rstrip("012")] + (p[-1] if p[-1] in "12" else "") for p in phones)
        if code not in words.setdefault(word, []):
            words[word].append(code)
    pack("english.txt.gz", "\n" + "\n".join(f"{w} {' '.join(words[w])}" for w in sorted(words)) + "\n", "english")


def pinyin(wheel: bytes) -> None:
    files = zipfile.ZipFile(io.BytesIO(wheel))
    single = json.loads(files.read("pypinyin/pinyin_dict.json"))
    phrases = json.loads(files.read("pypinyin/phrases_dict.json"))
    nfc = lambda s: unicodedata.normalize("NFC", s)  # noqa: E731
    readings = {
        chr(int(code)): nfc(value).split(",")
        for code, value in single.items()
        if 0x3400 <= int(code) <= 0x9FFF or int(code) == 0x3007
    }
    lines = [f"{c} {','.join(r)}" for c, r in sorted(readings.items())]
    for phrase, value in sorted(phrases.items()):
        spoken = [nfc(v[0]) for v in value]
        usual = [readings.get(c, [""])[0] for c in phrase]
        # 只收多音字不读第一个音的词，其余的逐字查。
        if 2 <= len(phrase) <= 4 and len(spoken) == len(phrase) and spoken != usual and all(c in readings for c in phrase):
            lines.append(f"{phrase} {' '.join(spoken)}")
    pack("pinyin.txt.gz", "\n" + "\n".join(lines) + "\n", "pinyin")


def licences(files: dict[str, bytes]) -> None:
    """What the licence page of the app shows for the parts that are not Dart packages."""
    # The app also has a repository of its own, with the licence next to pubspec.yaml.
    apache = next(p for p in (ROOT / "LICENSE", ROOT.parent.parent / "LICENSE") if p.is_file()).read_text()
    wheel = lambda name, path: zipfile.ZipFile(io.BytesIO(files[name])).read(path).decode()  # noqa: E731
    runtime = tarfile.open(fileobj=io.BytesIO(files["runtime"]), mode="r:gz")
    text = lambda path: runtime.extractfile(f"onnxruntime-linux-x64-1.32.0/{path}").read().decode()  # noqa: E731
    parts = [
        ("PP-OCRv6 (PaddleOCR, RapidOCR)", "Weights: copyright Baidu and the PaddlePaddle Authors, converted by RapidOCR; stored here as 16-bit floats.\n\n" + apache),
        ("sherpa-onnx keyword model zh-en 3M", "Copyright (c) k2-fsa contributors, Xiaomi Corporation.\n\n" + apache),
        ("CMU Pronouncing Dictionary", wheel("english", "cmudict/data/LICENSE")),
        ("pypinyin", wheel("pinyin", "pypinyin-0.56.0.dist-info/licenses/LICENSE.txt")),
        ("ONNX Runtime", text("LICENSE") + "\n" + text("ThirdPartyNotices.txt")),
    ]
    pack("licences.txt.gz", "\f".join(f"{name}\n{body.strip()}\n" for name, body in parts), "runtime", "english", "pinyin")


def main() -> None:
    cache = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else "/tmp/memoswish-practice-models")
    cache.mkdir(parents=True, exist_ok=True)
    OUT.mkdir(parents=True, exist_ok=True)
    files = {name: fetch(name, cache) for name in SOURCES}
    writing(files["writing"])
    speech(files["speech"])
    english(files["english"])
    pinyin(files["pinyin"])
    licences(files)
    RECORD.write_text(json.dumps(RECORDS, indent=2) + "\n")


if __name__ == "__main__":
    main()
