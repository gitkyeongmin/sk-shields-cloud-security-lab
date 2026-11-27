# 서브넷 이관 · 적용 순서와 검증

## 1. 기존과 신규 주소 대응

| 항목 | 기존 기록 | 신규 환경에서 입력·비교할 값 |
| --- | --- | --- |
| Web EC2 | diaglab-ec2-web-s1 / 10.0.21.98 | 신규 Web 사설 IP 또는 사설 DNS, 서브넷·SG ID, SSM 대상 인스턴스 ID |
| WAS EC2 | diaglab-ec2-was-s1 / 10.0.31.203:8080 | 신규 WAS 사설 IP 또는 사설 DNS, 서브넷·SG ID, Tomcat 리스너 |
| DB | 10.0.41.83:3306 / MySQL 8.4 / agency_db | DB가 기존에 남으면 기존 주소 또는 DNS 유지. DB까지 이전하는 경우 새 주소와 인증서 이름 확인 |
| 환경 | 서울 리전 ap-northeast-2. /24는 설계 기준 | 실제 subnet CIDR, VPC ID, 라우팅 테이블·NACL·SG·ENI·AZ는 원래 계정과 신규 계정 정보로 대조 |
| 관리 | Session Manager / PC 포트포워딩 | 새 인스턴스 프로파일, SSM Agent 온라인, 관리 서비스로 HTTPS 연결 경로. 기존 PC의 SSM target을 새 Web ID로 변경 |

원래 진단 → Web 80, Web SG → WAS SG TCP 8080, WAS SG → DB SG TCP 3306을 역할별로 설계했다. 시연용 8081·8082는 진단 SG 송신과 Web SG 수신을 허용한 기록이 있다. 서로 다른 VPC로 옮기면 사설 주소 도달성과 SG 참조 가능 조건을 다시 확인한다. SG 식별자, 연결된 라우팅 테이블, NACL의 양방향 반환 트래픽, 중간 방화벽을 실제 값으로 대조한다. DB의 새 인바운드 소스는 WAS 역할이다.

## 2. Web과 WAS 준비

1. 기존 호스트에서 도구를 실행하여 활성 가상 호스트, 실제 앱 기준 디렉터리, 서비스 사용자, 패키지·JAR 버전, SELinux와 파일 모드를 확보한다. Apache 2.4 / Tomcat 9 / Java 17 / javax.servlet(Servlet 4) / MySQL Connector/J가 기존 조합이다. JAR 제안 버전보다 기존 WEB-INF/lib 또는 Tomcat 공용 lib의 실제 버전·해시를 우선한다.
2. 기존 Apache 80, 8081, 8082 가상 호스트를 각각 읽어 Listen, DocumentRoot/Alias, 정확한 공개 URL 매핑, 쿠키 경로, 로그 위치를 기록한다. 원본을 복사할 때 기존 WAS IP를 새 WAS 주소로 바꾼다. /app 내부 경로를 통째로 공개하지 않는다. 8082의 내부 사업 조회는 WAS 안에서만 접근하는 경로다. a01-demo.xml에 이전 Web 사설 IP가 있으면 허용 범위를 신규 Web IP와 루프백에 맞춘다.
3. 8082 보안 앱 소스는 was/a01-upload 및 was/shared에 있다. 프로젝트의 javax.servlet API를 컴파일 시 사용하고 JDBC 드라이버는 실제 앱 class loader가 읽는 위치에 준비한다. 빌드할 경우 중첩 클래스도 함께 포함한다. 설정 파일과 인증서는 기존 비밀 저장 경로를 통해 주입한다. 동일 컨텍스트를 동시에 가리키는 WAR, 전개 디렉터리, Context docBase가 있는지 확인한다. 기존 WAR와 이 ZIP 소스의 바이너리 일치 검증은 별도다.
4. 8081을 계속 서비스하는 **보안 적용안**은 기존 /app 공개 URL을 유지하면서 저장 전 XML 검증과 사업별 제출 인가를 적용하는 것이다. 8082의 보안 업로드 및 공통 로그인·목록 소스를 기준으로 별도 빌드·검증한다. 이전 8081과 제출 권한 조건이 달라지므로 테스트 계정에 배정된 사업으로 검증한다. 승인된 새 앱이 준비될 때까지 8081을 진단용 신규 경로에 공개하지 않는다.
5. 8081과 8082의 업로드 화면 링크·fetch 경로는 5곳에서 다르다. 8081은 /login, /upload, /logout, /documents.html을 쓰고 8082는 /a01-upload/ 접두사를 쓴다. 8082의 문서 목록 화면도 같은 컨텍스트의 실제 정적 파일 또는 앱 자원을 확인한다. web/project/documents.html은 루트 경로를 호출하는 프로젝트 사본이다. 이를 8082에 그대로 배치하면 다른 컨텍스트로 요청할 수 있다.
6. WAS의 원본 저장 및 multipart 임시 경로는 Java 소스의 절대경로와 맞춰 둔다. 소유자·모드·SELinux 레이블은 기존 호스트의 stat 및 ls -Z 결과로 확인한다. Apache에서 필요한 백엔드 연결과 포트 정책은 기존 허용 범위 및 정책을 확인한 뒤 적용한다. 기존 점검 JSP나 임시 프록시가 현재 남아 있는지는 별도 확인한다.

## 3. DB·문서 원본·인증 정보

- Db.java는 /etc/tomcat/diaglab-db.properties의 url, user, password를 읽는다. url에는 명시적인 TLS 모드가 필요하다. 기존 기록의 REQUIRE SSL과 JDBC sslMode=REQUIRED는 암호화 연결을 요구한다. VERIFY_IDENTITY를 사용하려면 서버 인증서와 호스트 이름, 신뢰 체인을 함께 준비한다.
- 기존 DB 앱 계정은 WasToDb@10.0.31.203이었다. DB 원본을 유지해도 신규 WAS의 출발지 주소가 바뀌면 MySQL 계정의 host와 DB 보안그룹을 함께 맞춘다. 권한은 users 조회, projects 조회, documents 조회·등록과 확인된 UPDATE(status) 범위를 기존 SHOW GRANTS와 대조한다. 앱 계정에는 스키마 관리 권한이 필요하지 않다.
- users / projects / documents의 식별자, 사업 배정 관계, 문서 소유자·제출 시각·status·file_path가 보존되어야 한다. 기존 계정 85개의 비밀번호 해시 전환은 과거에 완료됐다. 현재 계정 수는 다시 측정한다. 새 서브넷 이동 중 기존 해시에 평문 마이그레이션 CLI를 재실행하거나 초기 자료를 덮어쓰지 않는다.
- XML 원본은 WAS의 /var/lib/tomcat/diaglab/uploads/에 있고 DB에는 경로가 들어 있다. 전환 직전 쓰기를 일시 정지하고 DB 백업 시점과 파일 스냅샷 시점을 맞춘다. 기존 권한·소유자·레이블과 같은 절대경로로 복원하고 총 건수·총 바이트, 문서별 저장 경로 유효성 및 샘플 해시를 근거로 대조한다. DB를 옮기지 않는 경우에도 새 WAS가 동일 원본을 읽는지 확인한다.
- 업무 데이터는 소유 팀이 통제하는 암호화된 저장소 및 전송 경로로 이전한다. 기존 평문 백업, 셸 히스토리, 세션 쿠키, 실제 비밀번호는 복사 대상에서 제외한다. 애플리케이션을 다시 시작한 뒤 사용자는 새 세션으로 로그인한다.

## 4. 운영 전 확인표

| 위치 | 확인 동작 | 통과 기준 |
| --- | --- | --- |
| Web/WAS | httpd -t, httpd -S, 서비스·리스너·백엔드 연결 확인 | 의도한 가상 호스트가 각 포트를 처리하고 새 WAS 응답이 돌아옴 |
| Web → WAS → DB | 업무 계정 로그인 → 세션 확인 → 로그아웃 후 조회 | 로그인 200, 세션 200, 로그아웃 뒤 401. DB TLS 협상 별도 확인 |
| 8082 업로드 | 배정된 사업에서 정상 XML 제출 | UPLOAD_OK와 새 문서 번호, WAS 원본과 DB 이력 확인 |
| 8082 보안 파서 | 외부 주소 없는 DOCTYPE 비교 XML 제출 | 400 INVALID_XML. 해당 건의 파일·DB 레코드가 생기지 않음 |
| 8082 제출 인가 | 미배정 사업으로 정상 문서 제출 | 403 PROJECT_FORBIDDEN, 저장되지 않음 |
| 목록 | 제출자/다른 사용자로 각각 확인 | 제출자만 해당 문서를 볼 수 있음. 이전 문서 84가 보존된 경우 그 파일을 표본으로 사용 |
| 내부 사업 조회 | WAS 로컬에서 비로그인·배정·미배정 조회 | 기존 검증 기준 순서대로 401·200·403. Web 공개 경로에서 내부 정보 반환 없음 |
| 8081 보안 대체본 | 정상 업로드·보안 XML 거부·사업 인가 확인 | 해당 대체본에 대해 새로 얻은 결과를 기록. 이전 V 버전에 대한 과거 측정값으로 간주하지 않음 |
| 선택 기능 | 미리보기, 별도 /a01-demo | 실제 배포한 경우에만 확인. 미리보기 후 DB 상태 갱신과 원본 접근 확인 |

## 5. 전환과 원복

저트래픽 시간에 기존 등록·업로드를 동결 → 최종 DB 및 원본 파일의 일관성 확인 → 새 Web 대상을 진단 경로에서 먼저 검증 → 업무 트래픽의 DNS·프록시 대상 또는 SSM target 변경 순서로 진행한다. 새 인스턴스에서 데이터 쓰기를 허용하기 전에는 기존 경로로 되돌릴 수 있다. 신규 쓰기 발생 후에는 먼저 양쪽의 쓰기를 정지하고 변경된 문서 원본과 DB 행을 대조·반영한 뒤 복귀한다. 기존 자원과 백업의 삭제는 이관과 별도의 승인·작업이다.

근거 문서: [프로젝트 기록](https://app.notion.com/p/412b2e9fb23b81348708e6734f25375f) · [AWS SG 규칙](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/security-group-rules-reference.html) · [SSM 네트워크 요구사항](https://docs.aws.amazon.com/systems-manager/latest/userguide/setup-create-vpc.html) · [MySQL 계정 host](https://dev.mysql.com/doc/refman/8.4/en/account-names.html) · [Apache mod_proxy](https://httpd.apache.org/docs/2.4/mod/mod_proxy.html)

