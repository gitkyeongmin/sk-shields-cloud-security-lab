# XXE → SSRF → A01 In-band DB 유출 재현 및 8082 패치 차단 검증

격리된 AWS 랩(`diaglab-ec2-was-s1`)에서 "취약(8081) vs 패치(8082)" Before/After를 실측한 증빙이다.
모든 트래픽은 랩 내부(loopback·사설망)에서만 발생했고 외부로 유출되지 않았다.

- 일시: 2026-11-29
- WAS: RHEL 9.8 / Tomcat(:8080) / JDK 17.0.21 / `javax.servlet`
- DB: `diaglab-ec2-db-s1`(10.0.41.83) MySQL 8.4 / `agency_db` / 앱계정 `WasToDb`(SELECT+INSERT documents, SELECT projects/users, REQUIRE SSL)
- 접근수단: AWS SSM Run Command (SSH/RDP 불가 설계)

## 1. 포트 → 컨텍스트 매핑 (실환경 사실)

Notion/설계서의 "8081/8082 포트"는 실제로는 **단일 Tomcat :8080의 webapp 컨텍스트 분리**다.

| 설계상 | 실제 컨텍스트 | 소스 | 역할 |
| --- | --- | --- | --- |
| 8081 (취약) | `/a01-vuln` (본 검증용 신규 배포) | 공통 + 취약 3종 | XXE→SSRF→A01 재현 |
| 8082 (패치) | `/a01-upload` (기존 배포, 불변) | `a01-upload-src` | 차단 대조 |

기존 `/app` 컨텍스트에는 이미 취약 UploadServlet만 배포되어 있었고 내부 API·preview가 없어 체인 후반을 재현할 수 없었다.
그래서 **기존 배포를 건드리지 않고** 취약 체인 전부(업로드+내부API+preview)를 담은 `/a01-vuln`을 별도 배포했다.

## 2. 추가·작성 파일과 핵심 diff

| 파일 | 성격 | 핵심 변경 |
| --- | --- | --- |
| `migration/was/8081InternalProjectServlet.java` | 신규(취약) | 패치본 대비 ① 세션인증(`authenticatedUserId`/401) 제거 ② 조회 SQL `WHERE project_id=? AND user_id=?` → `WHERE project_id=?`. **loopback IP 게이트·PreparedStatement 유지**(→ SQLi 아님, CWE-862/639) |
| `migration/was/8081PreviewServlet.java` | 신규(취약) | `render()` 파서 완화 5종(아래) + 자체 `sessionUserId` + status UPDATE best-effort. **X-Document-Preview 가드·문서 소유권 SELECT 유지** |
| `migration/tools/build-8081.sh` | 신규 | `build-8082.sh` 관례 그대로. `8081*` 파일을 유효 클래스명으로 스테이징 후 `javac --release 17`로 `a01-vuln.war` 생성(배포/재시작 안 함) |
| `migration/examples/xxe-ssrf-inband.xml` | 신규 | in-band 페이로드. SSRF 대상 = `http://127.0.0.1:8080/a01-vuln/internal/project?project_id=1` |

### PreviewServlet `render()` 완화 (8082 → 8081)

```
disallow-doctype-decl        : true   → false   (DOCTYPE 허용)
external-general-entities     : false  → true    (일반 엔티티 허용)
ACCESS_EXTERNAL_DTD           : ""     → "http"  (http 외부참조 허용, file:// 불가)
setExpandEntityReferences     : false  → true    (※ 필수: false면 ENTITY_REFERENCE 노드로 남아 appendFields가 건너뜀)
EntityResolver(throw)         : 등록   → 제거     (외부 fetch=SSRF 수행)
external-parameter-entities   : false  (유지)     ← OOB 유출 차단 유지
load-external-dtd             : false  (유지)
```

## 3. 취약점 원리

1. **업로드(blind SSRF)** — `/a01-vuln/upload`의 취약 파서가 업로드 시점에 `&xxe;`를 해석, `http://127.0.0.1:8080/a01-vuln/internal/project`로 GET 발사. 응답엔 `xml_root`만 반환(blind). 원본 바이트(`&xxe;` 포함)는 디스크 보존.
2. **미리보기(in-band)** — `/a01-vuln/preview`가 저장 파일을 **취약 파서로 재파싱** → SSRF 재발사 → 내부 API 응답이 `<content>`에 치환되어 **응답 본문으로 반사**.
3. **접근통제 우회(A01)** — 내부 API는 loopback(127.0.0.1)만 허용하나, SSRF는 WAS 자신이 보내므로 IP 게이트 통과. 취약본은 세션·소유권 검증이 없어 **임의 project_id**를 반환.

CWE: **CWE-611**(XXE) → **CWE-918**(SSRF) → **CWE-862/639**(인가·소유권 부재) → **CWE-200**(민감정보 노출). 전 구간 PreparedStatement이므로 SQLi 아님.

## 4. 재현 절차와 결과 로그 (was-s1, curl)

로그인(세션 획득):
```bash
curl -s -c vuln.cookies --data 'username=labtester&password=<pw>' http://127.0.0.1:8080/a01-vuln/login
# LOGIN_OK / user_id=86 / role=PARTNER
```

```
[CHECK 1] 내부 API 접근통제
  curl "http://10.0.31.203:8080/a01-vuln/internal/project?project_id=1"   -> 403 INTERNAL_ONLY
  curl "http://127.0.0.1:8080/a01-vuln/internal/project?project_id=1"      -> 200 PROJECT_OK project_code=PRJ-2026-001 project_name=차세대 공공 클라우드 통합 인프라 구축

[CHECK 2] 정상 업로드+미리보기 (회귀 테스트)
  curl -b vuln.cookies -F project_id=1 -F file=@normal.xml  .../a01-vuln/upload   -> 200 UPLOAD_OK doc_id=96 xml_root=report
  curl -b vuln.cookies -H 'X-Document-Preview: 1' --data doc_id=96 .../a01-vuln/preview
        -> 200  제목: 사업 점검 결과 보고서 / 내용: 정상 XML 업로드와 미리보기 기능 확인용 실습 문서입니다.

[CHECK 3] 악성 업로드 + 디스크 보존
  curl -b vuln.cookies -F project_id=1 -F file=@xxe-ssrf-inband.xml .../a01-vuln/upload  -> 200 UPLOAD_OK doc_id=97 xml_root=report
  grep -c '&xxe;' /var/lib/tomcat/diaglab/uploads/document-*.xml   -> 1 (리터럴 보존)

[CHECK 4] ★ IN-BAND DB 유출 ★
  curl -b vuln.cookies -H 'X-Document-Preview: 1' --data doc_id=97 .../a01-vuln/preview
        -> 200
           제목: Security Audit Report
           내용: PROJECT_OK
                 project_id=1
                 project_code=PRJ-2026-001
                 project_name=차세대 공공 클라우드 통합 인프라 구축
  ※ labtester(user_id=86)가 소유하지 않은 project_id=1(소유 user_id=2) 데이터를 탈취 = 교차사용자 A01

[CHECK 5] 프로토콜 경계 (file://)
  curl -b vuln.cookies -F project_id=1 -F file=@file.xml .../a01-vuln/upload   -> 400 INVALID_XML (file:// 차단, http 전용)

[CHECK 6] 8082 패치 대조
  curl -b a01.cookies -F project_id=1 -F file=@xxe-ssrf-inband.xml .../a01-upload/upload  -> 400 INVALID_XML (DOCTYPE 차단)
```

### 판정표

| # | 대상 | 기대 | 실측 | 판정 |
| --- | --- | --- | --- | --- |
| 1 | internal API | 외부 403 / loopback 200 | 403 / 200 | PASS |
| 2 | 정상 기능 | 200 정상본문 | 200 정상 | PASS |
| 3 | 악성 업로드 | 200 + `&xxe;` 보존 | 200 + 보존 | PASS |
| 4 | in-band 유출 | project_code/name 반사 | 반사됨 | PASS |
| 5 | file:// | 400/422 | 400 | PASS |
| 6 | 8082 차단 | 400/422 | 400 | PASS |

## 5. 조치(패치) 및 심층방어

- **파서**: `disallow-doctype-decl=true` + `FEATURE_SECURE_PROCESSING` + `ACCESS_EXTERNAL_DTD/SCHEMA=""` + `XIncludeAware(false)` + 예외 throw `EntityResolver`(= 8082 `a01-upload`). → DOCTYPE 자체를 400으로 거부.
- **내부 API**: loopback IP 게이트 **그리고** 세션 인증 **그리고** 소유권(`WHERE project_id=? AND user_id=?`) 3중. SSRF(쿠키 없음)는 IP는 통과해도 401.
- **심층방어**: ① WEB단 업로드 Content-Type/스키마 화이트리스트 ② 리버스프록시 `/internal/*` 외부 노출 차단 ③ DB 최소권한 유지(UPDATE/DELETE/ALTER 없음) ④ 업로드 파일 격리 저장 ⑤ 내부 호출 감사로그.

## 6. AWS 반영 시 환경 차이 (중요)

1. **포트**: 실제는 **단일 Tomcat :8080**. "8081/8082"는 컨텍스트(`/a01-vuln`, `/a01-upload`). 페이로드 SSRF URL은 `:8080/a01-vuln/...`.
2. **DB**: 원격 `db-s1`(10.0.41.83), `/etc/tomcat/diaglab-db.properties` = `jdbc:mysql://10.0.41.83:3306/agency_db?sslMode=REQUIRED`, user `WasToDb`. 로컬 MySQL 아님, TLS 필수.
3. **web.xml**: `/app`·`/a01-vuln`은 순수 `@WebServlet`. `/a01-upload`만 web.xml(세션쿠키 `A01_UPLOAD_SESSION`, path `/a01-upload`).
4. **권한**: `WasToDb`에 documents UPDATE 없음 → preview status 갱신은 best-effort(유출엔 무관).
5. **빌드**: `javac --release 17 -cp /usr/share/java/tomcat/tomcat-servlet-api.jar`, 커넥터 `/opt/diaglab/lib/mysql-connector-j-26.10.0.jar`. 업로드 디렉터리 `/var/lib/tomcat/diaglab/uploads`(컨텍스트 공유).
6. **접근**: SSM Run Command(SSH 없음). 검증 인스턴스는 평소 stopped.
7. **검증 계정**: `labtester`(user_id=86, PARTNER)를 테스트용으로 생성. 유출 대상 project_id=1은 user_id=2 소유(교차사용자 입증).
