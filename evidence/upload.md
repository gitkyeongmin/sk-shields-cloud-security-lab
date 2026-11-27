# XML 업로드 검증 — 2026-11-24

로컬 검증 결과와 사용자가 EC2에서 제공한 증적을 구분한다.

## 사용자 실행 증적

- 무쿠키 WAS POST `/app/upload`가 `401` 및 `Cache-Control: no-store`를 반환했다고 사용자가 보고했다. 최신 본문 원문은 미제공이다.
- 사용자가 테스트 XML 업로드 성공을 보고했고 DB 스크린샷에서 `doc_id=84`, `project_id=1`, `user_id=3`, `file_name=report-text.xml`의 새 제출 이력을 확인했다.
- WAS의 uploads 디렉터리 목록 스크린샷에서 `document-1258827885921044242.xml`, 222바이트, `tomcat:tomcat`, 권한 600인 실제 파일을 확인했다. 사용자는 DB 업로드 정보도 확인했다고 재보고했다. WAS 원본 저장과 DB 제출 이력 기록 단계는 사용자 증적으로 확인했다.
- 업로드 HTTP 201·UPLOAD_OK 원문과 84번 행의 file_path 조회 원문은 미제공이므로 정확한 경로 대조·원본 내용/해시 일치까지 직접 검증했다고 표현하지 않는다. XML 본문이 DB에 저장된 것으로 표현하지 않는다. 이번 구현은 WAS에 원본 파일을 두고 DB에 메타데이터를 기록한다.

## 로컬 검증

| 검증 | 실제 결과 |
| --- | --- |
| Java 호환성 | Microsoft OpenJDK 17.0.21.1, Servlet API 4.0.1, `javac --release 17 -Xlint:all -encoding UTF-8`로 기존 Db·신규 UploadServlet·테스트 컴파일 성공, 경고 없음 |
| 저장·인증 시험 | `UPLOAD_SERVLET_TEST_OK checks=83` |
| 화면 JS | Node VM으로 수정된 HTML의 인라인 스크립트 문법 검사, `WEB_UPLOAD_JS_SYNTAX_OK scripts=1` |

83개 검사는 파일명·경로·확장자·길이·제어문자 처리, 미인증/잘못된 세션의 본문 파싱 전 401 차단, 실제 임시 파일 저장과 원본 바이트 유지, 동일 파일명 독립 저장, SQL 바인딩, 없는 사업, SELECT/INSERT/생성키 오류의 rollback·생성 파일 정리 및 기존 파일 보존, 저장 경로 오류, 커밋 응답 유실 시 파일 보존을 포함한다. JDBC와 Servlet 요청은 테스트 대역이며 실제 DB나 네트워크를 사용하지 않는다. 테스트 파일은 서버에 배포하지 않는다.

실제 환경에서 남은 확인 사항:

- 추가 증적이 필요하면 84번 문서의 DB file_path 원문과 WAS 파일 경로 대조. 현재 사용자 보고 및 WAS 실파일 존재 증적까지 확인한 상태다.
- 필요한 경우 HTTP 201·UPLOAD_OK와 같은 doc_id 응답 증적 수집. 현재 정상 업로드 근거는 사용자 보고와 DB 행이다.
- 실제 multipart 크기 초과·빈 파일 차단. 미로그인 401은 사용자 보고로 확인했다.

실제 사업 목록의 1~10번은 사용자 SQL 출력으로 확인했다. 현재 MySQL 계정의 SHOW GRANTS 원문은 미제공이며 권한 구성을 직접 조회한 것으로 표현하지 않는다. 정상 업로드 DB 행 확인 이후 동일 권한 조회를 불필요하게 반복하지 않는다.

업로드의 WAS 파일 저장과 DB 제출 이력 기록은 사용자 증적으로 확인했다. XML 파싱, 처리 상태 저장, 본인 문서 목록, 내부 API와 XXE·SSRF 재현은 아직 구현·검증하지 않았다.

참고한 기본 API와 저장 원칙: [Tomcat 9 MultipartConfig](https://tomcat.apache.org/tomcat-9.0-doc/servletapi/javax/servlet/annotation/MultipartConfig.html), [HttpServletRequest.getParts](https://tomcat.apache.org/tomcat-9.0-doc/servletapi/javax/servlet/http/HttpServletRequest.html#getParts()), [OWASP File Upload Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/File_Upload_Cheat_Sheet.html).
