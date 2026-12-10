# Tasks: 001-meanwhile-mvp

Index for the epic. The task definitions live in `sprints/SNN/tasks.md` (that is what
`/implement-epic` hands to each sprint worker). Execution order, dependencies and contracts are
in [sprint-plan.md](sprint-plan.md).

- **Source**: `/spec.md` v0.1.0 (requirement IDs referenced in each task's `<reqs>`)
- **Task ids**: T001–T117, global and stable. Never renumber; deprecate instead. T059 moved
  from S08 to S15 on 2026-12-06 when S08 was split; T100–T102 were added then. T103–T110 (S16)
  were added on 2026-12-08 after the competitor review.
- **Type key**: `test` = write the failing test first, `impl` = make it pass, `config`, `docs`,
  `manual` (signed off in `/docs/qa-checklist.md`)
- **Shared fixtures** (`/fixtures/sky`, `/fixtures/city-search.json`, `/fixtures/place-files`)
  are the cross-platform test oracle. The TypeScript, Swift and Kotlin ports all run them.

| Sprint | Name | Layer | Hours | Tasks | Ids |
|--------|------|-------|-------|-------|-----|
| S01 | contracts-and-scaffold | 1 | 6 | 6 | T001–T006 |
| S02 | sky-model-reference | 2 | 14 | 9 | T007–T015 |
| S03 | city-index | 2 | 10 | 5 | T016–T020 |
| S04 | important-days | 2 | 10 | 5 | T021–T025 |
| S05 | pipeline-core | 3 | 20 | 10 | T026–T035 |
| S06 | pipeline-moments | 4 | 18 | 9 | T036–T044 |
| S07 | web | 3 | 16 | 7 | T045–T051 |
| S08 | ios-core | 3 | 14 | 7 | T052–T058 |
| S15 | ios-app-shell (requires macOS) | 4 | 6 | 4 | T059, T100–T102 |
| S09 | ios-live-sky-and-their-day (requires macOS) | 5 | 22 | 8 | T060–T067 |
| S10 | ios-widgets (requires macOS) | 5 | 14 | 5 | T068–T072 |
| S11 | ios-moments-and-paywall (requires macOS) | 6 | 22 | 8 | T073–T080 |
| S16 | ios-reach-and-reminders (requires macOS) | 7 | 16 | 8 | T103–T110 |
| S17 | ios-manage-and-polish (requires macOS, added 2026-12-11) | 7 | 14 | 7 | T111–T117 |
| S12 | integration-privacy-release-readiness (requires macOS) | 8 | 14 | 6 | T081–T086 |
| S13 | android-foundation (M3 gate) | 9 | 16 | 5 | T087–T091 |
| S14 | android-parity | 10 | 36 | 8 | T092–T099 |
| | **Total** | | **268** | **117** | |

## Cross-sprint inputs

Task `<depends>` only lists tasks within the same sprint. Inputs from earlier layers:

| Consumer | Needs | From |
|----------|-------|------|
| S05 T031 | sun table | S02 package |
| S05 T034 | city id set | S03 index |
| S05 T030 | important-days evaluator and table | S04 |
| S07 T046 | approved contact sheet | S02 T015 |
| S07 T047, S08 T054, S13 T089 | sky model + `/fixtures/sky` | S02 T013–T014 |
| S07 T051, S08 T056, S13 T090 | city index + golden fixture | S03 T016–T019 |
| S08 T057 | sample place files | S01 T004 |
| S11 T075 | push payload contract | S01 T003 (pipeline sender in S06 is verified end-to-end in S12) |
| S12 T081 | staging pipeline with FCM | S06 T041 |

## Requirement coverage

| Requirement | Tasks |
|-------------|-------|
| REQ-PLC-001 | T064, T082, T084, T094 |
| REQ-PLC-002 | T016–T019, T051, T055–T056, T088, T090, T102 |
| REQ-PLC-003 | T079–T080, T098 |
| REQ-PLC-004 | T033–T034, T057, T059, T091 |
| REQ-SKY-001 | T012–T014, T046–T047, T053–T054, T062, T088–T089, T092 |
| REQ-SKY-002 | T062, T092 |
| REQ-SKY-003 | T068–T072, T095 |
| REQ-SKY-004 | T033, T057–T058, T062, T091 |
| REQ-SKY-005 | T105 |
| REQ-DAY-001 | T008–T009, T063, T093 |
| REQ-DAY-002 | T060–T061, T063, T092 |
| REQ-DAY-003 | T060–T061, T092 |
| REQ-DAY-004 | T029–T030, T063, T093 |
| REQ-DAY-005 | T076, T096 |
| REQ-DAY-006 | T103–T104 |
| REQ-DAY-007 | T103–T104 |
| REQ-MOM-001 | T036–T038, T041 |
| REQ-MOM-002 | T039–T040, T074–T075, T096 |
| REQ-MOM-003 | T073–T074, T096 |
| REQ-MOM-004 | T077, T096 |
| REQ-MOM-005 | T050, T078, T081, T097 |
| REQ-ONB-001 | T006, T064, T094 |
| REQ-ONB-002 | T064, T094 |
| REQ-SET-001 | T065, T094, T104 |
| REQ-PAY-001 | T079–T080, T098 |
| REQ-PAY-002 | T073, T096 |
| REQ-PAY-003 | T109 |
| REQ-SYS-001 | T106–T107 |
| REQ-SYS-002 | T108 |
| REQ-LOC-001 | T110 |
| NFR-001 | T067 |
| NFR-002 | T035 |
| NFR-003 | T043–T044 |
| NFR-004 | T027, T043 |
| NFR-005 | T049, T062, T066, T092 |
| NFR-006 | T068, T095 |
| NFR-007 | T005–T006, T066, T101 |
