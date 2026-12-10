
import csv
import json
from pathlib import Path
from collections import defaultdict

ROOT = Path(__file__).resolve().parent
RESULTS = ROOT / "results"
JUDGE_FILE = RESULTS / "judge" / "judge_scores.csv"

MODELS = ["IQ3_XXS", "IQ4_XS"]
EXPECTED_TOTAL = 200
EXPECTED_MANUAL = 70

def read_csv(path):
    with path.open("r", encoding="utf-8-sig", newline="") as f:
        return list(csv.DictReader(f))

def number(value, label):
    try:
        return float(value)
    except (ValueError, TypeError):
        raise ValueError(f"{label} 점수가 비어 있거나 숫자가 아닙니다: {value!r}")

def main():
    judge_rows = read_csv(JUDGE_FILE)

    judge_map = {}
    for row in judge_rows:
        key = (row["model"], row["id"])
        if key in judge_map:
            raise ValueError(f"Judge 중복 항목: {key}")
        judge_map[key] = row

    merged = []
    summaries = {}

    for model in MODELS:
        score_file = (
            RESULTS / model / next(
                d.name for d in (RESULTS / model).iterdir()
                if d.is_dir()
            ) / "scores.csv"
        )

        rows = read_csv(score_file)
        seen_ids = set()
        model_results = []

        for row in rows:
            qid = row["id"]

            if qid in seen_ids:
                raise ValueError(f"{model}: 중복 문항 ID {qid}")
            seen_ids.add(qid)

            if row["grading_status"] == "manual_review":
                key = (model, qid)

                if key not in judge_map:
                    raise ValueError(f"{model}: Judge 점수 누락 {qid}")

                judge = judge_map[key]

                if judge["category"] != row["category"]:
                    raise ValueError(f"{model}: 카테고리 불일치 {qid}")

                score = number(judge["score"], f"{model}/{qid}")
                source = "judge"
            else:
                score = number(
                    row["final_score_0_1"],
                    f"{model}/{qid}"
                )
                source = "automatic"

            if not 0 <= score <= 1:
                raise ValueError(f"{model}/{qid}: 범위 밖 점수 {score}")

            result = {
                "model": model,
                "id": qid,
                "category": row["category"],
                "subtype": row["subtype"],
                "score": score,
                "source": source,
                "elapsed_s": row["elapsed_s"],
                "completion_tokens": row["completion_tokens"],
            }
            model_results.append(result)
            merged.append(result)

        manual_count = sum(
            r["source"] == "judge" for r in model_results
        )
        auto_count = sum(
            r["source"] == "automatic" for r in model_results
        )

        if len(model_results) != EXPECTED_TOTAL:
            raise ValueError(
                f"{model}: 문항 수 {len(model_results)}개 "
                f"(기대값 {EXPECTED_TOTAL})"
            )

        if manual_count != EXPECTED_MANUAL:
            raise ValueError(
                f"{model}: Judge 채점 {manual_count}개 "
                f"(기대값 {EXPECTED_MANUAL})"
            )

        categories = defaultdict(list)
        for r in model_results:
            categories[r["category"]].append(r["score"])

        summaries[model] = {
            "total_count": len(model_results),
            "automatic_count": auto_count,
            "judge_count": manual_count,
            "average_score": sum(
                r["score"] for r in model_results
            ) / len(model_results),
            "category_scores": {
                category: {
                    "count": len(scores),
                    "average": sum(scores) / len(scores),
                }
                for category, scores in sorted(categories.items())
            },
        }

    # Judge에만 있고 원본 scores.csv에는 없는 항목 검사
    expected_judge_keys = {
        (r["model"], r["id"])
        for r in merged if r["source"] == "judge"
    }
    actual_judge_keys = set(judge_map)

    if expected_judge_keys != actual_judge_keys:
        missing = expected_judge_keys - actual_judge_keys
        extra = actual_judge_keys - expected_judge_keys
        raise ValueError(
            f"Judge 매칭 불일치\n누락: {sorted(missing)}\n"
            f"불필요한 항목: {sorted(extra)}"
        )

    # 통합 결과 CSV
    merged_file = RESULTS / "merged_scores.csv"
    with merged_file.open("w", encoding="utf-8-sig", newline="") as f:
        writer = csv.DictWriter(f, fieldnames=merged[0].keys())
        writer.writeheader()
        writer.writerows(merged)

    # 요약 JSON
    summary_file = RESULTS / "merged_summary.json"
    summary_file.write_text(
        json.dumps(summaries, ensure_ascii=False, indent=2),
        encoding="utf-8"
    )

    print("\n========== 통합 채점 결과 ==========")

    for model, data in summaries.items():
        print(f"\n[{model}]")
        print(f"전체 문항: {data['total_count']}")
        print(f"자동 채점: {data['automatic_count']}")
        print(f"Judge 채점: {data['judge_count']}")
        print(f"통합 평균: {data['average_score'] * 100:.4f}%")

        for category, info in data["category_scores"].items():
            print(
                f"  {category}: {info['average'] * 100:.4f}% "
                f"({info['count']}문항)"
            )

    iq3 = summaries["IQ3_XXS"]["average_score"] * 100
    iq4 = summaries["IQ4_XS"]["average_score"] * 100

    print("\n========== 최종 비교 ==========")
    print(f"IQ3_XXS: {iq3:.4f}%")
    print(f"IQ4_XS:  {iq4:.4f}%")
    print(f"점수 차이 (IQ4 - IQ3): {iq4 - iq3:+.4f}%p")

    print("\n검증 완료: 문항 누락, 중복, Judge 매칭 검사 통과")
    print(f"CSV: {merged_file}")
    print(f"JSON: {summary_file}")

if __name__ == "__main__":
    main()
