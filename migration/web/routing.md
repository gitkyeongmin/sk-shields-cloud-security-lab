# 기존 Web 요청과 WAS 컨텍스트 대응

새 서버에 구성할 가상 호스트 예시와 점검 순서는 [WEB–WAS 설치와 연동](../00-web-was-setup.md)에 있다. 이 표는 기존 환경에 대한 근거다.

| Web | 메서드 및 공개 경로 | WAS 8080 처리 경로 | 근거 |
| --- | --- | --- | --- |
| 8081 | GET /upload.html | 정적 응답 위치는 가상 호스트에 따름 | 응답 원문 web/responses/8081/upload.html |
| 8081 | GET /login · POST /login | /app/login | Web 원문·기존 라우팅 기록 |
| 8081 | POST /upload | /app/upload | Web 원문·기존 라우팅 기록 |
| 8081 | POST /logout | /app/logout | Web 원문·기존 라우팅 기록 |
| 8081 | GET /documents.html | 목록 화면 | Web 원문에서 링크 확인 |
| 8081 | GET /documents · POST /preview | /app/documents · /app/preview | 기존 설계·프로젝트 목록 UI. 미리보기 실서버 배포 미확인 |
| 8082 | GET /a01-upload/upload.html | 정적 응답 위치는 가상 호스트에 따름 | 응답 원문 web/responses/8082/upload.html |
| 8082 | GET /a01-upload/login · POST /a01-upload/login | /a01-upload/login | Web 원문·기존 컨텍스트 기록 |
| 8082 | POST /a01-upload/upload | /a01-upload/upload | Web 원문 및 기존 브라우저 검증 |
| 8082 | POST /a01-upload/logout | /a01-upload/logout | Web 원문 |
| 8082 | GET /a01-upload/documents.html | 목록 화면 | Web 원문에서 링크 확인. 서버에서 /var/www/html/a01-upload/documents.html 위치 확인. 원문과 조회 매핑은 추가 대조 |
| 8082 | GET /a01-demo/ | /a01-demo/ | 가상 데이터 시연 앱의 기존 배포 기록 |
| WAS 로컬 | GET /a01-upload/internal/project | /a01-upload/internal/project | 내부 전용. 공개 Apache 매핑 대상에서 제외 |

기본 80 경로에서 /api/config 및 /app/api/config의 403과 /healthcheck/index.jsp의 200을 확인한 기록이 있다. 예전 PC의 로컬 포트 번호는 실제 Web 리스너 번호와 다를 수 있으므로 포트포워딩 목적지와 활성 httpd 가상 호스트를 함께 확인한다.
