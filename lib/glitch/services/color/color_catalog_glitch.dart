/// Single model files, fetched as they are from where their authors publish
/// them. Each address names one revision, so the file cannot change under its
/// checksum.
const colorModelCatalogGlitch = {
  "shared-30": {
    "url": "https://huggingface.co/sharky172/manga-light-colorizer/resolve/2fb022c4ce55632b7671a1df306f63984928e36a/models/v6_generator.onnx",
    "size": 191335312,
    "sha256":
        "48284fcf0b7a606270702630f559af88eecf95bc6cdec1ff8bce8663d12b4bb6",
    "files": {
      "model.onnx": {
        "size": 191335312,
        "sha256":
            "48284fcf0b7a606270702630f559af88eecf95bc6cdec1ff8bce8663d12b4bb6",
      },
    },
  },
  "shared-31": {
    "url": "https://huggingface.co/PianoNic/ColorUNet-Manga-61M/resolve/effe966e86dcdb563dbdb9bf071a8991d5ccd26e/onnx/colorizer-fp16.onnx",
    "size": 66146262,
    "sha256":
        "6635a423146e10d3e253fd15c118b187c159a7916fa29b8c2c49ccc1c472a552",
    "files": {
      "model.onnx": {
        "size": 66146262,
        "sha256":
            "6635a423146e10d3e253fd15c118b187c159a7916fa29b8c2c49ccc1c472a552",
      },
    },
  },
  "shared-32": {
    "url": "https://huggingface.co/lookx2/manga-colorization/resolve/9b421e3e89598aa3563be53f94cfd58b65b49702/manga-colorizer-int8.onnx",
    "size": 32536990,
    "sha256":
        "cbf5f19c289107f37de2add52b03c6ed713800a33ac2baf80ad3188c22c152f3",
    "files": {
      "model.onnx": {
        "size": 32536990,
        "sha256":
            "cbf5f19c289107f37de2add52b03c6ed713800a33ac2baf80ad3188c22c152f3",
      },
    },
  },
};

/// The ids the model store keeps the colour models under.
const colorModelIdsGlitch = [30, 31, 32];
