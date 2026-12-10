
#!/usr/bin/env python3
# -*- coding: utf-8 -*-

"""Basalt IQ3_XXS / IQ4_XS independent benchmark runner."""

import csv
import hashlib
import html
import json
import re
import signal
import socket
import subprocess
import sys
import time

from datetime import datetime
from pathlib import Path
from urllib.request import Request, urlopen
from urllib.error import URLError, HTTPError


HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
CONFIG_FILE = HERE / "benchmark_config.json"
QUESTIONS_FILE = HERE / "questions.jsonl"
KEY_FILE = HERE / "answer_key.jsonl"

MODELS = {
    "IQ3": {
        "name": "IQ3_XXS",
        "config": ROOT / "iq3_xxs_config.json"
    },
    "IQ4": {
        "name": "IQ4_XS",
        "config": ROOT / "basalt_config.json"
    }
}

SCORE_FIELDS = [
    "id", "category", "subtype", "model",
    "auto_score_0_1", "manual_score_0_1",
    "final_score_0_1", "grading_status",
    "elapsed_s", "completion_tokens",
    "response", "grader_note"
]


def load_json(path):
    return json.loads(path.read_text(encoding="utf-8"))


def save_json(path, data):
    path.write_text(
        json.dumps(data, ensure_ascii=False, indent=2),
        encoding="utf-8"
    )


def load_jsonl(path):
    return [
        json.loads(line)
        for line in path.read_text(encoding="utf-8").splitlines()
        if line.strip()
    ]


def api_request(url, cfg, body=None):
    headers = {}
    if cfg.get("api_key"):
        headers["Authorization"] = "Bearer " + cfg["api_key"]

    data = None
    method = "GET"

    if body is not None:
        data = json.dumps(body).encode("utf-8")
        headers["Content-Type"] = "application/json"
        method = "POST"

    req = Request(url, data=data, headers=headers, method=method)

    with urlopen(
        req,
        timeout=cfg.get("timeout_seconds", 600)
    ) as response:
        return json.loads(response.read().decode("utf-8"))


def port_is_in_use(host, port):
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as sock:
        sock.settimeout(0.5)
        return sock.connect_ex((host, port)) == 0


def start_server(config_path, cfg):
    executable = ROOT / "bin" / "basalt.exe"

    if not executable.is_file():
        raise RuntimeError(f"Basalt executable not found: {executable}")

    if not config_path.is_file():
        raise RuntimeError(f"Basalt config not found: {config_path}")

    base = cfg["base_url"].replace("http://", "").replace("https://", "")
    host_port = base.split("/")[0]
    host, port_text = host_port.rsplit(":", 1)
    port = int(port_text)

    if port_is_in_use(host, port):
        raise RuntimeError(
            f"Port {port} is already in use. "
            "Stop the existing Basalt server before starting the benchmark."
        )

    log_path = HERE / "results" / "server-logs"
    log_path.mkdir(parents=True, exist_ok=True)

    stamp = datetime.now().strftime("%Y%m%d_%H%M%S")
    log_file = (log_path / f"{config_path.stem}_{stamp}.log").open(
        "w", encoding="utf-8"
    )

    creationflags = getattr(
        subprocess, "CREATE_NEW_PROCESS_GROUP", 0
    )

    print("Basalt 시작:", config_path.name)

    process = subprocess.Popen(
        [
            str(executable),
            "serve",
            "--config",
            config_path.name
        ],
        cwd=str(ROOT),
        stdout=log_file,
        stderr=subprocess.STDOUT,
        creationflags=creationflags
    )

    return process, log_file


def wait_for_server(process, cfg):
    url = cfg["base_url"].rstrip("/") + "/models"
    deadline = time.monotonic() + cfg.get(
        "startup_timeout_seconds", 300
    )

    print("서버 준비 대기:", url)

    while time.monotonic() < deadline:
        if process.poll() is not None:
            raise RuntimeError(
                f"Basalt exited during startup. Exit code: {process.returncode}"
            )

        try:
            return api_request(url, cfg)
        except Exception:
            time.sleep(2)

    raise RuntimeError("Basalt startup timeout.")


def stop_server(process, log_file, cfg):
    if process is None:
        return

    if process.poll() is None:
        print("Basalt 종료 요청")

        try:
            process.send_signal(signal.CTRL_BREAK_EVENT)
            process.wait(
                timeout=cfg.get("shutdown_timeout_seconds", 10)
            )
        except Exception:
            pass

    if process.poll() is None:
        # Terminate only the process started by this benchmark.
        subprocess.run(
            [
                "taskkill", "/PID", str(process.pid),
                "/T", "/F"
            ],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            check=False
        )

        try:
            process.wait(timeout=10)
        except subprocess.TimeoutExpired:
            process.kill()

    if log_file:
        log_file.close()


def choose_model_id(cfg, listing, model_name):
    configured = cfg.get("models", {}).get(model_name, "").strip()

    available = [
        item.get("id")
        for item in listing.get("data", [])
        if item.get("id")
    ]

    if configured:
        return configured

    if len(available) == 1:
        print("API 모델 ID 자동 선택:", available[0])
        return available[0]

    if not available:
        raise RuntimeError("API에서 모델 ID를 찾지 못했습니다.")

    print("API에서 제공하는 모델:")
    for index, model_id in enumerate(available, 1):
        print(f"  {index}. {model_id}")

    while True:
        value = input("사용할 모델 번호 또는 ID: ").strip()

        if value.isdigit():
            index = int(value) - 1
            if 0 <= index < len(available):
                return available[index]

        if value in available:
            return value

        print("목록에 있는 모델 ID를 입력하세요.")


def chat_completion(cfg, model_id, prompt):
    base = cfg["base_url"].rstrip("/")

    body = {
        "model": model_id,
        "messages": [
            {
                "role": "system",
                "content": cfg.get("system_prompt", "")
            },
            {
                "role": "user",
                "content": prompt
            }
        ],
        "temperature": cfg.get("temperature", 0),
        "top_p": cfg.get("top_p", 1),
        "max_tokens": cfg.get("max_tokens", 1200),
        "stream": False
    }

    started = time.perf_counter()

    data = api_request(
        base + "/chat/completions",
        cfg,
        body
    )

    elapsed = time.perf_counter() - started

    choice = data["choices"][0]
    content = choice.get("message", {}).get("content", "")

    if isinstance(content, list):
        content = "".join(
            item.get("text", "")
            for item in content
            if isinstance(item, dict)
        )

    usage = data.get("usage", {}) or {}

    return {
        "text": str(content),
        "elapsed_s": round(elapsed, 4),
        "prompt_tokens": usage.get("prompt_tokens"),
        "completion_tokens": usage.get("completion_tokens"),
        "total_tokens": usage.get("total_tokens"),
        "finish_reason": choice.get("finish_reason")
    }


def normalize(value):
    value = str(value).strip().lower()
    value = value.replace("→", "->").replace("％", "%")
    return re.sub(r"\s+", "", value)


def exact_score(question, answer, response):
    expected = answer.get("expected_answer")
    text = response.strip()
    normalized = normalize(text)

    if isinstance(expected, dict):
        if question["id"].startswith("CTX-"):
            values = [str(value) for value in expected.values()]
            found = sum(
                1 for value in values
                if normalize(value) in normalized
            )
            return found / max(1, len(values)), "context_fields"

        return None, "manual_review:structured_answer"

    expected_text = str(expected)

    if (
        question["id"].startswith("LOG-")
        and question.get("subtype") == "순서 제약"
    ):
        names = re.findall(
            r"(백업|검증|배포|모니터링|정리)", text
        )
        expected_names = re.findall(
            r"(백업|검증|배포|모니터링|정리)",
            expected_text
        )

        if len(names) >= 5:
            unique = []
            for name in names:
                if not unique or unique[-1] != name:
                    unique.append(name)

            return (
                1.0 if unique[:5] == expected_names else 0.0,
                "ordered_sequence"
            )

        return None, "manual_review:sequence"

    if question["id"].startswith("INST-"):
        expected_lines = [
            normalize(line)
            for line in expected_text.splitlines()
            if line.strip()
        ]
        got_lines = [
            normalize(line.strip("`"))
            for line in text.splitlines()
            if line.strip()
        ]

        if len(got_lines) != 3:
            return 0.0, "wrong_line_count"

        matches = sum(
            1 for line in expected_lines
            if line in got_lines
        )
        return matches / 3, f"exact_rows:{matches}/3"

    if re.fullmatch(r"-?\d+(?:\.\d+)?%?", expected_text):
        pattern = (
            r"(?<![\w.])" + re.escape(expected_text)
            + r"(?![\w.])"
        )
        matched = re.search(
            pattern, text.replace(",", "")
        ) is not None

        return (
            1.0 if matched else 0.0,
            "numeric_match" if matched else "numeric_mismatch"
        )

    if expected_text and normalize(expected_text) in normalized:
        return 1.0, "expected_string_found"

    return None, "manual_review"


def write_csv(path, rows, fields):
    with path.open(
        "w", newline="", encoding="utf-8-sig"
    ) as file:
        writer = csv.DictWriter(
            file,
            fieldnames=fields,
            extrasaction="ignore"
        )
        writer.writeheader()
        writer.writerows(rows)


def run_benchmark(code):
    model_info = MODELS[code]
    model_name = model_info["name"]
    config_path = model_info["config"]

    cfg = load_json(CONFIG_FILE)
    questions = load_jsonl(QUESTIONS_FILE)
    keys = {
        item["id"]: item
        for item in load_jsonl(KEY_FILE)
    }

    if len(questions) != 200:
        raise RuntimeError(
            f"Expected 200 questions, found {len(questions)}"
        )

    question_ids = [item["id"] for item in questions]

    if len(set(question_ids)) != len(question_ids):
        raise RuntimeError("Duplicate question IDs detected.")

    missing_keys = set(question_ids) - set(keys)
    if missing_keys:
        raise RuntimeError(
            f"Missing answer keys: {sorted(missing_keys)}"
        )

    process = None
    log_file = None

    stamp = datetime.now().strftime("%Y%m%d_%H%M%S")
    outdir = HERE / cfg.get("output_dir", "results") / model_name / stamp
    outdir.mkdir(parents=True, exist_ok=True)

    try:
        process, log_file = start_server(config_path, cfg)
        listing = wait_for_server(process, cfg)
        model_id = choose_model_id(cfg, listing, model_name)

        print("API 연결 성공:", cfg["base_url"])
        print("실제 API 모델 ID:", model_id)
        print(f"\n{model_name}: {len(questions)}문항 평가 시작")

        dataset_hash = hashlib.sha256(
            QUESTIONS_FILE.read_bytes()
        ).hexdigest()

        metadata = {
            "model": model_name,
            "api_model_id": model_id,
            "config_file": config_path.name,
            "started_at": datetime.now().isoformat(timespec="seconds"),
            "dataset_version": cfg.get("dataset_version"),
            "dataset_sha256": dataset_hash,
            "question_count": len(questions),
            "base_url": cfg["base_url"],
            "temperature": cfg.get("temperature", 0),
            "top_p": cfg.get("top_p", 1),
            "max_tokens": cfg.get("max_tokens", 1200)
        }

        save_json(outdir / "run_metadata.json", metadata)

        raw_rows = []
        started = time.perf_counter()

        for index, question in enumerate(questions, 1):
            result = None
            error = None

            for attempt in range(cfg.get("retries", 2) + 1):
                try:
                    result = chat_completion(
                        cfg,
                        model_id,
                        question["prompt"]
                    )
                    break
                except Exception as exc:
                    error = str(exc)
                    if attempt < cfg.get("retries", 2):
                        time.sleep(1)

            row = {
                "id": question["id"],
                "category": question["category"],
                "subtype": question["subtype"],
                "model": model_name,
                "text": result["text"] if result else "",
                "elapsed_s": result["elapsed_s"] if result else 0,
                "prompt_tokens": result.get("prompt_tokens") if result else None,
                "completion_tokens": result.get("completion_tokens") if result else None,
                "total_tokens": result.get("total_tokens") if result else None,
                "finish_reason": result.get("finish_reason") if result else None,
                "error": error
            }

            raw_rows.append(row)

            if index % 10 == 0 or index == len(questions):
                print(f"진행: {index}/{len(questions)}")

        wall_time = time.perf_counter() - started

        with (outdir / "responses.jsonl").open(
            "w", encoding="utf-8", newline="\n"
        ) as file:
            for row in raw_rows:
                file.write(json.dumps(row, ensure_ascii=False) + "\n")

        score_rows = []
        manual_rows = []

        for row in raw_rows:
            question = next(
                item for item in questions
                if item["id"] == row["id"]
            )
            answer = keys[row["id"]]

            if row["error"]:
                auto_score = None
                status = "request_error"
            elif question["evaluation"]["type"] == "exact":
                auto_score, status = exact_score(
                    question, answer, row["text"]
                )
                if auto_score is None:
                    status = "manual_review"
            else:
                auto_score = None
                status = "manual_review"

            score = {
                "id": row["id"],
                "category": row["category"],
                "subtype": row["subtype"],
                "model": model_name,
                "auto_score_0_1": (
                    "" if auto_score is None
                    else round(auto_score, 4)
                ),
                "manual_score_0_1": "",
                "final_score_0_1": (
                    "" if auto_score is None
                    else round(auto_score, 4)
                ),
                "grading_status": status,
                "elapsed_s": row["elapsed_s"],
                "completion_tokens": (
                    row["completion_tokens"]
                    if row["completion_tokens"] is not None
                    else ""
                ),
                "response": row["text"],
                "grader_note": ""
            }

            score_rows.append(score)

            if status.startswith("manual_review"):
                manual_rows.append({
                    "id": row["id"],
                    "category": row["category"],
                    "subtype": row["subtype"],
                    "manual_score_0_1": "",
                    "grader_note": "",
                    "response": row["text"]
                })

        write_csv(outdir / "scores.csv", score_rows, SCORE_FIELDS)

        write_csv(
            outdir / "manual_review.csv",
            manual_rows,
            [
                "id", "category", "subtype",
                "manual_score_0_1", "grader_note", "response"
            ]
        )

        successful = [row for row in raw_rows if not row["error"]]
        failed = [row for row in raw_rows if row["error"]]

        elapsed_sum = sum(row["elapsed_s"] for row in successful)
        token_values = [
            row["completion_tokens"]
            for row in successful
            if row["completion_tokens"] is not None
        ]

        token_sum = sum(token_values) if token_values else None

        summary = {
            "model": model_name,
            "run_dir": str(outdir),
            "question_count": len(questions),
            "successful_requests": len(successful),
            "failed_requests": len(failed),
            "wall_clock_total_s": round(wall_time, 2),
            "request_time_sum_s": round(elapsed_sum, 2),
            "mean_request_s": round(
                elapsed_sum / max(1, len(successful)), 3
            ),
            "completion_tokens_sum": token_sum,
            "aggregate_completion_tok_s": (
                round(token_sum / elapsed_sum, 2)
                if token_sum is not None and elapsed_sum > 0
                else None
            )
        }

        save_json(outdir / "summary.json", summary)

        print("\n평가 완료")
        print("결과:", outdir)
        print("요약:", outdir / "summary.json")
        print("채점:", outdir / "scores.csv")
        print("수동 채점:", outdir / "manual_review.csv")
        print("서버 로그:", log_file.name if log_file else "")

    finally:
        stop_server(process, log_file, cfg)


def read_scores(path):
    with path.open(
        "r", newline="", encoding="utf-8-sig"
    ) as file:
        return list(csv.DictReader(file))


def find_latest_run(model_name, output_dir):
    parent = output_dir / model_name

    if not parent.exists():
        return None

    runs = [
        path for path in parent.iterdir()
        if path.is_dir() and (path / "summary.json").exists()
    ]

    return max(runs, key=lambda path: path.name) if runs else None


def score_value(row):
    manual = row.get("manual_score_0_1", "").strip()
    automatic = row.get("auto_score_0_1", "").strip()

    value = manual if manual else automatic

    if not value:
        return None

    try:
        number = float(value)
        return number if 0 <= number <= 1 else None
    except ValueError:
        return None


def report():
    cfg = load_json(CONFIG_FILE)
    output_dir = HERE / cfg.get("output_dir", "results")
    names = ["IQ3_XXS", "IQ4_XS"]

    selected = {}

    for name in names:
        run_dir = find_latest_run(name, output_dir)

        if run_dir is None:
            raise RuntimeError(f"{name} 실행 결과가 없습니다.")

        selected[name] = {
            "dir": run_dir,
            "summary": load_json(run_dir / "summary.json"),
            "scores": read_scores(run_dir / "scores.csv")
        }

    comparison = []

    for name in names:
        data = selected[name]
        rows = data["scores"]

        valid = [
            score_value(row)
            for row in rows
            if score_value(row) is not None
        ]

        categories = {}

        for row in rows:
            score = score_value(row)
            if score is None:
                continue

            category = row["category"]
            categories.setdefault(category, []).append(score)

        summary = data["summary"]

        comparison.append({
            "name": name,
            "summary": summary,
            "scored_count": len(valid),
            "average_score": (
                sum(valid) / len(valid) if valid else None
            ),
            "categories": categories
        })

    html_rows = []

    for item in comparison:
        summary = item["summary"]

        score = (
            f"{item['average_score'] * 100:.2f}%"
            if item["average_score"] is not None
            else "채점 데이터 없음"
        )

        tok_s = summary.get("aggregate_completion_tok_s")
        tok_s = f"{tok_s:.2f}" if tok_s is not None else "N/A"

        html_rows.append(
            "<tr>"
            f"<td>{html.escape(item['name'])}</td>"
            f"<td>{score}</td>"
            f"<td>{item['scored_count']}</td>"
            f"<td>{summary['successful_requests']}</td>"
            f"<td>{summary['failed_requests']}</td>"
            f"<td>{summary['wall_clock_total_s']}</td>"
            f"<td>{tok_s}</td>"
            "</tr>"
        )

    category_names = sorted({
        category
        for item in comparison
        for category in item["categories"]
    })

    category_rows = []

    for category in category_names:
        cells = [f"<td>{html.escape(category)}</td>"]

        for item in comparison:
            values = item["categories"].get(category, [])
            value = (
                f"{sum(values) / len(values) * 100:.2f}%"
                if values else "N/A"
            )
            cells.append(f"<td>{value}</td>")

        category_rows.append("<tr>" + "".join(cells) + "</tr>")

    report_dir = output_dir / "comparison"
    report_dir.mkdir(parents=True, exist_ok=True)

    report_path = report_dir / "benchmark-report.html"

    document = f"""<!doctype html>
<html lang="ko">
<head>
<meta charset="utf-8">
<title>Basalt 양자화 모델 비교</title>
<style>
body{{font-family:system-ui,sans-serif;max-width:1100px;margin:40px auto;padding:0 20px;color:#222}}
table{{border-collapse:collapse;width:100%;margin:20px 0}}
th,td{{border:1px solid #ddd;padding:10px;text-align:left}}
th{{background:#f3f3f3}}
small{{color:#666}}
</style>
</head>
<body>
<h1>Basalt 양자화 모델 비교 보고서</h1>
<p>생성 시각: {datetime.now().isoformat(timespec="seconds")}</p>
<h2>종합 결과</h2>
<table>
<tr>
<th>모델</th><th>채점 평균</th><th>채점 문항</th>
<th>성공 요청</th><th>실패 요청</th>
<th>전체 실행 시간(초)</th><th>Completion tok/s</th>
</tr>
{''.join(html_rows)}
</table>
<h2>카테고리별 점수</h2>
<table>
<tr><th>카테고리</th><th>IQ3_XXS</th><th>IQ4_XS</th></tr>
{''.join(category_rows)}
</table>
<h2>결과 해석 시 주의사항</h2>
<ul>
<li>채점 평균은 자동 채점 또는 scores.csv에 입력된 수동 점수를 기준으로 계산합니다.</li>
<li>채점되지 않은 문항은 평균의 분모에서 제외합니다.</li>
<li>Completion tok/s는 completion token 합계를 요청 시간 합계로 나눈 값이며 순수 GPU decode 속도와 다릅니다.</li>
<li>서버 시작 및 모델 로딩 시간은 문항 실행 시간에 포함하지 않습니다.</li>
<li>각 모델은 별도 실행 결과 중 가장 최근 실행을 비교합니다.</li>
</ul>
<h2>실행 결과 위치</h2>
<ul>
<li>IQ3_XXS: {html.escape(str(selected['IQ3_XXS']['dir']))}</li>
<li>IQ4_XS: {html.escape(str(selected['IQ4_XS']['dir']))}</li>
</ul>
</body>
</html>
"""

    report_path.write_text(document, encoding="utf-8")

    print("비교 보고서 생성 완료:")
    print(report_path)


def main():
    if len(sys.argv) < 2:
        raise SystemExit("Usage: benchmark.bat IQ3 | IQ4 | REPORT")

    command = sys.argv[1].upper()

    if command in MODELS:
        run_benchmark(command)
    elif command == "REPORT":
        report()
    else:
        raise SystemExit("Unknown command. Use IQ3, IQ4, or REPORT.")


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        print("\n사용자 중단")
        sys.exit(130)
    except Exception as error:
        print("\nERROR:", error)
        sys.exit(1)
