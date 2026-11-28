# WEB·WAS 이관 자료

처음 구축하는 담당자는 [WEB–WAS 설치와 연동](00-web-was-setup.md)부터 읽는다. 서버 접속 정보와 신규 사설 주소를 준비한 다음 WEB에는 Apache를, WAS에는 Java와 Tomcat을 설치한다. 각 기능의 소스를 확인하거나 수정할 때는 [기능 파일 경로표](01-paths.csv)를 사용한다.

| 하려는 일 | 열어 볼 자료 |
| --- | --- |
| 설치, 서비스 기동, 가상 호스트 연결, 포트별 기능 점검 | [WEB–WAS 설치와 연동](00-web-was-setup.md) |
| 직접 적용한 화면·서블릿·셸 도구·접근 제어 파일의 기존 서버 경로 찾기 | [계층 · 경로 · 파일](01-paths.csv) |
| 기존 DB·문서 원본을 옮기고 새 서브넷으로 전환 또는 원복하기 | [이관 절차](02-migration.md) |
| 서버 유닛, 배포본, 권한, 파일 사본의 출처와 미확보 항목 확인 | [근거 및 수록 범위](03-coverage.md) |

## 기능별 소스 찾기

| 기능 | 기존 서버와 보관 자료 |
| --- | --- |
| 로그인·로그아웃 | WAS의 `LoginServlet.java`, `PasswordHasher.java`, `Db.java`가 DB 인증·세션을 담당한다. WEB 터미널 도구는 [web/bin](web/bin/), WAS 원문은 [공통 Java 소스](was/shared/src/lab/)에 있다. `PasswordMigration.java`는 기존 계정의 비밀번호 해시 전환에 사용한 관리 도구다. |
| XML 문서 제출 | [8081 업로드 화면](web/responses/8081/upload.html)과 [8082 업로드 화면](web/responses/8082/upload.html)은 서로 다른 URL을 호출한다. 기존 WAS의 포트별 `UploadServlet.java` 위치는 경로표에 있다. ZIP에 수록한 [업로드 서블릿](was/a01-upload/src/lab/UploadServlet.java)은 8082용이다. |
| 내 문서 목록 | WEB의 `documents.html`이 WAS의 [DocumentsServlet.java](was/shared/src/lab/DocumentsServlet.java)에 목록을 요청한다. [프로젝트 HTML 사본](web/project/documents.html)은 루트 경로용이다. 8082 목록 HTML은 기존 WEB의 `/var/www/html/a01-upload/documents.html`에서 확보한다. |
| 포트별 보안 | 8082의 업로드 서블릿은 XML 정책과 사업별 제출 권한을 확인하고 [내부 조회 서블릿](was/a01-upload/src/lab/InternalProjectServlet.java)은 요청 위치·세션·사업 권한을 확인한다. 별도 시연 앱의 `a01-demo.xml`은 해당 앱에만 적용했던 접근 제어 설정이다. 8081의 V 버전 반영은 사용자 보고이며 교체 이후 실행 결과는 미확인이다. |

## 선택 도구와 예시

- [수집 도구](tools/README.md)는 기존 호스트나 AWS 설정을 조사할 때, [빌드 도구](was/BUILD.md)는 8082 WAR를 소스에서 새로 만들어야 할 때 사용한다.
- [examples](examples/)에는 정상 문서, 정책 점검용 XML과 JDBC 설정 견본이 있다. [미리보기](was/optional/preview/)는 로컬 준비본으로 남겼다.
- 기존 8082 WAR는 서버의 `/var/lib/tomcat/webapps/a01-upload.war`에서 발견됐다. ZIP에는 이 바이너리, 8081 V 버전 소스·바이너리, 운영 DB 비밀번호·문서 데이터가 들어 있지 않다. [파일 무결성 목록](SHA256SUMS.txt)
