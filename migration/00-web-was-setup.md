# WEB–WAS 설치와 연동

새 서브넷의 RHEL 9 계열 WEB과 WAS를 처음부터 구성하는 순서다. 예시는 기존 프로젝트의 Apache 2.4, Tomcat 9, Java 17, MySQL 조합을 기준으로 한다. 실제로 만든 파일의 기존 위치는 [기능 파일 경로표](01-paths.csv)에 있다. 주소와 가상 호스트 예시는 새 환경에 적용할 설정이며 기존 설정 파일 전문은 [근거 기록](03-coverage.md)에서 확보 여부를 확인한다.

## 1. 어느 서버에 무엇을 설치할지 정한다

| 서버 | 직접 설치할 것 | 프로젝트에서 준비할 것 | 통신 |
| --- | --- | --- | --- |
| WEB | Apache HTTP Server | 포트별 업로드·목록 HTML, 셸 로그인 도구를 사용하는 경우 해당 스크립트 | 진단 환경 → WEB의 80·8081·8082, WEB → WAS의 8080 |
| WAS | Tomcat 9, OpenJDK 17 | 애플리케이션 WAR, MySQL Connector/J, DB 연결 설정, 문서 저장 디렉터리 | WEB에서 오는 8080, WAS → DB의 3306 |
| DB | 기존 MySQL을 유지하면 신규 설치 생략 | 기존 업무 DB, 신규 WAS에서 접속할 앱 계정과 권한 | WAS에서 오는 3306 |

새 WEB·WAS의 사설 IP 또는 DNS, DB 주소, 각 보안 그룹을 먼저 기록한다. WAS 8080의 인바운드 소스는 WEB 보안 그룹, DB 3306의 소스는 WAS 보안 그룹으로 지정한다. WEB의 진단용 포트는 사용할 진단 경로에서만 허용한다. SSM 포트포워딩을 사용하면 목적지 인스턴스와 포트가 새 WEB인지 확인한다. 주소·라우팅과 DB 전환의 상세 사항은 [서브넷 이관 절차](02-migration.md)에 있다.

## 2. WEB에서 Apache를 설치한다

```bash
cat /etc/redhat-release
sudo dnf install httpd
rpm -qc httpd
systemctl show httpd -p FragmentPath --value
sudo httpd -M | grep -E 'proxy_module|proxy_http_module'
```

`httpd.conf`와 `httpd.service`는 패키지 설치로 생긴다. 기존 WEB에서 확인한 서비스 파일은 `/usr/lib/systemd/system/httpd.service`였다. 새 서버에서는 위 명령으로 실제 위치를 확인한다. `/etc/httpd/conf/httpd.conf`의 `IncludeOptional conf.d/*.conf`와 이미 선언된 `Listen`을 확인하고, 프로젝트의 포트·경로 설정은 5단계에서 `/etc/httpd/conf.d/`에 작성한다.

| WEB에서 준비할 파일 | 기준 |
| --- | --- |
| `/var/www/html/{upload,documents}.html` | 8081 화면. 업로드는 [8081 응답 사본](web/responses/8081/upload.html), 목록은 [프로젝트 사본](web/project/documents.html)과 기존 서버 원본을 대조한다. |
| `/var/www/html/a01-upload/{upload,documents}.html` | 8082 화면. [8082 업로드 사본](web/responses/8082/upload.html)은 `/a01-upload/`를 호출한다. 8082의 `documents.html`은 기존 WEB의 이 디렉터리에서 확보한다. ZIP의 루트 경로용 목록 화면은 `/documents`를 호출한다. |
| `/usr/local/bin/web_login`, `web_logout` | WEB 셸에서 로그인할 때 쓰는 [프로젝트 스크립트](web/bin/). 실행 권한을 부여한다. 두 도구가 호출하는 기본 포트 80도 5단계에서 연결한다. |

새 디렉터리는 `sudo install -d -m 0755 /var/www/html/a01-upload`로 만든다. 정적 HTML은 Apache가 읽을 수 있게 배치하고 `sudo restorecon -Rv /var/www/html`로 기본 SELinux 레이블을 적용한다. 브라우저에서 HTML이 열리는 것과 로그인·업로드 요청이 WAS에 도착하는 것은 각각 확인한다.

## 3. WAS에서 Java와 Tomcat을 설치한다

```bash
cat /etc/redhat-release
dnf repolist
dnf info tomcat java-17-openjdk-devel tomcat-servlet-4.0-api
```

목록에 Tomcat **9.x**와 Java 17 패키지가 보이면 설치한다. 프로젝트 서블릿의 API는 `javax.servlet`이다. 패키지가 검색되지 않으면 기존 호스트와 새 호스트의 OS 릴리스 및 활성 AppStream 저장소를 대조한 뒤 진행한다.

```bash
sudo dnf install java-17-openjdk-devel tomcat tomcat-servlet-4.0-api
rpm -q tomcat java-17-openjdk-devel tomcat-servlet-4.0-api
java -version
javac -version
rpm -ql tomcat-servlet-4.0-api | grep '\.jar$'
systemctl show tomcat -p FragmentPath -p DropInPaths -p User -p Group
systemctl cat tomcat
```

기존 WAS의 서비스 유닛은 `/usr/lib/systemd/system/tomcat.service`였다. 새 WAS에서는 설치된 유닛을 사용한다. JVM이나 기동 옵션을 조정할 때는 `systemctl cat tomcat`에 표시된 환경 파일을 확인한다. 서비스 자체에 재정의가 필요한 경우 `sudo systemctl edit tomcat`으로 필요한 항목만 추가한다. `java -version`은 셸의 Java이므로 기동 후 Tomcat 로그에서도 JVM 버전을 확인한다.

`/etc/tomcat/server.xml`에서 HTTP Connector의 `port`와 `address`, Host의 `appBase`를 확인한다. WEB이 새 WAS의 사설 주소로 TCP 8080에 접속할 수 있어야 한다. `appBase`가 상대 경로이면 서비스의 `CATALINA_BASE`를 기준으로 해석한다. 기존 환경의 두 경로가 새 호스트에서 어떻게 연결되는지도 확인한다.

```bash
sudo grep -nE '<Connector|<Host|appBase=' /etc/tomcat/server.xml
readlink -f /var/lib/tomcat/webapps
readlink -f /usr/share/tomcat/webapps
```

## 4. WAS에 DB 설정과 앱을 준비한다

1. **DB 연결 파일.** 코드가 읽는 경로는 `/etc/tomcat/diaglab-db.properties`다. [속성 파일 견본](examples/diaglab-db.properties.example)의 `url`, `user`, `password`를 새 환경에 맞게 설정한다. URL 예시는 `jdbc:mysql://db.example.invalid:3306/agency_db?sslMode=REQUIRED`다. 실제 DB DNS로 바꾸고 실제 비밀번호는 서버에서 보호된 방식으로 입력한다. 소유자·그룹을 예컨대 `root:tomcat`, 권한을 `0640`으로 두고 실제 서비스 사용자에게 읽기 권한이 있는지 확인한다. DB 쪽에서도 신규 WAS 출발지의 계정 host와 기존 업무 권한을 맞춘다.
2. **업로드 저장소.** 프로젝트 코드는 `/var/lib/tomcat/diaglab/uploads`에 문서 원본을 저장하고 `/var/lib/tomcat/diaglab/tmp`를 multipart 임시 경로로 쓴다. 새 빈 서버에서 서비스 계정·그룹이 `tomcat`임을 확인한 경우 아래처럼 준비한다. 기존 업로드 문서는 DB의 문서 이력과 같은 시점으로 복원한다.
3. **8082 앱.** 기존 WAS에서 확인한 파일은 `/var/lib/tomcat/webapps/a01-upload.war`다. 이관 ZIP에는 이 WAR의 바이너리가 없다. 기존 앱을 옮길 때는 활성 Host의 `appBase`와 개별 Context의 `docBase`를 확인하고, 확보한 배포본의 SHA-256을 전송 전후에 대조한다. 새 WAS의 실제 appBase에 `a01-upload.war`라는 이름으로 배치하면 기본 컨텍스트는 `/a01-upload`다. 소스로 재빌드할 경우 [8082 빌드 안내](was/BUILD.md)를 따른다. MySQL Connector/J가 WAR의 `WEB-INF/lib` 또는 기존 구성에서 사용한 Tomcat 공용 라이브러리 경로에 있는지도 확인한다.
4. **8081 앱.** 동일한 WAS의 별도 컨텍스트 `/app`을 사용한다. 8082의 WAR 하나를 배치해도 `/app`이 자동 생성되지는 않는다. 새 환경에서는 로그인·목록과 보안 검사를 포함한 별도 검증본을 `app.war` 또는 `app/`으로 준비한 뒤 연결한다. 기존 8081은 사용자가 업로드 소스 교체를 보고했고, 교체 후 동작은 미확인이다. 8082 보안 결과를 기존 8081 실적으로 옮겨 적지 않는다.

```bash
sudo install -d -m 0750 -o tomcat -g tomcat /var/lib/tomcat/diaglab/{uploads,tmp}
sudo restorecon -Rv /var/lib/tomcat/diaglab
```

새 WAS에서 배포 전 아래 값을 확인한다. 예를 들어 실제 appBase가 `/var/lib/tomcat/webapps`이고 기존 WAS에서 가져온 8082 WAR가 작업 디렉터리에 있다면 다음 순서로 배치한다. 기존 앱이 이미 있는 서버는 [전환·원복 절차](02-migration.md)를 먼저 따른다.

```bash
sudo -u tomcat test -r /etc/tomcat/diaglab-db.properties
sha256sum ./a01-upload.war
sudo install -o root -g tomcat -m 0640 ./a01-upload.war /var/lib/tomcat/webapps/a01-upload.war
sudo restorecon -v /var/lib/tomcat/webapps/a01-upload.war
sudo sha256sum /var/lib/tomcat/webapps/a01-upload.war
```

두 해시와 기존 WAS의 해시가 같은지 확인하고 Tomcat을 기동한다.

```bash
sudo systemctl enable --now tomcat
sudo systemctl status tomcat --no-pager
sudo ss -lntp | grep ':8080 '
curl -i http://127.0.0.1:8080/a01-upload/login
```

마지막 명령의 기대 응답은 쿠키가 없을 때 `401 LOGIN_REQUIRED`다. 이는 서블릿까지 요청이 도달했다는 뜻이다. DB 연결까지 확인하려면 6단계에서 실제 시험 계정으로 로그인한다.

## 5. WEB에 포트별 가상 호스트와 프록시를 작성한다

| WEB 진입 | Apache가 직접 읽는 화면 | WAS 8080으로 보낼 요청 | 설정 파일 |
| --- | --- | --- | --- |
| 80 | 기존 기본 사이트 | 셸 도구의 `/login`, `/logout` → `/app/login`, `/app/logout` | `/etc/httpd/conf.d/reverse-proxy.conf` |
| 8081 | `/upload.html`, `/documents.html` | `/login`, `/logout`, `/upload`, `/documents` → `/app/` 아래 같은 이름 | `/etc/httpd/conf.d/xml-secure-8081.conf` |
| 8082 | `/a01-upload/upload.html`, `/a01-upload/documents.html` | `/a01-upload/` 아래 로그인·로그아웃·제출·목록 API → WAS의 같은 경로 | `/etc/httpd/conf.d/a01-demo-8082.conf` |

아래는 새 환경의 업무 기능을 연결하는 **설정 예시**다. `was.example.invalid`를 신규 WAS 사설 DNS 또는 IP로 치환한다. 포트 80은 기본 설정의 `Listen 80`을 사용한다. `Listen 8081`과 `Listen 8082`도 전체 활성 설정에서 각각 한 번만 선언한다. 기존 서비스의 80번 진단 경로, 선택 기능인 미리보기와 별도 `/a01-demo`의 원래 기록은 [라우팅 자료](web/routing.md)와 [근거 문서](03-coverage.md)에 있다.

**WEB · reverse-proxy.conf**

```apache
<VirtualHost *:80>
    DocumentRoot "/var/www/html"
    ProxyRequests Off
    ProxyPassMatch "^/(login|logout)$" "http://was.example.invalid:8080/app/$1"
    ProxyPassReverse "/" "http://was.example.invalid:8080/app/"
    ProxyPassReverseCookiePath "/app" "/"
</VirtualHost>
```

**WEB · xml-secure-8081.conf**

```apache
Listen 8081
<VirtualHost *:8081>
    DocumentRoot "/var/www/html"
    ProxyRequests Off
    ProxyPassMatch "^/(login|logout|upload|documents)$" "http://was.example.invalid:8080/app/$1"
    ProxyPassReverse "/" "http://was.example.invalid:8080/app/"
    ProxyPassReverseCookiePath "/app" "/"
</VirtualHost>
```

**WEB · a01-demo-8082.conf**

```apache
Listen 8082
<VirtualHost *:8082>
    DocumentRoot "/var/www/html"
    ProxyRequests Off
    ProxyPassMatch "^/a01-upload/(login|logout|upload|documents)$" "http://was.example.invalid:8080/a01-upload/$1"
    ProxyPassReverse "/a01-upload/" "http://was.example.invalid:8080/a01-upload/"
    <LocationMatch "^/a01-upload/internal(?:/|$)">
        Require all denied
    </LocationMatch>
</VirtualHost>
```

`documents.html`은 Apache가 전송하는 파일이고, `/documents`는 로그인한 사용자의 문서 목록을 반환하는 서블릿이다. 그래서 위 규칙은 API 이름 끝에서 일치하도록 작성했다. 80·8081은 브라우저가 보는 경로가 WAS의 `/app`과 달라 세션 쿠키 경로를 `/`로 조정한다. 8082는 양쪽 경로가 같다. 같은 호스트로 두 포트를 비교할 때는 포트별로 별도 브라우저 프로필을 사용하면 세션 쿠키가 섞이는 일을 피할 수 있다.

**접근 정책과 설정 적용.** WEB에서 `getenforce`, `getsebool httpd_can_network_relay httpd_can_network_connect`, `sudo semanage port -l`로 현재 정책을 확인한다. `semanage`가 없으면 `sudo dnf install policycoreutils-python-utils`로 설치한다. 8081·8082 중 Apache가 바인딩할 포트에 필요한 레이블이 없고 기존 할당과 충돌하지 않는 경우에만 `sudo semanage port -a -t http_port_t -p tcp 8081`처럼 해당 포트를 추가한다. 이미 다른 타입에 할당된 포트는 그 타입의 용도를 먼저 확인한다. 프록시 연결이 거부되면 `sudo ausearch -m AVC -ts recent`와 기존 호스트의 릴레이 허용값을 대조한다. 기존처럼 릴레이 정책이 필요한 WEB에서는 `sudo setsebool -P httpd_can_network_relay on`을 적용하고 다시 점검한다. firewalld 사용 시에는 `sudo firewall-cmd --get-active-zones`로 적용할 zone을 확인하고 진단 출발지와 업무 포트, WAS 쪽에서는 WEB 출발지와 8080을 허용한다.

```bash
sudo httpd -t
sudo httpd -S
```

`Syntax OK`와 의도한 포트별 설정 파일이 표시되면 새 WEB에서는 `sudo systemctl enable --now httpd`를 실행한다. 이미 기동 중이면 `sudo systemctl reload httpd`로 변경 사항을 적용한다. `sudo ss -lntp`에서 Apache는 WEB의 80·8081·8082, Tomcat은 WAS의 8080을 듣는지 각각 확인한다.

## 6. 로그인 → 업로드 → 목록 순서로 검증한다

| 확인 위치 | 동작 | 기대 결과 |
| --- | --- | --- |
| WEB 셸 | 새 WAS의 `http://WAS주소:8080/a01-upload/login`에 쿠키 없이 GET, 이어서 `curl -i http://127.0.0.1:8082/a01-upload/login` | 양쪽 모두 `401 LOGIN_REQUIRED`. 직접 요청만 성공하면 Apache 가상 호스트·프록시·SELinux를 확인한다. |
| WEB 80 | 앱 배포 후 `web_login`과 `web_logout` 실행 | 시험 계정 로그인 성공, 로그아웃 후 보호 경로에서 401 |
| WEB 8081 | 별도 검증본 배포 후 `/upload.html`에서 로그인, 정상 문서 제출, `/documents.html` 열기 | 요청이 `/app`으로 도착하고 로그인 상태가 유지된다. 신규 배포본 기준으로 각각 결과를 기록한다. |
| WEB 8082 | `/a01-upload/upload.html`에서 로그인하고 배정된 사업에 [정상 XML](examples/report-normal.xml) 제출 | `201 UPLOAD_OK`와 새 문서 번호. `/a01-upload/documents.html`에서 제출자에게 보이고 다른 계정의 목록에는 보이지 않는다. |
| 8082 보안 | 같은 계정으로 [DOCTYPE 정책 확인용 XML](examples/doctype-policy.xml) 제출. 별도로 미배정 사업에 정상 문서 제출 | 각각 `400 INVALID_XML`, `403 PROJECT_FORBIDDEN`. 거부한 요청으로 문서나 DB 행이 추가되지 않는다. |
| 8082 내부 조회 | WEB을 통해 `/a01-upload/internal/project`에 접근 | 위 가상 호스트 예시에서는 Apache가 403을 반환한다. 기존 내부 조회 서블릿의 루프백·세션·사업 권한 검사는 WAS 쪽에 있다. |

화면만 200이면 정적 파일 경로까지 확인한 것이다. 로그인 후 세션이 풀리면 브라우저에서 응답의 `Set-Cookie` 경로와 다음 요청에 쿠키가 실리는지 확인한다. 404면 가상 호스트·컨텍스트 이름·서블릿 경로를, 502·503이면 WEB에서 WAS 8080 도달성과 두 서비스 로그를 차례로 본다. 서블릿 본문이 `DATABASE_UNAVAILABLE`이면 JDBC 설정, Connector/J, DB의 접속 허용 범위를 확인한다. 로그는 각 호스트에서 `sudo journalctl -u httpd -n 50` 또는 `sudo journalctl -u tomcat -n 50`로 조회한다.

공식 문서 · [RHEL 9 Apache 설치](https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/9/html/deploying_web_servers_and_reverse_proxies/setting-apache-http-server_deploying-web-servers-and-reverse-proxies) · [RHEL 9 패키지 목록](https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/9/pdf/package_manifest/Red_Hat_Enterprise_Linux-9-Package_manifest-en-US.pdf) · [Apache 프록시와 쿠키 경로](https://httpd.apache.org/docs/2.4/mod/mod_proxy.html) · [Tomcat 9 애플리케이션 배포](https://tomcat.apache.org/tomcat-9.0-doc/deployer-howto.html)
