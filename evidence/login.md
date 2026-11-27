# DB 로그인 검증 기록 · 2026-11-23

최근 상태: 기존 Web/WAS 인증 검증 이후 EC2 stop/start와 영구 CLI 설치를 진행했고 로그인 타임아웃이 보고됐다. 사용자가 WAS/DB 인스턴스를 꺼둔 상태임을 밝힌 뒤 인스턴스 시작 후 Web 로그인이 성공했다고 보고해 문제가 해소됐다. 최신 성공 응답 원문은 미제공이다.

실제 EC2에 접속하거나 원격 데이터를 변경하지 않고 아래 항목을 확인했다.

| 항목 | 확인 결과 |
| --- | --- |
| Java 컴파일 | Microsoft OpenJDK 17.0.21.1, `--release 17 -Xlint:all`, Servlet 4.0.1 API로 4개 구현 소스와 해시 시험 소스 컴파일 성공; 경고 없음 |
| 비밀번호 해시 | `PASSWORD_HASHER_TEST_OK checks=50` |
| 해시 시험 범위 | Python hashlib 독립 기준값, 정상·오류 비밀번호, 한글·특수문자, 랜덤 salt, 잘못된 형식·반복 수·Base64·변조, 평문 거부 |
| 호환성 검토 | 기존 users.password VARCHAR(255)에 90문자 형식 저장; user_id와 외래키 유지 |
| 소스 검토 | PreparedStatement 사용자 조회, 인증 성공 시 새 세션·900초 유휴 만료, 실제 DB 역할 반영, MySQL 앱/변환 계정 분리, 한 트랜잭션에서 변환 및 실패 시 rollback 구현 확인 |

추가 사용자 증적 확인:

- DB 스크린샷에서 원본 85행과 별도 스키마의 복구본 85행 일치를 확인했다.
- SHOW GRANTS에서 diaglab_migrate 계정의 SELECT(user_id,password)·UPDATE(password)를 확인했다.
- WAS 실행 스크린샷에서 `--check`의 users_total=85, plaintext_to_convert=85, already_hashed=0 및 `MIGRATION_CHECK_OK (no data changed)`를 확인했다.
- WAS 로그인 응답 스크린샷에서 HTTP 200·LOGIN_OK·업무 사용자 user_id=3·role=PARTNER를 확인했다. 쿠키·비밀번호 원문은 기록하지 않는다.
- WAS의 쿠키 세션 조회 200, 오류 비밀번호 거부 401, 로그아웃 200, 로그아웃 후 조회 401에 사용자가 모두 성공했다고 보고했다.
- Web Apache 경유 로그인 200, 쿠키 Path=/, 세션 조회 200, 오류 비밀번호 거부 401, 로그아웃 200 및 후속 조회 401에 사용자가 모두 성공했다고 보고했다. Web 결과 원문은 별도 미제공이다.
- 최종 WAS `--check` 스크린샷에서 users_total=85, plaintext_to_convert=0, already_hashed=85, MIGRATION_CHECK_OK를 확인했다. 전체 85행이 지원 해시 형식으로 저장됐음을 확인했다.
- 사용자가 평문 복구본 삭제 성공과 삭제 이후 Web 로그인 정상 동작을 보고했다. 삭제 명령의 출력 원문은 별도 미제공이다.

기능 상태: **Web→WAS→DB의 실제 업무 계정 로그인·세션 유지·로그아웃 검증 완료**. 서버 배포 명령 자체의 출력은 없지만 WAS의 응답 증적과 Web 검증 완료 보고를 구분해 반영했다.

아래 항목은 실제 환경에서 추가 검증해야 한다.

- 임시 변환 계정 diaglab_migrate@10.0.31.203 제거 여부 확인.

원본/복구본 ID 집합 비교 결과 원문은 받지 못했다. 복구본은 사용자 보고로 삭제 완료됐으며, 그 결과를 확인한 것으로 소급 기록하지 않는다. 평문 복구본을 필요로 하는 이전 rollback.sql은 정리 이후 사용 대상이 아니다.

장애를 유발한 rollback 시험, 900초 유휴 만료의 실제 대기 시험, 외부 공격자 인스턴스에서의 접속 시험은 아직 수행 증적이 없다.

JDBC CLI의 `DB_CONNECTION_OK`와 TLS 값은 사용자 성공 보고로 확인했다. 로컬 컴파일/해시 시험, WAS 응답 스크린샷, WAS·Web 전체 검증 완료 보고를 각각의 증거 수준으로 구분한다.
