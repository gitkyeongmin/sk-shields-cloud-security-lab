# SK쉴더스 Cloud Security Lab

공공기관 문서 관리 시스템을 AWS 3-Tier로 구성한 실습 프로젝트다. Apache가 로그인과 문서 제출 화면을 제공하고, Tomcat이 세션·사업 권한·XML 문서를 처리하며, MySQL이 사용자·사업·제출 이력을 저장한다. 이 저장소는 2026년 11월 28일까지 확보한 자료를 기준으로 기존 배치와 서브넷 이관 절차를 정리했다.

![기존 WEB·WAS·DB 구성](migration/architecture/web-was-db-flow.png)

## 어디서 시작할지

| 할 일 | 문서 |
| --- | --- |
| 새 WEB·WAS 설치 및 연동 | [DNF 설치 → 서블릿 배포 → 포트별 프록시 → 기능 검증](migration/00-web-was-setup.md) |
| 직접 구현·적용한 파일의 서버 경로 확인 | [계층 · 경로 · 파일](migration/01-paths.csv) |
| 로그인, 업로드, 내 문서 목록, 8081·8082 보안 소스 열기 | [기능별 소스](migration/README.md#기능별-소스-찾기) |
| 다른 서브넷으로 전환·원복 | [이관 절차](migration/02-migration.md) |
| 설치 파일의 기존 위치, 권한, 확보한 사본과 미확인 사항 | [근거와 수록 범위](migration/03-coverage.md) |

[이관 ZIP](packages/web-was-subnet-migration-2026-11-27.zip)에는 위 가이드, 기능 파일 경로표, 확보한 소스와 선택 도구가 들어 있다. 기존 8082 WAR는 서버 경로를 확인했으며 바이너리는 별도로 확보해야 한다. [무결성 목록](migration/SHA256SUMS.txt)

## 구축 및 검증 기록

| 단계 | 기록 |
| --- | --- |
| 3-Tier 구축 | 진단 인스턴스와 WEB·WAS·DB의 역할을 분리하고 Apache에서 Tomcat까지 요청을 전달했다. [구성도](migration/architecture/) |
| 11월 18일 | Apache를 거친 로그인·로그아웃과 보호 경로의 응답을 확인했다. 이후 로그인 검증을 업무 DB와 연결했다. [로그인 검증 기록](evidence/login.md) |
| 11월 24~25일 | XML 제출, DB 이력 생성, 본인 문서 목록을 확인했다. 사용자가 다른 계정에서 문서 84번이 보이지 않았다고 보고했다. [업로드](evidence/upload.md) · [목록](evidence/document-list.md) |
| 11월 27일 | WEB 8081·8082 업로드 화면을 대조하고, 8081 소스 교체 보고를 반영해 두 포트의 근거를 구분했다. [포트와 원본 범위](migration/03-coverage.md) |

발표에서 사용할 때는 기존 포트별 응답, 계정별 목록 확인, 로컬 검증을 구분한다. 8081 교체 이후 전체 체인을 통해 업무 정보가 노출되는 장면은 확인 기록이 없다.

[DB 작업 SQL](database/)에는 로그인 전환과 문서 기능 적용 당시의 단계별 스크립트가 있다. 일부는 계정·백업 삭제 또는 원복용이다. 실행 전 각 파일의 적용 조건과 백업 상태를 확인한다.
