# SK쉴더스 Cloud Security Lab

공공기관 문서 관리 시스템을 AWS 3-Tier로 구성한 실습 프로젝트다. Apache가 로그인과 문서 제출 화면을 제공하고, Tomcat이 세션·사업 권한·XML 문서를 처리하며, MySQL이 사용자·사업·제출 이력을 저장한다. 이 저장소는 2026년 11월 27일까지 확보한 자료를 기준으로 기존 배치와 서브넷 이관 절차를 정리했다.

![기존 WEB·WAS·DB 구성](migration/architecture/web-was-db-flow.png)

## 저장소 경로와 기존 EC2 경로

[서버 파일 목록](migration/01-paths.csv)은 **계층 | 경로 | 파일** 세 열로 구성한다. 경로에는 기존 EC2의 디렉터리, 파일에는 서버 파일명을 적었다. GitHub에서 볼 사본과 권한·확인 근거는 [경로별 근거와 이관 메모](migration/03-coverage.md#경로별-근거와-이관-메모)에 있다.

| 대상 | GitHub에서 볼 자료 | EC2 경로 또는 확인 범위 |
| --- | --- | --- |
| WEB 8081 업로드 화면 | [HTTP 응답으로 저장한 HTML](migration/web/responses/8081/upload.html) | 기존 WEB 파일은 사용자 기록상 `/var/www/html/upload.html` |
| WAS 8081 업로드 소스 | [소스 교체 기록과 식별값](migration/03-coverage.md) | 사용자가 WAS에서 수정한 파일은 `/opt/diaglab/src/lab/UploadServlet.java`. PC의 `V_UploadServlet.java`를 이 앱에 반영했다고 보고했다. |
| WAS 8081 배포 클래스 | [경로표](migration/01-paths.csv) | 프로젝트 기록에 나온 경로는 `/usr/share/tomcat/webapps/app/WEB-INF/classes/lab/UploadServlet.class`. `/var/lib/tomcat/webapps/` 표기도 있다. 두 경로의 링크 관계와 교체 후 로드된 클래스는 미확인이다. |
| WEB 8082 업로드 화면 | [HTTP 응답으로 저장한 HTML](migration/web/responses/8082/upload.html) | 확인된 요청 URL 경로는 `/a01-upload/upload.html`. 실제 HTML 파일의 절대경로는 미확인이다. |
| WAS 8082 업로드·내부 조회 | [UploadServlet.java 및 InternalProjectServlet.java](migration/was/a01-upload/src/lab/) | Tomcat 컨텍스트는 `/a01-upload`. 이 두 Java 소스의 기존 서버 절대경로는 미확인이다. |
| WAS 공통 코드 | [DB·로그인·비밀번호·문서 목록 소스](migration/was/shared/src/lab/) | 경로표에 `/opt/diaglab/src/lab/`로 기록됐다. `shared`는 저장소에서 공통 사본을 모은 이름이다. |

8081과 8082에 같은 이름의 `UploadServlet.java`가 등장한다. 이관 ZIP에 들어 있는 구현은 8082 보안 버전이다. 8081의 기존 상태를 확인할 때는 소스 교체 기록을 참조한다.

## 포트별 코드

| WEB 진입 | WAS 처리 | 파일과 확인 근거 |
| --- | --- | --- |
| 80 | Tomcat 8080의 기본 업무 경로 | 로그인·로그아웃과 상태 확인을 검증한 기록이 있다. [WEB 라우팅](migration/web/routing.md) |
| 8081 | Tomcat 8080의 `/app` | [저장한 WEB 화면](migration/web/responses/8081/upload.html). 사용자가 V 업로드 소스 교체를 보고했다. 소스 식별값은 [수록 범위](migration/03-coverage.md)에 있고, 교체 뒤 로드된 클래스와 실행 결과는 미확인이다. |
| 8082 | Tomcat 8080의 `/a01-upload` | [저장한 WEB 화면](migration/web/responses/8082/upload.html) · [보안 업로드 서블릿](migration/was/a01-upload/src/lab/UploadServlet.java) · [내부 사업 조회 서블릿](migration/was/a01-upload/src/lab/InternalProjectServlet.java) |
| 8082의 `/a01-demo/` | 별도 앱 | 가상 데이터로 인가 차이를 비교하던 앱이다. 기존 WAR와 소스는 미확보다. |

두 포트에서 저장한 업로드 HTML은 경로 접두사에 해당하는 다섯 줄이 다르다. 로그인·DB 연결·비밀번호 처리·문서 목록의 [공통 WAS 코드](migration/was/shared/src/lab)는 프로젝트에 보관한 버전이다. 미리보기는 [로컬 준비본](migration/was/optional/preview/PreviewServlet.java)이며 배포 여부는 현장에서 확인해야 한다.

## 서브넷 이관

1. [서버 파일 목록](migration/01-paths.csv)에서 계층·포트로 파일의 기존 디렉터리를 찾는다. 소유권이나 원본을 확인할 때는 [근거 문서](migration/03-coverage.md)를 참조한다.
2. [수집 도구 사용법](migration/tools/README.md)에 따라 기존 WEB과 WAS의 Apache·Tomcat·네트워크 정보를 수집하고 [미확보 원본](migration/03-coverage.md)과 대조한다.
3. [이관 절차](migration/02-migration.md)에 따라 대상 서브넷과 주소, Apache의 WAS 연결, JDBC 설정, 문서 파일·DB 이력의 일치 여부를 확인한다.
4. 검증 후 트래픽을 전환한다. 8082의 기존 WAR를 확보하지 못해 재빌드할 경우 [빌드 문서](migration/was/BUILD.md)를 따른다.

[이관 ZIP](packages/web-was-subnet-migration-2026-11-27.zip)과 [압축을 푼 파일](migration/)을 함께 제공한다. 원본 파일별 해시는 [SHA256 목록](migration/SHA256SUMS.txt)에 있다. ZIP 작성 시점에 SSM 실측 결과와 최신 WAR, 활성 Apache 설정 전체는 확보되지 않았다.

## 구축 및 검증 기록

| 단계 | 기록 |
| --- | --- |
| 3-Tier 구축 | 진단 인스턴스와 WEB·WAS·DB의 역할을 분리하고 Apache에서 Tomcat까지 요청을 전달했다. [구성도](migration/architecture/) |
| 11월 18일 | Apache를 거친 로그인·로그아웃과 보호 경로의 응답을 확인했다. 이후 로그인 검증을 업무 DB와 연결했다. [로그인 검증 기록](evidence/login.md) |
| 11월 24~25일 | XML 제출, DB 이력 생성, 본인 문서 목록을 확인했다. 사용자가 다른 계정에서 문서 84번이 보이지 않았다고 보고했다. [업로드](evidence/upload.md) · [목록](evidence/document-list.md) |
| 11월 27일 | WEB 8081·8082 업로드 화면을 대조하고, 8081 소스 교체 보고를 반영해 두 포트의 근거를 구분했다. [포트와 원본 범위](migration/03-coverage.md) |

발표에서 사용할 때는 기존 포트별 응답, 계정별 목록 확인, 로컬 검증을 구분한다. 8081 교체 이후 전체 체인을 통해 업무 정보가 노출되는 장면은 확인 기록이 없다.

[DB 작업 SQL](database/)에는 로그인 전환과 문서 기능 적용 당시의 단계별 스크립트가 있다. 일부는 계정·백업 삭제 또는 원복용이다. 실행 전 각 파일의 적용 조건과 백업 상태를 확인한다.
