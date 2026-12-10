"""Per-model chat dialects: how a model's prompt is rendered, its output parsed and its turn ended.

The server picks one from the model file's architecture; a file of an unknown architecture is refused.
"""
from __future__ import annotations


CHAT_PROTOCOL_KEY = "tokenizer.chat_protocol"      # the pack's gguf_kv key naming the protocol its chat is written in
PROTOCOL_PRETOKENIZERS = {"qwen4": "qwen4"}         # a pre-tokenizer only one chat protocol's models use -> that protocol


def chat_protocol(kv: dict) -> str | None:
    """The protocol a pack's chat is written in, from its gguf_kv: CHAT_PROTOCOL_KEY, else the one its pre-tokenizer
    implies (a pack converted without the key: Qwen4's tokenizer is only Qwen4's)."""
    return kv.get(CHAT_PROTOCOL_KEY) or PROTOCOL_PRETOKENIZERS.get(kv.get("tokenizer.ggml.pre"))


class Dialect:
    name = ""
    stop_texts: tuple[str, ...] = ()        # texts that end the model's turn
    reasoning_close = ""                    # closes thinking the model left open, or that reached its budget or repeats one token
    reasoning_wrap_up = ""                  # closes thinking that reached its budget: a short wrap-up, then the close ("" : the close alone)
    forced_call_ends_reply = False          # a named tool_choice ends the reply after its one call
    nothink_lead = ""                       # text between a no-thinking prompt and a forced call's opening
    image_pad = "<|image_pad|>"             # the prompt token that stands for one row of an image's embeddings
    image_start = "<|vision_start|>"        # the token an image's pad run follows ("" : every pad is an image row)
    in_engine_vision = False                # the image encoder always lives in the engine (only --vision dynamic)
    strict_literals = False                 # message text never keeps a control tag (an encoder that reads it all as data)
    effort_turn = ""                        # a trailing turn that states the reasoning effort ("{}" for its text)
    default_effort = ""                     # passed when a request sets none; empty leaves the template's own fallback

    def template_kwargs(self, kwargs: dict) -> dict:
        """The frontend's template kwargs as this model's template names them: `preserve_reasoning` (keep earlier
        turns' thinking in the prompt) becomes the template's own switch."""
        if "preserve_reasoning" not in kwargs:
            return kwargs
        out = dict(kwargs)
        out["preserve_thinking"] = out.pop("preserve_reasoning")
        return out

    def template_kwargs(self, kwargs: dict) -> dict:
        """The frontend's template kwargs as this model's template names them: `preserve_reasoning` (keep earlier
        turns' thinking in the prompt) becomes the template's own switch."""
        if "preserve_reasoning" not in kwargs:
            return kwargs
        out = dict(kwargs)
        out["preserve_thinking"] = out.pop("preserve_reasoning")
        return out

    def effort_level(self, level):
        """The frontend's reasoning level (low, medium, high, max or a number) as this model's template takes it."""
        if isinstance(level, int):
            raise ValueError(f"unknown reasoning effort {level!r}: use none, low, medium, high or max")
        return "xhigh" if level in ("high", "max") else level

    def template(self, source: str):
        """The prompt renderer: an object with `render(messages, tools=, add_generation_prompt=, **kwargs)` and
        `source`. `source` is the model's exported template text, which a dialect may ignore."""
        raise NotImplementedError

    def parser(self, thinking: bool, tools: list[dict] | None, stream_tools: bool = True):
        """An incremental output parser: `feed(text)` and `finish()` return events; `state` and `buf` tell the
        server where it is."""
        raise NotImplementedError

    def literal_tags(self, controls) -> dict[str, str]:
        """Texts that stay plain text inside a message, with the private-use mark standing for each while the
        prompt is rendered."""
        raise NotImplementedError

    def forced_opening(self, name: str | None) -> str:
        """The text that opens a call to tool `name` (None: any tool), for a forced tool choice."""
        raise NotImplementedError


def dialect_for(arch: str | None, template: str | None = None, protocol: str | None = None) -> Dialect:
    """The dialect of a model file's architecture; None (no file: the mock engine) is the plain chat-template one.
    Qwen4's and Qwen's are both architecture qwen4exp: the pack's chat `protocol` (its metadata, CHAT_PROTOCOL_KEY)
    says Qwen4's, else a `template` the model carries does by what it writes."""
    if arch in ("qwen4exp", None):
        from serve.models.qwen import Qwen
        from serve.models.qwen4 import QWEN4_PROTOCOL, Qwen4, is_qwen4_template
        if protocol == QWEN4_PROTOCOL or (template is not None and is_qwen4_template(template)):
            return Qwen4()
        return Qwen()
    raise ValueError(f"no dialect for architecture {arch!r}")
