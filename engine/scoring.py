"""Load only the tokenizer for eligibility. Never generate replacement text."""
import math
import os
from functools import cached_property
from itertools import batched

from .setup import MODEL

os.environ.update(HF_HUB_OFFLINE="1", TRANSFORMERS_OFFLINE="1",
                  HF_HUB_DISABLE_TELEMETRY="1", TOKENIZERS_PARALLELISM="false")


class Scorer:
    def __init__(self, path=MODEL):
        self.path = path
        self.model = None
        self.last_count = 0

    @cached_property
    def tokenizer(self):
        from tokenizers import Tokenizer
        return Tokenizer.from_file(str(self.path / "tokenizer.json"))

    def encode(self, text):
        return self.tokenizer.encode(text, add_special_tokens=False).ids

    def load(self):
        if self.model is not None:
            return
        import torch
        from transformers import BertForMaskedLM

        torch.set_num_threads(2)
        torch.set_num_interop_threads(1)
        model, info = BertForMaskedLM.from_pretrained(
            self.path, local_files_only=True, use_safetensors=True,
            output_loading_info=True, attn_implementation="eager",
        )
        if (any(info[k] for k in ("missing_keys", "mismatched_keys", "error_msgs"))
                or any(not k.startswith(("bert.pooler.", "cls.seq_relationship."))
                       for k in info["unexpected_keys"])):
            raise ValueError("invalid_model")
        self.model = model.eval()

    def verify(self):
        self.load()
        if (self.tokenizer.get_vocab_size() != self.model.config.vocab_size
                or len(self.encode("уголь")) != 1
                or self.tokenizer.token_to_id("[MASK]") is None):
            raise ValueError("invalid_tokenizer")

    def refine(self, spans):
        tasks = []
        offset = 0
        for span in spans:
            if len(span.options) > 1:
                valid = {}
                for word in span.options:
                    ids = self.encode(word)
                    if len(ids) == 1 and ids[0] != self.tokenizer.token_to_id("[UNK]"):
                        valid[word] = ids[0]
                if span.value in valid and len(valid) >= 2:
                    tasks.append((span, offset, valid))
            offset += len(span.value)
        self.last_count = len(tasks)
        if not tasks:
            return

        self.load()
        draft = "".join(s.value for s in spans)
        for group in batched(tasks, 4):
            self.score_batch(draft, group)

    def score_batch(self, draft, group):
        import torch

        # Build every mask from the frozen draft. Its column is known even
        # when the user has typed literal special tokens in the selection.
        tok = self.tokenizer.token_to_id
        sequences, positions = [], []
        for span, start, _ in group:
            end = start + len(span.value)
            # Separate lines often contain unrelated chat messages.
            before = draft[max(0, start-1024):start].rsplit("\n", 1)[-1]
            after = draft[end:end+1024].split("\n", 1)[0]
            left = self.encode(before)[-96:]
            right = self.encode(after)[:96]
            positions.append(len(left) + 1)
            sequences.append([tok("[CLS]"), *left, tok("[MASK]"), *right, tok("[SEP]")])
        width = max(map(len, sequences))
        inputs = torch.tensor([s + [0] * (width-len(s)) for s in sequences])
        mask = torch.tensor([[1]*len(s) + [0]*(width-len(s)) for s in sequences])
        with torch.inference_mode():
            hidden = self.model.bert(input_ids=inputs, attention_mask=mask).last_hidden_state
            scores = self.model.cls(hidden[range(len(group)), positions])
            for (span, _, valid), logits in zip(group, scores):
                values = logits[list(valid.values())]
                if not torch.isfinite(values).all():
                    raise ValueError("invalid_scores")
                best = int(values.argmax())
                if float(values[best] - values[0]) > math.log(10):
                    span.value = list(valid)[best]
