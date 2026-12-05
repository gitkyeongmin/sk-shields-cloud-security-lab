# SK쉴더스 Cloud Security Lab

공공기관 문서 관리 시스템을 AWS 3-Tier(Apache WEB → Tomcat9/JDK17 WAS → MySQL 8.4 DB)로 구성한 보안 실습 프로젝트다.
핵심 교육 목표는 **XXE → SSRF → A01(Broken Access Control)** 취약점 체인의 재현(포트 8081, `/a01-vuln`)과
동일 기능의 보안 코딩 버전(포트 8082, `/a01-upload`) 대조다.

이 저장소는 **신규 AWS 환경으로 lab 전체를 1-커맨드로 재구축**하기 위한 설치 자동화 세트만 담고 있다.

## 빠른 시작 (AWS CloudShell 또는 MFA 충족 제어노드)

대상 EC2 3대는 Name 태그 `diaglab-ec2-db-s1 / -was-s1 / -web-s1` 로 식별된다.

```bash
git clone https://github.com/gitkyeongmin/sk-shields-cloud-security-lab.git sk && cd sk
# 비밀번호는 환경변수로 주입(화면에만 출력, git/S3 로 가지 않음). 미지정 시 임의 생성.
DB_ROOT_PASSWORD='<강한값>' APP_DB_PASSWORD='<강한값>' \
  bash scripts/orchestrate-new-env.sh 2>&1 | tee /tmp/orch.log
```

오케스트레이터가 하는 일: 인스턴스 발견 → 기동 + SSM Online 대기 → `.env` 생성 → base64 로 SSM 직접 주입(**S3 미사용**)
→ 역할별 sparse-checkout + 설치(db → was → web) → 계층/E2E 검증(XXE→SSRF→A01 + DB 교차검증)까지 자동 수행.

제약: 보안설정(SG/IAM/NACL/IMDS) 변경 없음, 대상은 db/was/web 3대뿐, 비밀값은 제어노드와 인스턴스 `/tmp` 에만 존재.

## 구성

| 경로 | 내용 |
| --- | --- |
| `scripts/orchestrate-new-env.sh` | 3계층 발견·설치·검증 1-커맨드 오케스트레이터 |
| `scripts/common.sh` | `.env` 로드, envsubst 렌더, 의존성 선검사 공용 함수 |
| `scripts/db/install-db.sh` | MySQL 8.4 + `agency_db` + 앱계정(최소권한/SSL) + 스키마/시드 적재 |
| `scripts/was/install-was.sh` | JDK17 + Tomcat9 + Connector/J, WAR 빌드·배포 |
| `scripts/web/install-web.sh` | Apache 리버스 프록시(:80/:8081/:8082) + 정적 UI |
| `scripts/verify/verify-tiers.sh` | 계층별 점검 스크립트 |
| `scripts/*/templates/` | 각 계층 설정 템플릿(envsubst) |
| `database/schema.sql`, `database/seed.sql` | `agency_db` DDL + 최소 시드 |
| `migration/was/` | WAS 서블릿 소스 (8081 취약 / a01-upload 보안 / shared) |
| `migration/tools/build-808{1,2}.sh` | 취약/보안 WAR 빌드 스크립트(javac/jar, maven 불필요) |
| `migration/web/responses/`, `migration/web/project/` | WEB 정적 UI (8081 취약 / 8082 보안) |
| `.env.example` | 환경변수 템플릿 |

## 취약점 체인 요약

- **8081 취약(`/a01-vuln`)**: DocumentBuilderFactory 가 DOCTYPE/외부 엔티티 허용 → XXE 로 내부 API(`/internal/project`) SSRF
  → 업로드 소유권 검사가 `project_id` 만 비교(IDOR) → 타 사용자 사업/문서 정보 in-band 유출.
- **8082 보안(`/a01-upload`)**: `disallow-doctype-decl=true` + SECURE_PROCESSING + EntityResolver 차단,
  `project_id AND user_id` 검사, 내부 서블릿 세션 재인증.
- DB 앱계정 `WasToDb` 는 최소권한(SELECT/INSERT 한정, UPDATE/DELETE/GRANT 없음, REQUIRE SSL).
