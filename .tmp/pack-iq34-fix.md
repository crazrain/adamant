# BRIDGE-REQ: iq34-recommend-fix-20261123

앞선 질문(iq34-recommend-20261123)의 팩에 사실 오류가 있어 정정한다. 답의 근거를 다시 판단해줘.

## 정정

- 머신 RAM은 64GiB가 아니라 **95.5 GiB(96GB)**다. 실측: TotalPhysicalMemory 102,511,546,368 bytes
- 따라서 "IQ4_XS complement 55.2GiB가 64GiB RAM에 딱 붙는다"는 프레이밍은 틀렸다

## 변함없는 실측 사실

- IQ4_XS 시동 시 `page-locking refused (out of memory)` 상시 발생 — 물리 RAM 부족이 아니라 Windows working-set 한도/VirtualLock 제약으로 55.2GiB 전체 page-lock에 실패하고, working-set minimum + VirtualLock 폴백으로 54.6GiB 잠금 (14초 소요)
- IQ4는 클린 시동(고아 프로세스 없음)에서만 안정, 엔진 크래시 후 재부팅 필요 — 이 증상 자체는 RAM 96GB에서도 반복 관측됨
- IQ3_XXS complement 40.4GiB는 폴백 없이 `page-locked and mapped` 성공
- 벤치 수치·크래시 상관(41세션 hc 체크 8/8)·슬롯 수 등 나머지 전부 유효

## 질문

96GiB RAM 전제라면 네 답("IQ3_XXS 기본 통일, IQ4는 품질 평가 후보로만")에서 바뀌는 부분이 있나? 특히 "메모리 여유" 항목 — 물리 RAM 여유는 충분하지만 page-lock 실패와 클린 시동 요구라는 운영 마찰은 그대로인 상태에서, 권고의 순위나 강도가 달라지는지 답해줘.
