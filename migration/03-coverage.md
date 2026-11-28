# 수록 범위와 미확보 원본

서울 리전 SSM 엔드포인트에 연결되지 않았고, ZIP 생성 시점에 읽을 수 있는 PC 수집 결과가 없었다. 이번 세션에서 원본 EC2의 설정 전체와 권한을 직접 대조하지 못했다.

| 항목 | 수록 범위 | 추가 확보·검증 대상 |
| --- | --- | --- |
| Web 페이지 | 포워딩으로 저장한 8081·8082 업로드 원문과 문서 목록의 프로젝트 사본 | 두 포트의 디스크상 정적 파일과 최신 목록 화면. 추가 수집한 응답은 live/에 보존 |
| Apache | 알려진 세 가상 호스트 파일 경로, 기존 공개 경로, 쿠키·백엔드 주소 점검 항목 | 활성 Includes·가상 호스트·로그·SELinux·방화벽 원본. 수집한 httpd 발췌는 원본 전체와 다름 |
| 8081 /app | 사용자 반영 보고, 기존 경로와 PC 원본 SHA-256 bd8301c374f52c8149dcded05e6acfde3d80aa63bf692c843daf64e301f2e9f4 | 취약 상태 재배포용 소스·바이너리 제외. 현재 로드한 클래스와의 일치 여부 미확인. 신규 보안 대체안은 별도 검증 |
| 8082 /a01-upload | 보안 업로드·내부 조회 원문, 관련 공통 Java, 오프라인 WAR 빌드 도구 | 실제 WAR·web.xml·Context, JDBC 드라이버 파일 및 버전. 재빌드본과 과거 배포본의 바이너리 동등성 미확인 |
| /a01-demo, healthcheck | 역할·원래 위치와 과거 관찰 결과 | 원래 WAR/JSP·Context 원문과 현재 활성 여부 |
| DB·XML 파일 | JDBC 키·권한·호스트 의존성, SQL 목록 점검, 원본 저장 경로와 정합성 확인 순서 | 업무 DB·첨부 원본·비밀은 소유 팀이 보호된 경로에서 별도 이전 |
| AWS 및 운영 | 주소 대응표, SG 방향, SSM, CLI와 관리 도구, 호스트/네트워크 수집기 | 신규 서브넷 ID·SG·IAM·라우팅·NACL, 두 서비스의 실제 모드·UID/GID·레이블 현장 비교 |

과거 네트워크 도식은 이전 배치를 나타낸다. 신규 서브넷에서 배포·기동·데이터 복원은 실행하지 않았다.

## 경로별 근거와 이관 메모

[기능 파일 경로표](01-paths.csv)는 팀이 직접 적용한 기능 파일의 기존 서버 디렉터리를 보여준다. 패키지 기본 파일, 기동 설정, 빌드 산출물, 배포 여부를 확인하지 못한 로컬 소스까지 포함한 기존 조사 기록 35개 항목은 아래에 보존했다. 새 서버에서 패키지를 설치하고 연결하는 방법은 [설치와 연동](00-web-was-setup.md)에 있다. 보관 파일 경로는 이 문서가 있는 폴더 기준이다.

2026-11-27 사용자의 WEB·WAS 디렉터리 목록에서 8082 HTML과 Java 소스의 위치를 확인했다. 2026-11-28 사용자가 보낸 경로와 systemctl·find 출력에서 서비스 유닛 두 개 및 세 위치의 8082 WAR를 확인했다. 이 기록만으로 사본의 바이트 일치나 Tomcat이 실제 로드한 바이너리는 확정할 수 없다.

### WEB

#### 8081 업로드 화면

- 기존 기록 · /var/www/html/upload.html
- 근거 · HTTP 응답 바이트 확보. 사용자가 제공한 WEB 디렉터리 목록에서 파일명과 위치를 확인.
- 보관 자료·조치 · web/responses/8081/upload.html
- 이관 확인 · Apache가 읽을 수 있어야 함. 서버 모드 미확인.
- 파일 열기 · [upload.html](web/responses/8081/upload.html)

#### 8082 업로드 화면

- 기존 기록 · /var/www/html/a01-upload/upload.html (요청 URL /a01-upload/upload.html)
- 근거 · 포워딩으로 HTTP 응답을 저장했고, WEB 디렉터리 목록에서 파일명과 위치를 확인.
- 보관 자료·조치 · web/responses/8082/upload.html
- 이관 확인 · DocumentRoot/Alias/WAS 전달 여부를 활성 vhost에서 식별.
- 파일 열기 · [upload.html](web/responses/8082/upload.html)

#### 8081 문서 목록

- 기존 기록 · /var/www/html/documents.html
- 근거 · WEB 디렉터리 목록에서 파일명과 위치를 확인. 목록 화면 동작 검증. 보관 파일은 미리보기 버튼 포함 프로젝트 사본.
- 보관 자료·조치 · web/project/documents.html
- 이관 확인 · 원 서버의 목록 원문과 해시 대조.
- 파일 열기 · [documents.html](web/project/documents.html)

#### 8082 문서 목록

- 기존 기록 · /var/www/html/a01-upload/documents.html (요청 URL /a01-upload/documents.html)
- 근거 · WEB 디렉터리 목록에서 파일명과 위치를 확인. 8082 업로드 화면에 이 URL 링크가 있음.
- 보관 자료·조치 · live/에 응답이 있으면 해당 파일 사용
- 이관 확인 · 서버 파일과 보관 사본의 내용, 조회·미리보기 요청 경로 확인.

#### Apache 공통 설정

- 기존 기록 · /etc/httpd/conf/httpd.conf ; /etc/httpd/conf.modules.d/ ; /etc/httpd/conf.d/
- 근거 · RHEL Apache 2.4 계열; httpd 2.4.62 헤더 관찰 이력.
- 보관 자료·조치 · tools/collect-host.py 의 vhosts·proxy_modules·files
- 이관 확인 · 활성 Include·Listen·모듈, 실제 권한·SELinux 컨텍스트 대조.

#### 80 가상 호스트

- 기존 기록 · /etc/httpd/conf.d/reverse-proxy.conf
- 근거 · 80 가상 호스트와 프록시 확인 기록.
- 보관 자료·조치 · live/host-web.json 라우팅 발췌 또는 호스트 원본 필요
- 이관 확인 · Web→WAS 주소, 정확한 공개 URL, ProxyPassReverse 및 세션 쿠키 경로.

#### 8081 가상 호스트

- 기존 기록 · /etc/httpd/conf.d/xml-secure-8081.conf
- 근거 · 8081→WAS 8080/app 경로 기록.
- 보관 자료·조치 · live/host-web.json 라우팅 발췌 또는 호스트 원본 필요
- 이관 확인 · 파일명에 secure가 있어도 최신 WAS는 V 반영 보고.

#### 8082 가상 호스트

- 기존 기록 · /etc/httpd/conf.d/a01-demo-8082.conf
- 근거 · 8082 시연 가상 호스트 기록.
- 보관 자료·조치 · live/host-web.json 라우팅 발췌 또는 호스트 원본 필요
- 이관 확인 · /a01-upload 및 /a01-demo 공개 경로 확인. 내부 조회 URL 외부 노출 차단.

#### WEB 로그인·로그아웃 도구

- 기존 기록 · /usr/local/bin/web_login ; /usr/local/bin/web_logout
- 근거 · Web 터미널 사용 확인·프로젝트 사본.
- 보관 자료·조치 · web/bin/web_login ; web/bin/web_logout
- 이관 확인 · 설치 안내 0755. /usr/bin 경유 링크 사용 여부는 readlink·stat.
- 파일 열기 · [web_login](web/bin/web_login) · [web_logout](web/bin/web_logout)

#### 세션 캐시

- 기존 기록 · $HOME/.cache/diaglab/ (Web CLI 사용자의 홈)
- 근거 · 프로젝트 코드.
- 보관 자료·조치 · 새 로그인 시 CLI가 생성
- 이관 확인 · 디렉터리 0700, 쿠키 파일 0600. 부팅·세션·TTY 전용 값 재발급.

#### Apache 서비스

- 기존 기록 · /usr/lib/systemd/system/httpd.service
- 근거 · 사용자가 WEB에서 확인한 유닛 파일의 절대경로를 텍스트로 전달했다.
- 보관 자료·조치 · tools/collect-host.py service
- 이관 확인 · 서비스의 추가 설정(DropInPaths), 재시작 정책과 로그 경로 확인.

#### SELinux·방화벽·로그

- 기존 기록 · SELinux 정책·포트 ; OS 방화벽 ; httpd 로그
- 근거 · Enforcing 과 httpd_can_network_relay 확인 이력.
- 보관 자료·조치 · live/host-web.json 및 현장 점검
- 이관 확인 · httpd_can_network_connect/relay, 8081·8082의 포트 레이블, firewalld zone·활성 규칙은 현재 값 확인.

### WAS

#### 8081 업로드 소스

- 기존 기록 · /opt/diaglab/src/lab/UploadServlet.java
- 근거 · WAS 디렉터리 목록에서 파일명과 위치를 확인. 사용자가 V 소스 반영을 보고.
- 보관 자료·조치 · 8081 기존 구성 식별만. 보안 대체 원문 was/a01-upload/src/lab/UploadServlet.java
- 이관 확인 · 현재 8081 클래스 교체 여부·실행 결과는 별도 확인.

#### 8082 업로드·내부 조회 소스

- 기존 기록 · /opt/diaglab/a01-upload-src/UploadServlet.java, /opt/diaglab/a01-upload-src/InternalProjectServlet.java
- 근거 · WAS 디렉터리 목록에서 두 Java 소스를 확인. 8082 업로드 보관본은 8082port PC 사본과 이전 대조.
- 보관 자료·조치 · was/a01-upload/src/lab/
- 이관 확인 · 이관 시 위 서버 디렉터리를 사용하고 보관 사본과 서버 파일의 해시를 대조.
- 파일 열기 · [UploadServlet.java](was/a01-upload/src/lab/UploadServlet.java) · [InternalProjectServlet.java](was/a01-upload/src/lab/InternalProjectServlet.java)

#### 공통 Java 소스

- 기존 기록 · /opt/diaglab/src/lab/{Db,LoginServlet,PasswordHasher,DocumentsServlet}.java
- 근거 · 프로젝트 보관본 및 기존 배치 기록.
- 보관 자료·조치 · was/shared/src/lab/
- 이관 확인 · 두 WAR에서 개별 추출한 원본은 아님.
- 파일 열기 · [Db.java](was/shared/src/lab/Db.java) · [LoginServlet.java](was/shared/src/lab/LoginServlet.java) · [PasswordHasher.java](was/shared/src/lab/PasswordHasher.java) · [DocumentsServlet.java](was/shared/src/lab/DocumentsServlet.java)

#### 미리보기 소스

- 기존 기록 · /opt/diaglab/src/lab/PreviewServlet.java
- 근거 · 로컬 시험 완료. 이번 WAS의 /opt/diaglab/src/lab/ 목록에 PreviewServlet.java가 보이지 않았고, EC2 배포 여부는 미확인.
- 보관 자료·조치 · was/optional/preview/PreviewServlet.java
- 이관 확인 · DB documents.status 갱신 권한 확인. 미리보기 상태 전환 실측 별도.
- 파일 열기 · [PreviewServlet.java](was/optional/preview/PreviewServlet.java)

#### 비밀번호 관리 도구

- 기존 기록 · /opt/diaglab/src/lab/{PasswordMigration,PasswordHashCli}.java
- 근거 · 전환·관리 CLI 보관 소스. WAS의 /opt/diaglab/src/lab/ 목록에는 PasswordMigration.java가 보였으며 PasswordHashCli.java는 보이지 않았다.
- 보관 자료·조치 · was/admin/
- 이관 확인 · 일반 WAS 요청 처리 클래스와 분리. 기존 사용자의 해시 재변환 불필요.
- 파일 열기 · [PasswordMigration.java](was/admin/PasswordMigration.java) · [PasswordHashCli.java](was/admin/PasswordHashCli.java)

#### 빌드·라이브러리 디렉터리

- 기존 기록 · /opt/diaglab/build/ ; /opt/diaglab/lib/
- 근거 · 기존 컴파일·의존성 준비 경로.
- 보관 자료·조치 · was/BUILD.md 및 실제 서버 버전 목록
- 이관 확인 · 빌드 산출물과 배포 클래스 구분. JDBC JAR 실제 버전·해시 확인.
- 파일 열기 · [BUILD.md](was/BUILD.md)

#### Servlet API

- 기존 기록 · /usr/share/java/tomcat-servlet-api.jar
- 근거 · Servlet 4 API 경로 확인.
- 보관 자료·조치 · 호스트 RPM 의존성
- 이관 확인 · Tomcat 9/JDK 17. 컴파일 경로에 사용.

#### 8081 배포 클래스

- 기존 기록 · /var/lib/tomcat/webapps/app/WEB-INF/classes/lab/ ; /usr/share/tomcat/webapps/app/WEB-INF/classes/lab/
- 근거 · 두 경로가 기록에 등장.
- 보관 자료·조치 · live/host-was.json의 war_entries·directory_classes
- 이관 확인 · readlink -f 로 물리 경로 확인. 중첩 class 포함. 과거 클래스 파일 설치 안내 0644.
- 경로표는 프로젝트에 기록된 `/usr/share/tomcat/webapps/app/WEB-INF/classes/lab/UploadServlet.class`를 사용한다. 두 webapps 경로의 연결 관계와 교체 후 로드한 클래스는 현장 확인 대상이다.

#### JDBC 드라이버

- 기존 기록 · /var/lib/tomcat/webapps/app/WEB-INF/lib/ ; 각 앱의 WEB-INF/lib 또는 Tomcat 공용 lib
- 근거 · 프로젝트 JDBC/TLS 접속 보고.
- 보관 자료·조치 · Connector/J 원본 확보 필요
- 이관 확인 · 경로 및 버전·SHA-256 대조. 중복 버전 주의.

#### 8082 WAR·전개 디렉터리

- 기존 기록 · /var/lib/tomcat/webapps/a01-upload.war
- 근거 · WAS의 find 결과에 webapps, /opt/diaglab/backup/ 아래의 백업 디렉터리, /tmp/ 아래의 임시 디렉터리에서 같은 이름의 WAR가 나타났다. 설치 가이드에는 webapps에서 발견한 파일을 기존 배포본 확보 위치로 기재했다.
- 보관 자료·조치 · was/a01-upload + was/shared 및 원본 목록
- 이관 확인 · 현재 Tomcat이 사용하는 appBase·Context docBase와 전개 경로 확인. 서버 WAR의 원본 바이트와 각 사본의 해시는 아직 대조하지 않았다.

#### A01 시연 WAR

- 기존 기록 · /usr/share/tomcat/webapps/a01-demo.war
- 근거 · 독립된 가상 데이터 시연 앱 배포 기록.
- 보관 자료·조치 · WAR 해시 및 목록 수집 대상
- 이관 확인 · 업무 DB·파일 저장과 별도. WAR 원문 미확보.

#### A01 시연 컨텍스트

- 기존 기록 · /usr/share/tomcat/conf/Catalina/localhost/a01-demo.xml
- 근거 · 기존 Web IP 및 WAS 루프백 허용 기록.
- 보관 자료·조치 · 원본 필요. live/host-was.json에서 경로·지문
- 이관 확인 · 신규 Web IP를 반영하고 루프백 제한 확인.

#### Tomcat 설정

- 기존 기록 · /etc/tomcat/ ; /usr/share/tomcat/conf/ ; /etc/tomcat/server.xml
- 근거 · 패키지의 CATALINA_BASE/HOME과 링크 확인 필요.
- 보관 자료·조치 · 호스트 원본 설정 확인
- 이관 확인 · 8080 리스너·서비스 사용자·context/WAR·로그 위치 확인.

#### DB 연결 설정

- 기존 기록 · /etc/tomcat/diaglab-db.properties
- 근거 · Db.java에서 고정 경로 확인.
- 보관 자료·조치 · examples/diaglab-db.properties.example
- 이관 확인 · 실제 소유권·모드는 stat. 권장 예 root:tomcat 0640, tomcat 읽기 가능. 실제 암호는 보호된 경로로 주입.
- 파일 열기 · [diaglab-db.properties.example](examples/diaglab-db.properties.example)

#### 업로드 원본 저장소

- 기존 기록 · /var/lib/tomcat/diaglab/uploads/
- 근거 · 문서 원본 1건 tomcat:tomcat 0600 확인 이력.
- 보관 자료·조치 · 기존 서버의 문서 원본을 별도 보호 이관
- 이관 확인 · 디렉터리 설치 안내 tomcat:tomcat 0750. DB file_path와 원본·레이블 대조.

#### 임시 업로드 디렉터리

- 기존 기록 · /var/lib/tomcat/diaglab/tmp/
- 근거 · 소스 @MultipartConfig 경로·설치 가이드.
- 보관 자료·조치 · 빈 multipart 임시 디렉터리 재준비
- 이관 확인 · tomcat:tomcat 0750은 안내값. 미완료 업로드는 전환 전 종료.

#### 상태 확인 JSP

- 기존 기록 · /var/lib/tomcat/webapps/healthcheck/index.jsp
- 근거 · 과거 Apache 경유 200. 현재 파일·프록시 존속 미확인.
- 보관 자료·조치 · 기존 점검 JSP 경로 기록
- 이관 확인 · 업무 기능과 별개.

#### 백업 디렉터리

- 기존 기록 · /opt/diaglab/backup/ 및 xml-parser.0hLODw/
- 근거 · 이전 소스·배포 클래스 백업 기록.
- 보관 자료·조치 · 원래 버전 복구 근거 위치
- 이관 확인 · 기존 V 버전 재배포 묶음과 평문 자격증명 복구본은 제공 범위 밖.

#### Tomcat 서비스

- 기존 기록 · /usr/lib/systemd/system/tomcat.service
- 근거 · 사용자 제공 WAS 화면에서 systemctl show tomcat.service -p FragmentPath --value 출력으로 확인.
- 보관 자료·조치 · tools/collect-host.py service
- 이관 확인 · 서비스 UID/GID, 추가 설정(DropInPaths)과 JAVA_HOME 현재값 확인.

### 공통 인프라와 DB

#### OS·SSM Agent

- 기존 기록 · RHEL 시스템 관리 경로 / SELinux labels / SSM Agent
- 근거 · 호스트별 현재값 수집 대상.
- 보관 자료·조치 · tools/collect-host.py 및 tools/collect-migration-state.ps1
- 이관 확인 · SELinux Enforcing 유지. 디렉터리·포트 레이블과 OS 방화벽의 실제 적용값 확인.

#### AWS 네트워크·권한

- 기존 기록 · Web·WAS ENI / SG / 서브넷 / AZ / route table / NACL / IAM 프로파일
- 근거 · 기존 IP만 프로젝트 기록으로 확인.
- 보관 자료·조치 · live/ 아래 이름별 JSON (수집된 경우)
- 이관 확인 · 신규 리소스 ID와 SSM target은 별도 매핑. SG 송·수신과 VPC 도달성 확인.

#### DB 연결·계정

- 기존 기록 · 10.0.41.83:3306 / agency_db / WasToDb@10.0.31.203
- 근거 · MySQL 8.4와 기존 계정 Host·TLS 기록.
- 보관 자료·조치 · was/database-audit.sql 및 examples/diaglab-db.properties.example
- 이관 확인 · 신규 WAS IP/Host와 DB SG 반영. 기존 사용자·사업 식별자와 제출 이력 보존.
- 파일 열기 · [database-audit.sql](was/database-audit.sql)

#### DB 업무 데이터

- 기존 기록 · agency_db.users / projects / documents
- 근거 · 업무 계정·사업 배정·문서 메타데이터.
- 보관 자료·조치 · 보호된 DB 내보내기·스냅샷 별도
- 이관 확인 · 본 ZIP은 DB 덤프가 아님. 파일시스템과 같은 쓰기 시점으로 복원.
