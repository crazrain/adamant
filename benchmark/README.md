# Basalt Quantization Benchmark Runner v1

## 1. Included
- `benchmark.bat`: one-command Windows launcher
- `benchmark.py`: OpenAI-compatible chat-completions client, paired run, timing and score export
- `config.json`: endpoint, model IDs and generation settings
- `questions.jsonl`: fixed 200-question dataset
- `answer_key.jsonl`: expected answers and grading notes (never send to tested models)

## 2. Setup
1. Keep the Basalt server running.
2. Confirm its OpenAI-compatible endpoint is `http://127.0.0.1:8000/v1`.
3. Edit `config.json`.
4. Set `models.IQ3_XXS` and `models.IQ4_XS` to the exact model IDs returned by `GET /v1/models`.
5. Ensure both model IDs are actually served by the server. If Basalt serves only one loaded model at a time, run the benchmark separately for each model or configure the server to expose both; this runner expects both IDs to be callable during the same run.

## 3. Run
Double-click `benchmark.bat`.

The runner alternates model order per question to reduce order bias. It saves a timestamped folder under `runs/` containing raw JSONL responses, `scores.csv`, `manual_review.csv`, `summary.json`, and `benchmark-report.html`.

## 4. Scoring
- Exact-answer tasks receive conservative automatic checks where implemented.
- Code analysis and Korean quality are assigned to `manual_review.csv`.
- Context recall has a field-presence partial score; inspect false positives/negatives.
- For a fair blind review, replace model names with anonymous labels before grading.
- Enter manual scores from 0.0 to 1.0 in `manual_score_0_1`. Do not treat blank manual scores as zero.

## 5. Timing interpretation
- Measures request round-trip time while the server is already running.
- Does not measure model loading time, warm-up separately, or hardware energy.
- If the server reports token usage, aggregate decode tok/s is estimated as total completion tokens / summed request time.
- Run with no other heavy GPU workloads. For more reliable results, repeat the paired run at least twice and compare medians.

## 6. Important limitation
The benchmark is a practical first-pass comparison set, not a validated standardized exam. Review task suitability and manual scores before making a model decision. Use exactly the same server-side context, KV, cache, and sampling configuration for both models.
