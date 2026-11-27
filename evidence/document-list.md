# 본인 문서 목록 검증 — 2026-11-25

2026-11-25 제출자 목록 스크린샷에 문서 84번(`report-text.xml`)과 1번이 최신순으로 표시됐다. 두 행 모두 사업 번호 1, 처리 상태 ‘접수 완료’였다. 사용자는 쿠키 없는 WAS 목록 요청에서 401 응답을 확인했고, 다른 계정으로 로그인한 목록에서는 84번이 보이지 않았다고 보고했다. 아래 표는 로컬 검사 결과다.

| 검사 | 직접 실행한 결과 |
| --- | --- |
| Java17/Servlet4.0.1 호환성 | Microsoft OpenJDK 17.0.21.1, `--release 17 -Xlint:all -encoding UTF-8`로 Db·DocumentsServlet·테스트 컴파일 성공, 경고 없음 |
| 서버 로직 | `DOCUMENTS_SERVLET_TEST_OK checks=144` |
| JSON | Java가 만든 한글·제어문자·따옴표·역슬래시·emoji·null 포함 응답을 Node `JSON.parse`로 해석 성공, `DOCUMENTS_JSON_PARSE_OK` |
| 화면 문법 | documents.html·upload.html의 인라인 JS 문법 검사 통과 |
| 화면 동작 | Node VM/fake DOM/fetch 회귀 시험 5개 통과 |

서버 로직 시험은 세션 누락/비정상 역할/잘못된 ID 거부, PARTNER·ADMIN의 타 user_id 질의 거부, 단일 before 커서 검증, 사용자 소유 조건이 있는 PreparedStatement와 실제 바인딩, 빈 목록, null 사업, 50/51행 경계·추가 페이지, JSON 문자 처리 및 SQL 예외의 자원 정리를 포함한다. 이 로컬 시험에서는 JDBC와 Servlet 요청의 테스트 대역을 사용했다.

SQL 장애의 HTTP 응답이 503 DATABASE_UNAVAILABLE이며 원본 SQL 오류·파일 경로를 노출하지 않는 처리는 소스로 확인했다. HTTP 수준에 DB 장애를 주입해 시험한 것으로 표현하지 않는다.

화면 시험은 안전한 textContent 출력, 50+50건 페이지 추가, 새로고침의 커서 초기화, 401의 기존 자료 제거, HTTP/네트워크 실패 후 버튼 및 재시도 복구, 중복 요청 차단을 포함한다. 실제 브라우저 렌더링·포트포워딩·Apache 프록시 통합 시험은 아니다.

## 실제 서버 적용 뒤 확인할 항목

- status가 없을 때만 추가하고 기존 84번 문서의 기본값 SUBMITTED 확인. 이 값은 접수 초기값이지 과거 파싱 성공 증거가 아니다.
- Web 프록시 경유 무쿠키 `/documents` 응답 확인. WAS 직접 요청의 401은 사용자 보고로 확인했다.
- ADMIN 계정도 같은 소유자 필터를 적용하는지 서버에서 별도 확인.
- 로그인 상태에서 user_id/doc_id 등 미지원 질의값은 400으로 거부되는지 확인.
- 기존 업로드 동작과 별도로 목록 응답이 JSON으로 표시되는지 확인.

기본 원칙 참고: [OWASP Authorization Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Authorization_Cheat_Sheet.html), [MySQL 8.4 ALTER TABLE](https://dev.mysql.com/doc/refman/8.4/en/alter-table.html).
