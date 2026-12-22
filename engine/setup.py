"""The only networked step. Keep all model artifacts in this checkout."""
import os
from pathlib import Path

CACHE = Path(__file__).resolve().parents[1] / ".models/rubert-tiny2"
REVISION = "e8ed3b0c8bbf4fb6984c3de043bf7d2f4e5969ae"
MODEL = CACHE / REVISION
FILES = ("config.json", "tokenizer.json", "tokenizer_config.json", "special_tokens_map.json",
         "vocab.txt", "model.safetensors", "README.md")


def main():
    os.environ.update(HF_HOME=str(CACHE), HF_HUB_DISABLE_XET="1", HF_HUB_DISABLE_TELEMETRY="1")
    from huggingface_hub import hf_hub_download

    for name in FILES:
        if not (MODEL / name).is_file():
            hf_hub_download("cointegrated/rubert-tiny2", name, revision=REVISION, local_dir=MODEL)
    from .scoring import Scorer
    scorer = Scorer()
    scorer.verify()
    print("Verified local RuBERT-tiny2", REVISION)


if __name__ == "__main__":
    main()
